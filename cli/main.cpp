// SPDX-License-Identifier: GPL-3.0-or-later
// Thin CLI client for the caelestia-vpn-bench daemon.

#include "engine.h"

#include <QCommandLineParser>
#include <QCoreApplication>
#include <QDate>
#include <QDir>
#include <QElapsedTimer>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocalSocket>
#include <QProcess>
#include <QSocketNotifier>
#include <QStandardPaths>
#include <QThread>

#include <csignal>
#include <cstdio>
#include <iostream>
#include <sys/socket.h>
#include <unistd.h>

namespace Bench {
QString runtimeDir()
{
    QString base = qEnvironmentVariable("XDG_RUNTIME_DIR");
    if (base.isEmpty() || !QFileInfo(base).isDir())
        base = QStringLiteral("/tmp/caelestia-vpn-bench-2-%1").arg(static_cast<qint64>(::getuid()));
    const QString d = base + QStringLiteral("/caelestia-vpn-bench-2");
    QDir().mkpath(d);
    return d;
}
}

using namespace Bench;

namespace {

int g_sigFd[2] = {-1, -1};
volatile bool g_cancelRequested = false;

void signalHandler(int)
{
    g_cancelRequested = true;
    char c = 1;
    if (g_sigFd[0] != -1)
        (void)::write(g_sigFd[0], &c, sizeof(c));
}

class Client {
public:
    QLocalSocket sock;
    QByteArray buf;
    int nextId = 0;

    bool connectDaemon()
    {
        const QString sockPath = runtimeDir() + QStringLiteral("/daemon.sock");
        auto tryConnect = [&]() {
            sock.connectToServer(sockPath);
            if (!sock.waitForConnected(1200))
                return false;
            sock.waitForReadyRead(50);
            buf += sock.readAll();
            return true;
        };
        if (tryConnect())
            return true;

        QString daemon = QCoreApplication::applicationDirPath()
            + QStringLiteral("/caelestia-vpn-bench-2d");
        if (!QFileInfo::exists(daemon))
            daemon = QStandardPaths::findExecutable(QStringLiteral("caelestia-vpn-bench-2d"));
        if (daemon.isEmpty()) {
            std::cerr << "Не найден демон caelestia-vpn-bench-2d." << std::endl;
            return false;
        }
        QProcess proc;
        proc.setProgram(daemon);
        proc.setStandardInputFile(QProcess::nullDevice());
        proc.setStandardOutputFile(QProcess::nullDevice());
        proc.setStandardErrorFile(QProcess::nullDevice());
        proc.startDetached();
        for (int i = 0; i < 50; ++i) {
            QThread::msleep(100);
            if (tryConnect())
                return true;
        }
        std::cerr << "Не удалось подключиться к демону caelestia-vpn-bench-2d." << std::endl;
        return false;
    }

    QJsonObject readMessage()
    {
        for (;;) {
            int nl = buf.indexOf('\n');
            while (nl < 0) {
                if (!sock.waitForReadyRead(1000))
                    continue;
                buf += sock.readAll();
                nl = buf.indexOf('\n');
            }
            const QByteArray line = buf.left(nl).trimmed();
            buf.remove(0, nl + 1);
            if (line.isEmpty())
                continue;
            return QJsonDocument::fromJson(line).object();
        }
    }

    QJsonValue call(const QString &method, const QJsonObject &params = {})
    {
        const QJsonObject req{{"id", ++nextId}, {"method", method}, {"params", params}};
        sock.write(QJsonDocument(req).toJson(QJsonDocument::Compact) + '\n');
        sock.flush();
        for (;;) {
            const QJsonObject msg = readMessage();
            if (msg.contains("id") && msg.value("id").toInt() == nextId) {
                if (!msg.value("ok").toBool()) {
                    std::cerr << "Ошибка: " << msg.value("error").toString().toStdString()
                              << std::endl;
                    return QJsonValue::Undefined;
                }
                return msg.value("result");
            }
            // Ignore broadcast events while waiting for a reply.
        }
    }
};

QString presetsList()
{
    return QStringLiteral("balanced, latency, throughput");
}

void printTable(const QJsonArray &results)
{
    const QString hdr = QStringLiteral(
        "%-34s %-14s %9s %8s %7s %10s %10s %8s");
    std::printf(hdr.toUtf8().constData(), "ПОДКЛЮЧЕНИЕ", "ВЫХОД", "ПИНГ", "JITTER", "TTFB",
                "↓ Мбит/с", "↑ Мбит/с", "БАЛЛ");
    std::printf("\n%s\n", QByteArray(hdr.size(), '-').constData());
    for (const auto &v : results) {
        const QJsonObject r = v.toObject();
        const QString mark = r.value("is_best").toBool() ? QStringLiteral("★ ") : QStringLiteral("  ");
        const QString name = (mark + r.value("display_name").toString()).left(34);
        if (r.value("status").toString() != "ok") {
            const QString st = r.value("status").toString() == "error"
                ? r.value("error").toString()
                : r.value("status").toString();
            std::printf("%-34s %-14s %s\n", name.toUtf8().constData(), "—", st.toUtf8().constData());
            continue;
        }
        const QString score = r.value("is_direct").toBool()
            ? QStringLiteral("Эталон")
            : QString::number(r.value("score").toDouble(), 'f', 1);
        std::printf("%-34s %-14s %6.1f мс %5.1f мс %4.0f мс %10.1f %10.1f %8s\n",
                    name.toUtf8().constData(), r.value("exit_loc").toString().toUtf8().constData(),
                    r.value("ping_ms").toDouble(), r.value("jitter_ms").toDouble(),
                    r.value("ttfb_ms").toDouble(), r.value("download_mbps").toDouble(),
                    r.value("upload_mbps").toDouble(), score.toUtf8().constData());
    }
}

int cmdStatus(bool json)
{
    Client c;
    if (!c.connectDaemon())
        return 1;
    const QJsonValue res = c.call("status");
    if (res.isUndefined())
        return 1;
    const QJsonObject o = res.toObject();
    if (json) {
        QJsonObject out{{"version", o.value("version")},
                        {"active_iface", o.value("snapshot").toObject().value("active_iface")},
                        {"active_mode", o.value("snapshot").toObject().value("active_mode")},
                        {"active_summary", o.value("active_summary")},
                        {"uplink_iface", o.value("snapshot").toObject().value("uplink_iface")},
                        {"discovered_targets", QJsonArray()},
                        {"best_cached", o.value("best").isNull() ? QJsonValue::Null : o.value("best")}};
        QJsonArray list;
        for (const auto &v : o.value("targets").toArray()) {
            const QJsonObject t = v.toObject();
            list.append(QJsonObject{{"id", t.value("target_id")},
                                    {"display_name", t.value("display_name")},
                                    {"protocol", t.value("protocol")},
                                    {"is_direct", t.value("is_direct")}});
        }
        out["discovered_targets"] = list;
        std::cout << QJsonDocument(out).toJson(QJsonDocument::Indented).toStdString();
        return 0;
    }
    const QJsonArray targets = o.value("targets").toArray();
    std::cout << "Caelestia VPN Bench v" << o.value("version").toString().toStdString() << "\n";
    std::cout << "Активное подключение : " << o.value("active_summary").toString().toStdString() << "\n";
    std::cout << "Физический аплинк    : "
              << o.value("snapshot").toObject().value("uplink_iface").toString().toStdString() << "\n";
    std::cout << "Уникальных VPN       : " << std::max(0, int(targets.size()) - 1)
              << " (без дублирования Selective/Full)\n";
    const QJsonObject best = o.value("best").toObject();
    if (!best.isEmpty()) {
        std::printf("Лучший по кэшу       : %s (%.1f/100, пинг %.1f мс, ↓ %.1f Мбит/с)\n",
                    best.value("display_name").toString().toUtf8().constData(),
                    best.value("score").toDouble(), best.value("ping_ms").toDouble(),
                    best.value("download_mbps").toDouble());
    }
    return 0;
}

int cmdList()
{
    Client c;
    if (!c.connectDaemon())
        return 1;
    const QJsonValue res = c.call("list");
    if (res.isUndefined())
        return 1;
    const QJsonObject o = res.toObject();
    const QJsonObject snap = o.value("snapshot").toObject();
    for (const auto &v : o.value("targets").toArray()) {
        const QJsonObject t = v.toObject();
        const QString id = t.value("target_id").toString();
        const bool direct = t.value("is_direct").toBool();
        const bool active = (direct && snap.value("active_iface").toString().isEmpty())
            || snap.value("active_iface").toString() == id;
        std::printf("  %-16s  %-34s  (%s)%s\n", id.toUtf8().constData(),
                    t.value("display_name").toString().toUtf8().constData(),
                    t.value("protocol").toString().toUtf8().constData(),
                    active ? " [АКТИВЕН]" : "");
    }
    return 0;
}

int cmdRun(const QJsonObject &params, bool json)
{
    Client c;
    if (!c.connectDaemon())
        return 1;
    const QJsonValue started = c.call("run", params);
    if (started.isUndefined())
        return 1;

    struct sigaction sa {};
    sa.sa_handler = signalHandler;
    sigemptyset(&sa.sa_mask);
    sigaction(SIGINT, &sa, nullptr);
    sigaction(SIGTERM, &sa, nullptr);
    if (::socketpair(AF_UNIX, SOCK_STREAM, 0, g_sigFd) == 0) {
        auto *notifier = new QSocketNotifier(g_sigFd[1], QSocketNotifier::Read, &c.sock);
        QObject::connect(notifier, &QSocketNotifier::activated, &c.sock, [&c, json]() {
            char b;
            (void)::read(g_sigFd[1], &b, sizeof(b));
            if (!json)
                std::cerr << "\n[!] Получен сигнал прерывания — останавливаем замер и возвращаем исходный VPN…"
                          << std::endl;
            QJsonObject req{{"id", 999999}, {"method", "cancel"}, {"params", QJsonObject{}}};
            c.sock.write(QJsonDocument(req).toJson(QJsonDocument::Compact) + '\n');
            c.sock.flush();
        });
    }

    QString lastKey;
    for (;;) {
        const QJsonObject msg = c.readMessage();
        if (msg.contains("event")) {
            const QString ev = msg.value("event").toString();
            const QJsonObject d = msg.value("data").toObject();
            if (ev == "progress" && !json) {
                const int idx = d.value("index").toInt();
                const int tot = d.value("total").toInt();
                const QString txt = d.value("text").toString();
                const QString key = QStringLiteral("%1/%2:%3").arg(idx).arg(tot).arg(txt.section(':', 0, 0));
                if (key != lastKey) {
                    lastKey = key;
                    std::printf("  [%d/%d] %s: %s\n", idx, tot,
                                d.value("target_id").toString().toUtf8().constData(),
                                txt.toUtf8().constData());
                    std::fflush(stdout);
                }
            } else if (ev == "failed") {
                std::cerr << "Ошибка: " << d.value("error").toString().toStdString() << std::endl;
                return 1;
            } else if (ev == "finished") {
                if (json) {
                    QJsonObject out{{"cancelled", d.value("cancelled")},
                                    {"applied_best", d.value("applied_best")},
                                    {"final_summary", d.value("final_summary")},
                                    {"best", d.value("best")},
                                    {"results", d.value("results")}};
                    std::cout << QJsonDocument(out).toJson(QJsonDocument::Indented).toStdString();
                } else {
                    std::printf("\n");
                    printTable(d.value("results").toArray());
                    const QJsonObject best = d.value("best").toObject();
                    if (!best.isEmpty())
                        std::printf("\n★ Лучший VPN: %s — %.1f/100\n",
                                    best.value("display_name").toString().toUtf8().constData(),
                                    best.value("score").toDouble());
                    std::printf("● Итоговое состояние сети: %s\n",
                                d.value("final_summary").toString().toUtf8().constData());
                }
                if (g_sigFd[0] != -1) {
                    ::close(g_sigFd[0]);
                    ::close(g_sigFd[1]);
                    g_sigFd[0] = g_sigFd[1] = -1;
                }
                return d.value("cancelled").toBool() ? 130 : 0;
            }
        }
    }
}

int cmdSwitchBest(const QString &preset, const QString &mode)
{
    Client c;
    if (!c.connectDaemon())
        return 1;
    QJsonObject p;
    if (!preset.isEmpty())
        p["preset"] = preset;
    if (!mode.isEmpty())
        p["mode"] = mode;
    const QJsonValue res = c.call("switchBest", p);
    if (res.isUndefined())
        return 1;
    const QJsonObject o = res.toObject();
    std::printf("Переключено на лучший VPN: %s (балл %.1f/100)\n",
                o.value("summary").toString().toUtf8().constData(),
                o.value("best").toObject().value("score").toDouble());
    return 0;
}

int cmdSwitchTarget(const QString &targetId, const QString &mode)
{
    if (targetId.isEmpty()) {
        std::cerr << "Укажите канал: --target <id>" << std::endl;
        return 2;
    }
    Client c;
    if (!c.connectDaemon())
        return 1;
    QJsonObject p{{"target_id", targetId}};
    if (!mode.isEmpty())
        p["mode"] = mode;
    const QJsonValue res = c.call("switchTarget", p);
    if (res.isUndefined())
        return 1;
    const QJsonObject o = res.toObject();
    std::printf("Переключено: %s\n", o.value("summary").toString().toUtf8().constData());
    return 0;
}

int cmdClear()
{
    Client c;
    if (!c.connectDaemon())
        return 1;
    if (c.call("clear").isUndefined())
        return 1;
    std::cout << "Сохранённый отчёт замеров очищен." << std::endl;
    return 0;
}

void usage()
{
    std::cout << "Использование: caelestia-vpn-bench-2ctl <команда> [параметры]\n"
                 "  status [--json]\n  list\n"
                 "  run [--only id,id] [--vpn-only] [--preset balanced|latency|throughput]\n"
                 "      [--direct-mode yandex_ru|eu_unified] [--fast] [--apply-best]\n"
                 "      [--mode selective|full] [--json]\n"
                 "  switch-best [--preset ...] [--mode selective|full]\n"
                 "  switch --target <id> [--mode selective|full]\n"
                 "  clear\n  version\n";
}

} // namespace

int main(int argc, char **argv)
{
    QCoreApplication app(argc, argv);
    app.setApplicationName(QStringLiteral("caelestia-vpn-bench-2ctl"));
    const QStringList args = app.arguments().mid(1);
    if (args.isEmpty()) {
        usage();
        return 1;
    }
    const QString cmd = args.first();
    auto valueAfter = [&](const QString &flag) -> QString {
        const int i = args.indexOf(flag);
        return (i >= 0 && i + 1 < args.size()) ? args.at(i + 1) : QString();
    };
    if (cmd == "--version" || cmd == "version") {
        std::cout << "caelestia-vpn-bench-2ctl " << kVersion << std::endl;
        return 0;
    }
    if (cmd == "--help" || cmd == "-h" || cmd == "help") {
        usage();
        return 0;
    }
    if (cmd == "status")
        return cmdStatus(args.contains("--json"));
    if (cmd == "list")
        return cmdList();
    if (cmd == "clear")
        return cmdClear();
    if (cmd == "run") {
        QJsonObject p;
        const QString only = valueAfter("--only");
        if (!only.isEmpty()) {
            QStringList ids;
            for (const QString &s : only.split(',', Qt::SkipEmptyParts))
                if (!s.trimmed().isEmpty())
                    ids << s.trimmed();
            p["only"] = QJsonArray::fromStringList(ids);
        }
        if (args.contains("--vpn-only"))
            p["vpn_only"] = true;
        const QString preset = valueAfter("--preset");
        if (!preset.isEmpty()) {
            if (preset != "balanced" && preset != "latency" && preset != "throughput") {
                std::cerr << "Недопустимый пресет: " << preset.toStdString() << ". Доступно: "
                          << presetsList().toStdString() << std::endl;
                return 2;
            }
            p["preset"] = preset;
        }
        const QString dm = valueAfter("--direct-mode");
        if (!dm.isEmpty()) {
            if (dm != "yandex_ru" && dm != "eu_unified") {
                std::cerr << "Недопустимый режим прямого канала: " << dm.toStdString() << std::endl;
                return 2;
            }
            p["direct_mode"] = dm;
        }
        if (args.contains("--fast"))
            p["duration_mode"] = "fast";
        if (args.contains("--apply-best"))
            p["apply_best"] = true;
        const QString mode = valueAfter("--mode");
        if (!mode.isEmpty()) {
            if (mode != "selective" && mode != "full") {
                std::cerr << "Недопустимый режим: " << mode.toStdString() << std::endl;
                return 2;
            }
            p["mode"] = mode;
        }
        return cmdRun(p, args.contains("--json"));
    }
    if (cmd == "switch-best") {
        const QString preset = valueAfter("--preset");
        if (!preset.isEmpty() && preset != "balanced" && preset != "latency"
            && preset != "throughput") {
            std::cerr << "Недопустимый пресет: " << preset.toStdString() << std::endl;
            return 2;
        }
        const QString mode = valueAfter("--mode");
        if (!mode.isEmpty() && mode != "selective" && mode != "full") {
            std::cerr << "Недопустимый режим: " << mode.toStdString() << std::endl;
            return 2;
        }
        return cmdSwitchBest(preset, mode);
    }
    if (cmd == "switch") {
        const QString targetId = valueAfter("--target");
        const QString mode = valueAfter("--mode");
        if (!mode.isEmpty() && mode != "selective" && mode != "full") {
            std::cerr << "Недопустимый режим: " << mode.toStdString() << std::endl;
            return 2;
        }
        return cmdSwitchTarget(targetId, mode);
    }
    std::cerr << "Неизвестная команда: " << cmd.toStdString() << std::endl;
    usage();
    return 2;
}
