// SPDX-License-Identifier: GPL-3.0-or-later
// Caelestia VPN Bench daemon: sole owner of measurements, state and stats.

#include "engine.h"
#include "stats.h"

#include <QCoreApplication>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonDocument>
#include <QJsonParseError>
#include <QLocalServer>
#include <QLocalSocket>
#include <QSocketNotifier>
#include <QTimer>
#include <QUrl>

#include <csignal>
#include <fcntl.h>
#include <sys/file.h>
#include <sys/socket.h>
#include <unistd.h>

using namespace Bench;

namespace {

int g_sigFd[2] = {-1, -1};

void signalHandler(int)
{
    char c = 1;
    if (g_sigFd[0] != -1)
        (void)::write(g_sigFd[0], &c, sizeof(c));
}

QString nowStamp()
{
    return QDateTime::currentDateTime().toString(QStringLiteral("yyyy-MM-dd HH:mm:ss"));
}

QJsonValue medianValue(const QJsonArray &rows, const QString &key)
{
    QList<double> vals;
    for (const auto &v : rows) {
        const QJsonValue x = v.toObject().value(key);
        if (x.isDouble())
            vals.append(x.toDouble());
    }
    if (vals.isEmpty())
        return QJsonValue::Null;
    std::sort(vals.begin(), vals.end());
    const int n = vals.size();
    return n % 2 ? vals[n / 2] : (vals[n / 2 - 1] + vals[n / 2]) / 2.0;
}

} // namespace

class Daemon : public QObject {
    Q_OBJECT
public:
    explicit Daemon(QObject *parent = nullptr)
        : QObject(parent)
        , m_stats(stateDir() + QStringLiteral("/stats.db"))
    {
        m_stats.ensureSchema();
        m_server = new QLocalServer(this);
        m_idle = new QTimer(this);
        m_idle->setSingleShot(true);
        m_idle->setInterval(30000);
        connect(m_idle, &QTimer::timeout, this, &Daemon::maybeIdleQuit);
        connect(&m_engine, &Engine::progress, this, &Daemon::onProgress);
        connect(&m_engine, &Engine::targetDone, this, &Daemon::onTargetDone);
        connect(&m_engine, &Engine::finished, this, &Daemon::onFinished);
        connect(&m_engine, &Engine::failed, this, &Daemon::onFailed);
    }

    bool listen()
    {
        const QString dir = runtimeDir();
        QDir().mkpath(dir);
        const QString sock = dir + QStringLiteral("/daemon.sock");
        QLocalServer::removeServer(sock);
        m_server->setSocketOptions(QLocalServer::UserAccessOption);
        if (!m_server->listen(sock)) {
            qCritical("caelestia-vpn-bench-2d: cannot listen on socket");
            return false;
        }
        connect(m_server, &QLocalServer::newConnection, this, &Daemon::onNewConnection);
        return true;
    }

    void setupSignals()
    {
        if (::socketpair(AF_UNIX, SOCK_STREAM, 0, g_sigFd) != 0)
            return;
        auto *notifier = new QSocketNotifier(g_sigFd[1], QSocketNotifier::Read, this);
        connect(notifier, &QSocketNotifier::activated, this, [this]() {
            char c;
            (void)::read(g_sigFd[1], &c, sizeof(c));
            m_signalQuit = true;
            if (m_engine.isBusy()) {
                m_engine.requestCancel();
            } else {
                QCoreApplication::quit();
            }
        });
        std::signal(SIGINT, signalHandler);
        std::signal(SIGTERM, signalHandler);
    }

private slots:
    void onNewConnection()
    {
        while (m_server->hasPendingConnections()) {
            QLocalSocket *sock = m_server->nextPendingConnection();
            m_idle->stop();
            m_clients.insert(sock, QByteArray());
            connect(sock, &QLocalSocket::readyRead, this, [this, sock]() { onReadyRead(sock); });
            connect(sock, &QLocalSocket::disconnected, this, [this, sock]() {
                m_clients.remove(sock);
                sock->deleteLater();
                scheduleIdle();
            });
        }
    }

    void onReadyRead(QLocalSocket *sock)
    {
        QByteArray &buf = m_clients[sock];
        buf += sock->readAll();
        int nl;
        while ((nl = buf.indexOf('\n')) >= 0) {
            QByteArray line = buf.left(nl).trimmed();
            buf.remove(0, nl + 1);
            if (line.isEmpty())
                continue;
            QJsonParseError err;
            const QJsonDocument doc = QJsonDocument::fromJson(line, &err);
            if (err.error != QJsonParseError::NoError || !doc.isObject()) {
                send(sock, QJsonObject{{"id", QJsonValue::Null},
                                       {"ok", false},
                                       {"error", QStringLiteral("invalid JSON")}});
                continue;
            }
            handle(sock, doc.object());
        }
    }

private:
    void send(QLocalSocket *sock, const QJsonObject &obj)
    {
        if (!sock || sock->state() != QLocalSocket::ConnectedState)
            return;
        sock->write(QJsonDocument(obj).toJson(QJsonDocument::Compact) + '\n');
        sock->flush();
    }

    void broadcast(const QJsonObject &obj)
    {
        const QByteArray data = QJsonDocument(obj).toJson(QJsonDocument::Compact) + '\n';
        for (auto it = m_clients.constBegin(); it != m_clients.constEnd(); ++it) {
            QLocalSocket *s = it.key();
            if (s->state() == QLocalSocket::ConnectedState) {
                s->write(data);
                s->flush();
            }
        }
    }

    void reply(QLocalSocket *sock, const QJsonValue &id, const QJsonObject &result)
    {
        send(sock, QJsonObject{{"id", id}, {"ok", true}, {"result", result}});
    }

    void fail(QLocalSocket *sock, const QJsonValue &id, const QString &error)
    {
        send(sock, QJsonObject{{"id", id}, {"ok", false}, {"error", error}});
    }

    void handle(QLocalSocket *sock, const QJsonObject &req)
    {
        const QJsonValue id = req.value("id");
        const QString method = req.value("method").toString();
        const QJsonObject p = req.value("params").toObject();
        m_lastActivity = QDateTime::currentMSecsSinceEpoch();

        if (method == "ping") {
            reply(sock, id, QJsonObject{{"pong", true}});
        } else if (method == "status") {
            const auto targets = discoverTargets();
            const Snapshot snap = captureSnapshot();
            const Settings settings = Settings::load();
            QString preset = settings.scorePreset;
            const QJsonArray last = loadLastReport(&preset);
            const QJsonObject scored = scoreResults(last, preset);
            QJsonArray tarr;
            for (const auto &t : targets)
                tarr.append(t.toJson());
            reply(sock, id,
                  QJsonObject{
                      {"version", QString::fromLatin1(kVersion)},
                      {"targets", tarr},
                      {"snapshot", snap.toJson()},
                      {"active_summary", snap.humanSummary(targets)},
                      {"settings", settings.toJson()},
                      {"last_results", last},
                      {"last_preset", preset},
                      {"best", scored.value("best")},
                  });
        } else if (method == "list") {
            const auto targets = discoverTargets();
            const Snapshot snap = captureSnapshot();
            QJsonArray tarr;
            for (const auto &t : targets)
                tarr.append(t.toJson());
            reply(sock, id, QJsonObject{{"targets", tarr}, {"snapshot", snap.toJson()}});
        } else if (method == "run") {
            if (m_engine.isBusy()) {
                fail(sock, id, QStringLiteral("Другой экземпляр проверки скорости уже выполняется."));
                return;
            }
            const auto targets = discoverTargets();
            if (targets.isEmpty()) {
                fail(sock, id, QStringLiteral("Не найдено ни одного подключения."));
                return;
            }
            Settings settings = Settings::load();
            if (p.contains("preset") && !p.value("preset").toString().isEmpty())
                settings.scorePreset = p.value("preset").toString();
            if (p.contains("duration_mode") && !p.value("duration_mode").toString().isEmpty())
                settings.durationMode = p.value("duration_mode").toString();
            if (p.contains("direct_mode") && !p.value("direct_mode").toString().isEmpty())
                settings.directMode = p.value("direct_mode").toString();
            if (p.value("apply_best").toBool())
                settings.autoApplyBest = true;
            if (p.contains("mode") && !p.value("mode").toString().isEmpty())
                settings.targetMode = p.value("mode").toString();
            if (p.contains("settings") && p.value("settings").isObject())
                settings = Settings::fromJson(p.value("settings").toObject());

            QStringList selected;
            if (p.contains("only") && p.value("only").toArray().size() > 0) {
                for (const auto &v : p.value("only").toArray())
                    selected << v.toString();
            } else if (p.value("vpn_only").toBool()) {
                for (const auto &t : targets)
                    if (!t.isDirect)
                        selected << t.id;
            } else {
                for (const auto &t : targets)
                    selected << t.id;
            }
            const QSet<QString> valid = [&]() {
                QSet<QString> s;
                for (const auto &t : targets)
                    s.insert(t.id);
                return s;
            }();
            for (const QString &s : selected) {
                if (!valid.contains(s)) {
                    fail(sock, id, QStringLiteral("Неизвестные target_id: %1").arg(s));
                    return;
                }
            }
            if (selected.isEmpty()) {
                fail(sock, id, QStringLiteral("Не выбрано ни одного подключения для проверки."));
                return;
            }
            QString preset = settings.scorePreset;
            const QJsonArray existing = loadLastReport(&preset);
            reply(sock, id, QJsonObject{{"started", true}});
            m_idle->stop();
            m_engine.run(targets, selected, settings, existing,
                         p.value("trigger").toString(QStringLiteral("manual")));
        } else if (method == "cancel") {
            if (!m_engine.isBusy()) {
                reply(sock, id, QJsonObject{{"cancelled", false}});
                return;
            }
            m_engine.requestCancel();
            reply(sock, id, QJsonObject{{"cancelled", true}});
        } else if (method == "shutdown") {
            reply(sock, id, QJsonObject{{"shutting", true}});
            m_signalQuit = true;
            if (m_engine.isBusy()) {
                m_engine.requestCancel();
            } else {
                QTimer::singleShot(0, QCoreApplication::instance(), &QCoreApplication::quit);
            }
        } else if (method == "clear") {
            clearLastReport();
            reply(sock, id, QJsonObject{{"cleared", true}});
        } else if (method == "switchBest") {
            if (m_engine.isBusy()) {
                fail(sock, id, QStringLiteral("Идёт замер — переключение невозможно."));
                return;
            }
            const auto targets = discoverTargets();
            const Settings settings = Settings::load();
            QString preset = p.value("preset").toString();
            if (preset.isEmpty())
                preset = settings.scorePreset;
            const QString mode = p.value("mode").toString().isEmpty()
                ? settings.targetMode
                : p.value("mode").toString();
            QString savedPreset;
            const QJsonArray results = loadLastReport(&savedPreset);
            if (results.isEmpty()) {
                fail(sock, id,
                     QStringLiteral("Нет сохранённых результатов замера. Сначала выполните замер."));
                return;
            }
            const QJsonObject scored = scoreResults(results, preset);
            const QJsonObject best = scored.value("best").toObject();
            if (best.isEmpty()) {
                fail(sock, id, QStringLiteral("В последнем отчёте нет успешных замеров VPN-туннелей."));
                return;
            }
            try {
                saveLastReport(results, preset);
                applyBest(best, targets, mode);
            } catch (const std::exception &e) {
                fail(sock, id, QString::fromUtf8(e.what()));
                return;
            }
            const QString modeLbl = mode == QStringLiteral("full") ? QStringLiteral("Full")
                                                                : QStringLiteral("Selective");
            const QString summary = QStringLiteral("%1 (%2)")
                                        .arg(best.value("display_name").toString(), modeLbl);
            reply(sock, id,
                  QJsonObject{{"summary", summary},
                              {"best", best},
                              {"applied", true}});
        } else if (method == "switchTarget") {
            if (m_engine.isBusy()) {
                fail(sock, id, QStringLiteral("Идёт замер — переключение невозможно."));
                return;
            }
            const QString targetId = p.value("target_id").toString();
            const auto targets = discoverTargets();
            bool found = false;
            for (const auto &t : targets) {
                if (t.id == targetId) {
                    found = true;
                    break;
                }
            }
            if (!found) {
                fail(sock, id, QStringLiteral("Канал не найден: %1").arg(targetId));
                return;
            }
            QString mode = p.value("mode").toString();
            if (mode.isEmpty())
                mode = Settings::load().targetMode;
            if (mode != QStringLiteral("selective") && mode != QStringLiteral("full")) {
                fail(sock, id, QStringLiteral("Недопустимый режим: %1").arg(mode));
                return;
            }
            try {
                applyTarget(targetId, targets, mode);
            } catch (const std::exception &e) {
                fail(sock, id, QString::fromUtf8(e.what()));
                return;
            }
            const Snapshot snap = captureSnapshot();
            reply(sock, id,
                  QJsonObject{{"summary", snap.humanSummary(targets)},
                              {"target_id", targetId},
                              {"applied", true}});
        } else if (method == "getSettings") {
            reply(sock, id, Settings::load().toJson());
        } else if (method == "setSettings") {
            Settings s = Settings::load();
            const QJsonObject o = p.value("settings").toObject(p);
            if (o.contains("score_preset") && o.value("score_preset").isString()) {
                const QString v = o.value("score_preset").toString();
                if (v == "balanced" || v == "latency" || v == "throughput")
                    s.scorePreset = v;
            }
            if (o.contains("target_mode") && o.value("target_mode").isString()) {
                const QString v = o.value("target_mode").toString();
                if (v == "selective" || v == "full")
                    s.targetMode = v;
            }
            if (o.contains("auto_apply_best"))
                s.autoApplyBest = o.value("auto_apply_best").toBool();
            if (o.contains("gauge_expanded") && o.value("gauge_expanded").isBool())
                s.gaugeExpanded = o.value("gauge_expanded").toBool();
            if (o.contains("direct_mode") && o.value("direct_mode").isString()) {
                const QString v = o.value("direct_mode").toString();
                if (v == "yandex_ru" || v == "eu_unified")
                    s.directMode = v;
            }
            if (o.contains("duration_mode") && o.value("duration_mode").isString()) {
                const QString v = o.value("duration_mode").toString();
                if (v == "standard" || v == "fast")
                    s.durationMode = v;
            }
            if (o.contains("lang") && o.value("lang").isString()) {
                const QString v = o.value("lang").toString();
                if (v == "ru" || v == "en")
                    s.lang = v;
            }
            if (o.contains("disabled_targets") && o.value("disabled_targets").isArray()) {
                s.disabledTargets.clear();
                for (const auto &v : o.value("disabled_targets").toArray())
                    s.disabledTargets << v.toString();
            }
            s.save();
            reply(sock, id, QJsonObject{{"settings", s.toJson()}});
        } else if (method == "stats") {
            handleStats(sock, id, p);
        } else if (method == "export") {
            handleExport(sock, id, p);
        } else {
            fail(sock, id, QStringLiteral("Неизвестный метод: %1").arg(method));
        }
    }

    int daysParam(const QJsonObject &p, int def = 365) const
    {
        const int d = p.value("days").toInt(def);
        return d > 0 ? d : def;
    }

    QString scopeParam(const QJsonObject &p) const
    {
        const QString s = p.value("scope").toString(QStringLiteral("all"));
        return (s == "vpn" || s == "direct" || s == "all") ? s : QStringLiteral("all");
    }

    void handleStats(QLocalSocket *sock, const QJsonValue &id, const QJsonObject &p)
    {
        const QString action = p.value("action").toString();
        const int days = daysParam(p);
        const QString scope = scopeParam(p);
        if (action == "overview") {
            const QJsonArray rows = m_stats.samplesBetween(days, scope);
            const QJsonArray board = m_stats.leaderboard(days, scope);
            const QJsonObject names = m_stats.providerNamesMap();
            const QDate today = QDate::currentDate();
            reply(sock, id,
                  QJsonObject{
                      {"scope", scope},
                      {"days", days},
                      {"board", m_stats.boardSorted(board, p.value("sort").toString("score"))},
                      {"kpis", m_stats.computeKpis(rows, board, QDateTime::currentDateTime())},
                      {"year", m_stats.yearMatrix(rows, today)},
                      {"hours", m_stats.hoursMatrix(rows)},
                      {"names", names},
                      {"today", today.toString(Qt::ISODate)},
                      {"total_runs", m_stats.runCount()},
                      {"last_runs", m_stats.lastRuns(20)},
                  });
        } else if (action == "leaderboard") {
            const QJsonArray board = m_stats.leaderboard(days, scope);
            reply(sock, id,
                  QJsonObject{{"board", m_stats.boardSorted(board, p.value("sort").toString("score"))},
                              {"sort", p.value("sort").toString("score")}});
        } else if (action == "headtohead") {
            reply(sock, id,
                  m_stats.headToHead(p.value("a").toString(), p.value("b").toString(), days,
                                     scope));
        } else if (action == "provider") {
            const QString tid = p.value("target_id").toString();
            const QJsonObject profile = m_stats.providerProfile(tid, days, scope);
            const QJsonArray rows =
                m_stats.samplesBetween(days, scope, QStringList{tid});
            const QDate today = QDate::currentDate();
            reply(sock, id,
                  QJsonObject{{"profile", profile},
                              {"year", m_stats.yearMatrix(rows, today)},
                              {"hours", m_stats.hoursMatrix(rows)},
                              {"today", today.toString(Qt::ISODate)},
                              {"names", m_stats.providerNamesMap()}});
        } else if (action == "day") {
            QString day = p.value("day").toString();
            if (day.isEmpty())
                day = QDate::currentDate().toString(Qt::ISODate);
            const QJsonArray rows = m_stats.samplesBetween(days, scope);
            const QJsonObject names = m_stats.providerNamesMap();
            reply(sock, id,
                  QJsonObject{{"day", m_stats.dayDetail(rows, day, names)},
                              {"runs", m_stats.dayRuns(rows, day, names)}});
        } else {
            fail(sock, id, QStringLiteral("Неизвестное действие статистики: %1").arg(action));
        }
    }

    void handleExport(QLocalSocket *sock, const QJsonValue &id, const QJsonObject &p)
    {
        const QString format = p.value("format").toString("csv").toLower();
        if (format != "csv" && format != "json") {
            fail(sock, id, QStringLiteral("Формат экспорта: csv или json."));
            return;
        }
        const QString scope = scopeParam(p);
        const int days = daysParam(p);
        const QString stamp = QDateTime::currentDateTime().toString("yyyyMMdd-HHmmss");
        const QString meta = "/data/Downloads";
        QDir().mkpath(meta);
        const QString base = QStringLiteral("%1/vpn-bench-%2-%3").arg(meta, stamp, scope);
        const QString dest = base + "." + format;
        const int count = m_stats.exportData(format, dest, days, scope);
        reply(sock, id, QJsonObject{{"path", dest}, {"count", count}, {"format", format}});
    }

    void scheduleIdle()
    {
        if (!m_engine.isBusy() && m_clients.isEmpty())
            m_idle->start();
    }

    void maybeIdleQuit()
    {
        if (m_clients.isEmpty() && !m_engine.isBusy())
            QCoreApplication::quit();
    }

    void onProgress(int index, int total, const QString &targetId, const QString &phase,
                    const QString &text,
                    double value, double fraction)
    {
        broadcast(QJsonObject{{"event", "progress"},
                              {"data", QJsonObject{{"index", index},
                                                   {"total", total},
                                                   {"target_id", targetId},
                                                   {"phase", phase},
                                                   {"text", text},
                                                   {"value", value},
                                                   {"fraction", fraction}}}});
    }

    void onTargetDone(const QJsonObject &result)
    {
        broadcast(QJsonObject{{"event", "target"}, {"data", result}});
    }

    void onFinished(const QJsonObject &outcome)
    {
        // History is written once after network restoration, as in the original.
        const QJsonArray results = outcome.value("results").toArray();
        if (!results.isEmpty()) {
            const QJsonObject initial = outcome.value("initial_snapshot").toObject();
            Q_UNUSED(initial)
            const QJsonObject settingsObj = outcome.value("settings").toObject();
            const Settings settings = settingsObj.isEmpty() ? Settings::load()
                                                             : Settings::fromJson(settingsObj);
            double basePing = 0;
            double baseJitter = 0;
            bool haveDirect = false;
            for (const auto &v : results) {
                const QJsonObject r = v.toObject();
                if (r.value("is_direct").toBool()) {
                    basePing = r.value("ping_ms").toDouble();
                    baseJitter = r.value("jitter_ms").toDouble();
                    haveDirect = true;
                }
            }
            QString started = outcome.value("started_at").toString();
            if (started.isEmpty())
                started = nowStamp();
            QString ended = outcome.value("ended_at").toString();
            if (ended.isEmpty())
                ended = nowStamp();
            m_stats.recordRun(results, started, ended, QString::fromLatin1(kVersion),
                              settings.scorePreset, settings.targetMode,
                              outcome.value("trigger").toString("manual"),
                              haveDirect ? QJsonValue(basePing) : QJsonValue(QJsonValue::Null),
                              haveDirect ? QJsonValue(baseJitter) : QJsonValue(QJsonValue::Null));
        }
        broadcast(QJsonObject{{"event", "finished"}, {"data", outcome}});
        if (m_signalQuit) {
            QTimer::singleShot(0, QCoreApplication::instance(), &QCoreApplication::quit);
        } else {
            scheduleIdle();
        }
    }

    void onFailed(const QString &error)
    {
        qWarning("caelestia-vpn-bench-2d: %s", qPrintable(error));
        broadcast(QJsonObject{{"event", "failed"}, {"data", QJsonObject{{"error", error}}}});
        if (m_signalQuit)
            QCoreApplication::quit();
        else
            scheduleIdle();
    }

    QLocalServer *m_server = nullptr;
    QTimer *m_idle = nullptr;
    QHash<QLocalSocket *, QByteArray> m_clients;
    Engine m_engine;
    Stats m_stats;
    bool m_signalQuit = false;
    qint64 m_lastActivity = 0;
};

int main(int argc, char **argv)
{
    QCoreApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("caelestia-vpn-bench-2d"));
    app.setApplicationVersion(QString::fromLatin1(kVersion));

    QDir().mkpath(runtimeDir());
    // Same flock lock file as the original Python daemon: compatible with an
    // existing bench.lock left by the previous app, and mutually exclusive
    // with it while it is running.
    const QByteArray lockPath = QFile::encodeName(runtimeDir() + QStringLiteral("/bench.lock"));
    const int lockFd = ::open(lockPath.constData(), O_CREAT | O_RDWR | O_CLOEXEC, 0600);
    if (lockFd < 0 || ::flock(lockFd, LOCK_EX | LOCK_NB) != 0)
        return 0;

    Daemon daemon;
    daemon.setupSignals();
    if (!daemon.listen())
        return 1;
    return app.exec();
}

#include "daemon.moc"
