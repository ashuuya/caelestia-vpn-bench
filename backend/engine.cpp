// SPDX-License-Identifier: GPL-3.0-or-later
// Measurement engine: parity port of the original vpn_bench/engine.py.

#include "engine.h"

#include <QAbstractSocket>
#include <QByteArray>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QHash>
#include <QIODevice>
#include <QJsonDocument>
#include <QJsonParseError>
#include <QJsonValue>
#include <QMetaObject>
#include <QMutex>
#include <QMutexLocker>
#include <QProcess>
#include <QRandomGenerator>
#include <QRegularExpression>
#include <QSet>
#include <QSslConfiguration>
#include <QSslSocket>
#include <QUrl>

#include <algorithm>
#include <array>
#include <atomic>
#include <cerrno>
#include <chrono>
#include <cmath>
#include <condition_variable>
#include <cstring>
#include <exception>
#include <fcntl.h>
#include <functional>
#include <limits>
#include <memory>
#include <mutex>
#include <netdb.h>
#include <netinet/in.h>
#include <netinet/tcp.h>
#include <optional>
#include <poll.h>
#include <stdexcept>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <thread>
#include <unistd.h>
#include <arpa/inet.h>

namespace Bench {
namespace {

constexpr const char *kDefaultUplink = "enp34s0";
constexpr double kDnsTimeoutS = 3.0;
constexpr double kDnsTtlS = 30.0;
constexpr double kTargetBudgetS = 40.0;
constexpr int kPingMaxTimeouts = 2;

struct VpnBenchError : std::runtime_error {
    explicit VpnBenchError(const QString &msg)
        : std::runtime_error(msg.toUtf8().toStdString()) {}
};

struct AbortedError : std::runtime_error {
    AbortedError()
        : std::runtime_error("aborted") {}
};

double monoNow()
{
    using namespace std::chrono;
    return duration<double>(steady_clock::now().time_since_epoch()).count();
}

void sleepMs(int ms)
{
    std::this_thread::sleep_for(std::chrono::milliseconds(ms));
}

double roundTo(double value, int digits)
{
    const double p = std::pow(10.0, digits);
    return std::nearbyint(value * p) / p;
}

QString fmtG(double v)
{
    QString s = QString::number(v, 'g', 6);
    return s;
}

QString fmt1(double v)
{
    return QString::number(v, 'f', 1);
}

bool pyTruthy(const QJsonValue &v)
{
    if (v.isUndefined() || v.isNull())
        return false;
    if (v.isBool())
        return v.toBool();
    if (v.isDouble())
        return v.toDouble() != 0.0;
    if (v.isString())
        return !v.toString().isEmpty();
    if (v.isArray())
        return !v.toArray().isEmpty();
    if (v.isObject())
        return !v.toObject().isEmpty();
    return false;
}

QString pyStr(const QJsonValue &v)
{
    if (v.isUndefined())
        return QString();
    if (v.isNull())
        return QStringLiteral("None");
    if (v.isString())
        return v.toString();
    if (v.isBool())
        return v.toBool() ? QStringLiteral("True") : QStringLiteral("False");
    if (v.isDouble()) {
        const double d = v.toDouble();
        if (std::isfinite(d) && d == std::floor(d) && std::fabs(d) < 1e15)
            return QString::number(static_cast<qint64>(d));
        return QString::number(d, 'g', 17);
    }
    if (v.isArray())
        return QString::fromUtf8(QJsonDocument(v.toArray()).toJson(QJsonDocument::Compact));
    if (v.isObject())
        return QString::fromUtf8(QJsonDocument(v.toObject()).toJson(QJsonDocument::Compact));
    return QString();
}

QStringList jsonArrayToStrings(const QJsonArray &arr)
{
    QStringList out;
    for (const auto &v : arr)
        out << pyStr(v);
    return out;
}

QJsonArray stringsToJson(const QStringList &list)
{
    QJsonArray a;
    for (const QString &s : list)
        a.append(s);
    return a;
}

QString configDirImpl()
{
    QString base = qEnvironmentVariable("XDG_CONFIG_HOME");
    if (base.isEmpty())
        base = QDir::homePath() + QStringLiteral("/.config");
    const QString d = base + QStringLiteral("/caelestia-vpn-bench-2");
    QDir().mkpath(d);
    ::chmod(QFile::encodeName(d).constData(), 0700);
    return d;
}

QString stateDirImpl()
{
    QString base = qEnvironmentVariable("XDG_STATE_HOME");
    if (base.isEmpty())
        base = QDir::homePath() + QStringLiteral("/.local/state");
    const QString d = base + QStringLiteral("/caelestia-vpn-bench-2");
    QDir().mkpath(d);
    ::chmod(QFile::encodeName(d).constData(), 0700);
    return d;
}

QString runtimeDirImpl()
{
    QString base = qEnvironmentVariable("XDG_RUNTIME_DIR");
    if (base.isEmpty() || !QFileInfo(base).isDir())
        base = QStringLiteral("/tmp/caelestia-vpn-bench-2-%1").arg(static_cast<qint64>(::getuid()));
    const QString d = base + QStringLiteral("/caelestia-vpn-bench-2");
    QDir().mkpath(d);
    ::chmod(QFile::encodeName(d).constData(), 0700);
    return d;
}

QString shellJsonPathImpl()
{
    QString override = qEnvironmentVariable("VPN_BENCH_SHELL_JSON");
    if (!override.isEmpty()) {
        if (override == QStringLiteral("~"))
            return QDir::homePath();
        if (override.startsWith(QStringLiteral("~/")))
            return QDir::homePath() + override.mid(1);
        return override;
    }
    return QDir::homePath() + QStringLiteral("/.config/caelestia/shell.json");
}

void atomicWriteText(const QString &path, const QByteArray &content, mode_t mode = 0600)
{
    const QString parent = QFileInfo(path).absolutePath();
    if (!parent.isEmpty() && !QDir(parent).exists())
        QDir().mkpath(parent);

    QByteArray tmpl = QFile::encodeName(parent + QStringLiteral("/.") + QFileInfo(path).fileName()
                                         + QStringLiteral(".tmp-XXXXXX"));
    tmpl.append('\0');
    const int fd = ::mkstemp(tmpl.data());
    if (fd < 0)
        throw VpnBenchError(QStringLiteral("Не удалось создать временный файл: %1")
                                .arg(QString::fromLocal8Bit(std::strerror(errno))));
    const QString tmpPath = QFile::decodeName(tmpl.constData());
    auto cleanup = [&]() {
        ::close(fd);
        ::unlink(tmpl.constData());
    };

    qint64 off = 0;
    while (off < content.size()) {
        const ssize_t n = ::write(fd, content.constData() + off,
                                  static_cast<size_t>(content.size() - off));
        if (n < 0) {
            if (errno == EINTR)
                continue;
            const QString err = QString::fromLocal8Bit(std::strerror(errno));
            cleanup();
            throw VpnBenchError(QStringLiteral("Ошибка записи: %1").arg(err));
        }
        off += n;
    }
    if (::fsync(fd) != 0) {
        const QString err = QString::fromLocal8Bit(std::strerror(errno));
        cleanup();
        throw VpnBenchError(QStringLiteral("Ошибка fsync: %1").arg(err));
    }
    if (::fchmod(fd, mode) != 0) {
        const QString err = QString::fromLocal8Bit(std::strerror(errno));
        cleanup();
        throw VpnBenchError(QStringLiteral("Ошибка chmod: %1").arg(err));
    }
    ::close(fd);
    if (::rename(tmpl.constData(), QFile::encodeName(path).constData()) != 0) {
        const QString err = QString::fromLocal8Bit(std::strerror(errno));
        ::unlink(tmpl.constData());
        throw VpnBenchError(QStringLiteral("Ошибка переименования: %1").arg(err));
    }
    Q_UNUSED(tmpPath)
}

QByteArray prettyJson(const QJsonObject &obj)
{
    QByteArray out = QJsonDocument(obj).toJson(QJsonDocument::Indented);
    if (!out.endsWith('\n'))
        out.append('\n');
    return out;
}

struct ProcResult {
    bool started = false;
    bool finished = false;
    bool timeout = false;
    int exitCode = -1;
    QByteArray out;
    QByteArray err;
};

ProcResult runProcess(const QStringList &cmd, int timeoutMs)
{
    ProcResult r;
    if (cmd.isEmpty())
        return r;
    QProcess p;
    p.setProgram(cmd.first());
    p.setArguments(cmd.mid(1));
    p.setProcessChannelMode(QProcess::SeparateChannels);
    const auto t0 = std::chrono::steady_clock::now();
    p.start();
    const int startBudget = std::max(1, timeoutMs);
    if (!p.waitForStarted(startBudget)) {
        const auto elapsed = std::chrono::duration_cast<std::chrono::milliseconds>(
                                 std::chrono::steady_clock::now() - t0)
                                 .count();
        if (p.state() != QProcess::NotRunning) {
            p.kill();
            p.waitForFinished(500);
            r.timeout = true;
        } else if (elapsed >= timeoutMs) {
            r.timeout = true;
        }
        return r;
    }
    r.started = true;
    const auto elapsed = std::chrono::duration_cast<std::chrono::milliseconds>(
                             std::chrono::steady_clock::now() - t0)
                             .count();
    const int remaining = static_cast<int>(timeoutMs - elapsed);
    if (remaining <= 0 || !p.waitForFinished(std::max(1, remaining))) {
        r.timeout = true;
        p.kill();
        p.waitForFinished(500);
        r.out = p.readAllStandardOutput();
        r.err = p.readAllStandardError();
        r.exitCode = p.exitCode();
        return r;
    }
    r.finished = true;
    r.out = p.readAllStandardOutput();
    r.err = p.readAllStandardError();
    r.exitCode = p.exitCode();
    return r;
}

bool pathIsFile(const QString &path)
{
    return !path.isEmpty() && QFileInfo(path).isFile();
}

bool pathIsExecutableFile(const QString &path)
{
    if (!pathIsFile(path))
        return false;
    return ::access(QFile::encodeName(path).constData(), X_OK) == 0;
}

QJsonObject resultDefaults()
{
    QJsonObject o;
    o[QStringLiteral("target_id")] = QString();
    o[QStringLiteral("display_name")] = QString();
    o[QStringLiteral("protocol")] = QString();
    o[QStringLiteral("is_direct")] = false;
    o[QStringLiteral("status")] = QStringLiteral("pending");
    o[QStringLiteral("error")] = QString();
    o[QStringLiteral("exit_loc")] = QStringLiteral("—");
    o[QStringLiteral("ping_ms")] = 0.0;
    o[QStringLiteral("jitter_ms")] = 0.0;
    o[QStringLiteral("loss_pct")] = 0.0;
    o[QStringLiteral("ttfb_ms")] = 0.0;
    o[QStringLiteral("download_mbps")] = 0.0;
    o[QStringLiteral("upload_mbps")] = 0.0;
    o[QStringLiteral("score")] = 0.0;
    o[QStringLiteral("is_best")] = false;
    o[QStringLiteral("measured_at")] = QString();
    o[QStringLiteral("backend_note")] = QString();
    return o;
}

const QSet<QString> &resultKeys()
{
    static const QSet<QString> keys = {
        QStringLiteral("target_id"), QStringLiteral("display_name"), QStringLiteral("protocol"),
        QStringLiteral("is_direct"), QStringLiteral("status"), QStringLiteral("error"),
        QStringLiteral("exit_loc"), QStringLiteral("ping_ms"), QStringLiteral("jitter_ms"),
        QStringLiteral("loss_pct"), QStringLiteral("ttfb_ms"), QStringLiteral("download_mbps"),
        QStringLiteral("upload_mbps"), QStringLiteral("score"), QStringLiteral("is_best"),
        QStringLiteral("measured_at"), QStringLiteral("backend_note"),
    };
    return keys;
}

QJsonObject canonicalizeResult(const QJsonObject &in)
{
    QJsonObject out = resultDefaults();
    const QSet<QString> &allowed = resultKeys();
    for (auto it = in.begin(); it != in.end(); ++it) {
        if (allowed.contains(it.key()))
            out[it.key()] = it.value();
    }
    return out;
}

QString resultTimestamp()
{
    return QDateTime::currentDateTime().toString(QStringLiteral("dd.MM.yyyy HH:mm:ss"));
}

QString historyTimestamp()
{
    return QDateTime::currentDateTime().toString(QStringLiteral("yyyy-MM-dd HH:mm:ss"));
}

QString isoLocalTimestamp()
{
    return QDateTime::currentDateTime().toString(QStringLiteral("yyyy-MM-ddTHH:mm:ss"));
}

QJsonObject makeResult(const Target &t, const QString &status = QStringLiteral("pending"),
                       const QString &error = QString())
{
    QJsonObject o = resultDefaults();
    o[QStringLiteral("target_id")] = t.id;
    o[QStringLiteral("display_name")] = t.displayName;
    o[QStringLiteral("protocol")] = t.protocol;
    o[QStringLiteral("is_direct")] = t.isDirect;
    o[QStringLiteral("status")] = status;
    o[QStringLiteral("error")] = error;
    return o;
}

// ---- DNS: resolve with timeout and cache ------------------------------------

QMutex &dnsMutex()
{
    static QMutex m;
    return m;
}

QHash<QString, QPair<QString, double>> &dnsCache()
{
    static QHash<QString, QPair<QString, double>> c;
    return c;
}

void dnsCacheClear()
{
    QMutexLocker lock(&dnsMutex());
    dnsCache().clear();
}

QString resolveV4(const QString &host, double timeoutS = kDnsTimeoutS)
{
    const double now = monoNow();
    {
        QMutexLocker lock(&dnsMutex());
        const auto it = dnsCache().constFind(host);
        if (it != dnsCache().constEnd() && it->second > now)
            return it->first;
    }

    struct DnsState {
        std::mutex m;
        std::condition_variable cv;
        bool done = false;
        QString ip;
        int gaiErr = 0;
    };
    auto st = std::make_shared<DnsState>();

    std::thread th([host, st]() {
        struct addrinfo hints;
        std::memset(&hints, 0, sizeof(hints));
        hints.ai_family = AF_INET;
        hints.ai_socktype = SOCK_STREAM;
        struct addrinfo *res = nullptr;
        const QByteArray hostBytes = host.toUtf8();
        const int rc = ::getaddrinfo(hostBytes.constData(), "443", &hints, &res);
        QString ip;
        if (rc == 0 && res) {
            auto *sin = reinterpret_cast<struct sockaddr_in *>(res->ai_addr);
            if (sin) {
                char buf[INET_ADDRSTRLEN];
                if (::inet_ntop(AF_INET, &sin->sin_addr, buf, sizeof(buf)))
                    ip = QString::fromLatin1(buf);
            }
        }
        if (res)
            ::freeaddrinfo(res);
        {
            std::lock_guard<std::mutex> lk(st->m);
            st->done = true;
            st->ip = ip;
            st->gaiErr = rc;
        }
        st->cv.notify_all();
    });

    {
        std::unique_lock<std::mutex> lk(st->m);
        const bool ready = st->cv.wait_for(lk, std::chrono::duration<double>(timeoutS),
                                           [&]() { return st->done; });
        if (!ready) {
            th.detach();
            throw VpnBenchError(QStringLiteral("DNS не ответил за %1 с: %2")
                                    .arg(fmtG(timeoutS), host));
        }
    }
    th.join();

    if (st->gaiErr != 0) {
        QString reason;
        const int code = st->gaiErr;
#ifdef EAI_AGAIN
        if (code == EAI_AGAIN) {
            reason = QStringLiteral("DNS не ответил (EAI_AGAIN)");
        } else
#endif
#ifdef EAI_NONAME
            if (code == EAI_NONAME) {
            reason = QStringLiteral("DNS: имя не найдено");
        } else
#endif
        {
            reason = QStringLiteral("DNS: %1").arg(QString::fromLocal8Bit(::gai_strerror(code)));
        }
        throw VpnBenchError(QStringLiteral("%1: %2").arg(reason, host));
    }
    if (st->ip.isEmpty())
        throw VpnBenchError(QStringLiteral("DNS не вернул IPv4: %1").arg(host));

    {
        QMutexLocker lock(&dnsMutex());
        dnsCache().insert(host, qMakePair(st->ip, now + kDnsTtlS));
    }
    return st->ip;
}

bool budgetLeft(double deadline, double needS)
{
    if (deadline < 0.0)
        return true;
    return (deadline - monoNow()) >= needS;
}

QString budgetError(double deadline)
{
    const double spent = deadline < 0.0
                             ? kTargetBudgetS
                             : std::max(0.0, kTargetBudgetS - (deadline - monoNow()));
    return QStringLiteral("Провайдер не уложился в %1 с (прошло %2 с)")
        .arg(fmtG(kTargetBudgetS), QString::number(spent, 'f', 0));
}

// ---- HTTP/TLS over IPv4 using Qt Network -----------------------------------

struct AbortToken {
    std::atomic<bool> *stop = nullptr;
    const QAtomicInt *cancel = nullptr;
    bool aborted() const
    {
        if (stop && stop->load())
            return true;
        if (cancel && cancel->loadAcquire() != 0)
            return true;
        return false;
    }
};

int connectIpv4(const QString &ip, int port, int timeoutMs, const AbortToken *abortToken)
{
    struct sockaddr_in addr;
    std::memset(&addr, 0, sizeof(addr));
    addr.sin_family = AF_INET;
    addr.sin_port = htons(static_cast<uint16_t>(port));
    const QByteArray ipBytes = ip.toLatin1();
    if (::inet_pton(AF_INET, ipBytes.constData(), &addr.sin_addr) != 1)
        throw std::runtime_error("invalid IPv4 address");

#ifdef SOCK_CLOEXEC
    int fd = ::socket(AF_INET, SOCK_STREAM | SOCK_CLOEXEC, 0);
#else
    int fd = ::socket(AF_INET, SOCK_STREAM, 0);
#endif
    if (fd < 0)
        throw std::runtime_error(std::strerror(errno));
    int one = 1;
    ::setsockopt(fd, IPPROTO_TCP, TCP_NODELAY, &one, sizeof(one));
    const int flags = ::fcntl(fd, F_GETFL, 0);
    if (flags >= 0)
        ::fcntl(fd, F_SETFL, flags | O_NONBLOCK);

    auto failClose = [&](const QString &msg) {
        ::close(fd);
        throw std::runtime_error(msg.toStdString());
    };

    if (::connect(fd, reinterpret_cast<struct sockaddr *>(&addr), sizeof(addr)) != 0) {
        if (errno != EINPROGRESS)
            failClose(QString::fromLocal8Bit(std::strerror(errno)));
        const double deadline = monoNow() + timeoutMs / 1000.0;
        while (true) {
            if (abortToken && abortToken->aborted()) {
                ::close(fd);
                throw AbortedError();
            }
            const double rem = deadline - monoNow();
            if (rem <= 0.0)
                failClose(QStringLiteral("Connection timed out"));
            int sliceMs = static_cast<int>(std::min(1000.0, std::max(1.0, rem * 1000.0)));
            if (abortToken)
                sliceMs = std::min(sliceMs, 100);
            struct pollfd pfd;
            pfd.fd = fd;
            pfd.events = POLLOUT;
            pfd.revents = 0;
            const int pr = ::poll(&pfd, 1, sliceMs);
            if (pr < 0) {
                if (errno == EINTR)
                    continue;
                failClose(QString::fromLocal8Bit(std::strerror(errno)));
            }
            if (pr == 0)
                continue;
            int err = 0;
            socklen_t len = sizeof(err);
            if (::getsockopt(fd, SOL_SOCKET, SO_ERROR, &err, &len) != 0)
                failClose(QString::fromLocal8Bit(std::strerror(errno)));
            if (err != 0)
                failClose(QString::fromLocal8Bit(std::strerror(err)));
            return fd;
        }
    }
    return fd;
}

struct HttpConn {
    QSslSocket *sock = nullptr;
    QByteArray buf;
    int timeoutMs = 6500;
    AbortToken abortToken;

    bool chunked = false;
    bool eofMode = false;
    bool responseDone = true;
    bool willClose = false;
    qint64 remaining = 0;
    qint64 chunkLeft = -1;
    bool chunkedDone = false;

    ~HttpConn() { close(); }

    bool usable() const
    {
        return sock && !willClose && sock->state() == QAbstractSocket::ConnectedState;
    }

    void close()
    {
        if (sock) {
            sock->abort();
            delete sock;
            sock = nullptr;
        }
        buf.clear();
    }

    bool aborted() const { return abortToken.aborted(); }

    QByteArray readMore()
    {
        const double deadline = monoNow() + timeoutMs / 1000.0;
        while (true) {
            if (sock->bytesAvailable() > 0)
                return sock->readAll();
            if (aborted())
                throw AbortedError();
            if (sock->state() != QAbstractSocket::ConnectedState)
                return QByteArray();
            const double rem = deadline - monoNow();
            if (rem <= 0.0)
                throw std::runtime_error("timed out");
            const bool abortable = abortToken.stop || abortToken.cancel;
            const int waitMs = abortable
                                   ? static_cast<int>(std::min(100.0, std::max(1.0, rem * 1000.0)))
                                   : static_cast<int>(std::max(1.0, rem * 1000.0));
            sock->waitForReadyRead(waitMs);
            if (sock->bytesAvailable() > 0)
                return sock->readAll();
            if (sock->state() != QAbstractSocket::ConnectedState)
                return QByteArray();
            if (monoNow() >= deadline)
                throw std::runtime_error("timed out");
        }
    }

    void writeRaw(const QByteArray &data)
    {
        qint64 off = 0;
        const double deadline = monoNow() + timeoutMs / 1000.0;
        while (off < data.size()) {
            if (aborted())
                throw AbortedError();
            const qint64 n = sock->write(data.constData() + off, data.size() - off);
            if (n < 0)
                throw std::runtime_error(sock->errorString().toStdString());
            if (n == 0)
                throw std::runtime_error("socket write failed");
            off += n;
            while (sock->bytesToWrite() > 0) {
                if (aborted())
                    throw AbortedError();
                const double rem = deadline - monoNow();
                if (rem <= 0.0)
                    throw std::runtime_error("timed out");
                const bool abortable = abortToken.stop || abortToken.cancel;
                const int waitMs = abortable
                                       ? static_cast<int>(std::min(100.0, std::max(1.0, rem * 1000.0)))
                                       : static_cast<int>(std::max(1.0, rem * 1000.0));
                const bool ok = sock->waitForBytesWritten(waitMs);
                if (!ok && sock->bytesToWrite() > 0) {
                    if (aborted())
                        throw AbortedError();
                    if (sock->state() != QAbstractSocket::ConnectedState)
                        throw std::runtime_error("socket closed");
                    if (monoNow() >= deadline)
                        throw std::runtime_error("timed out");
                }
            }
        }
    }

    struct RespMeta {
        int status = 0;
        QHash<QByteArray, QByteArray> headers;
    };

    void setupBody(const RespMeta &meta)
    {
        chunked = false;
        eofMode = false;
        chunkedDone = false;
        chunkLeft = -1;
        remaining = 0;
        responseDone = false;

        const int st = meta.status;
        if (st == 204 || st == 304 || (st >= 100 && st < 200)) {
            responseDone = true;
            return;
        }
        const QByteArray te = meta.headers.value("transfer-encoding").toLower();
        if (te.contains("chunked")) {
            chunked = true;
            return;
        }
        if (meta.headers.contains("content-length")) {
            bool ok = false;
            const qint64 len = meta.headers.value("content-length").trimmed().toLongLong(&ok);
            if (!ok || len < 0)
                throw std::runtime_error("bad content-length");
            remaining = len;
            if (remaining == 0)
                responseDone = true;
            return;
        }
        eofMode = true;
    }

    RespMeta readHead()
    {
        RespMeta meta;
        while (true) {
            int idx = buf.indexOf("\r\n\r\n");
            while (idx < 0) {
                if (buf.size() > 65536)
                    throw std::runtime_error("HTTP header too large");
                const QByteArray more = readMore();
                if (more.isEmpty())
                    throw std::runtime_error("connection closed before response");
                buf.append(more);
                idx = buf.indexOf("\r\n\r\n");
            }
            const QByteArray head = buf.left(idx);
            buf.remove(0, idx + 4);

            const QList<QByteArray> lines = head.split('\n');
            if (lines.isEmpty())
                throw std::runtime_error("empty HTTP response");
            QByteArray first = lines.first();
            if (first.endsWith('\r'))
                first.chop(1);
            const QList<QByteArray> statusParts = first.split(' ');
            if (statusParts.size() < 2)
                throw std::runtime_error("bad HTTP status line");
            const QByteArray version = statusParts.at(0);
            bool ok = false;
            meta.status = statusParts.at(1).toInt(&ok);
            if (!ok)
                throw std::runtime_error("bad HTTP status code");
            meta.headers.clear();
            for (int i = 1; i < lines.size(); ++i) {
                QByteArray line = lines.at(i);
                if (line.endsWith('\r'))
                    line.chop(1);
                const int colon = line.indexOf(':');
                if (colon <= 0)
                    continue;
                const QByteArray key = line.left(colon).trimmed().toLower();
                const QByteArray val = line.mid(colon + 1).trimmed();
                meta.headers.insert(key, val);
            }
            if (meta.status >= 100 && meta.status < 200 && meta.status != 101)
                continue;
            const QByteArray connHdr = meta.headers.value("connection").toLower();
            const bool http10 = version.endsWith("/1.0");
            willClose = connHdr.contains("close") || (http10 && !connHdr.contains("keep-alive"));
            setupBody(meta);
            return meta;
        }
    }

    QByteArray readChunked(qint64 maxLen)
    {
        if (chunkedDone)
            return QByteArray();
        while (true) {
            if (chunkLeft < 0) {
                int idx = buf.indexOf("\r\n");
                while (idx < 0) {
                    const QByteArray more = readMore();
                    if (more.isEmpty())
                        throw std::runtime_error("incomplete chunk header");
                    buf.append(more);
                    idx = buf.indexOf("\r\n");
                }
                QByteArray line = buf.left(idx);
                buf.remove(0, idx + 2);
                const int semi = line.indexOf(';');
                if (semi >= 0)
                    line = line.left(semi);
                line = line.trimmed();
                bool ok = false;
                const qint64 size = line.toLongLong(&ok, 16);
                if (!ok || size < 0)
                    throw std::runtime_error("bad chunk size");
                if (size == 0) {
                    while (true) {
                        int i2 = buf.indexOf("\r\n");
                        while (i2 < 0) {
                            const QByteArray more = readMore();
                            if (more.isEmpty())
                                break;
                            buf.append(more);
                            i2 = buf.indexOf("\r\n");
                        }
                        if (i2 < 0)
                            break;
                        const QByteArray tl = buf.left(i2);
                        buf.remove(0, i2 + 2);
                        if (tl.isEmpty())
                            break;
                    }
                    chunkedDone = true;
                    responseDone = true;
                    return QByteArray();
                }
                chunkLeft = size;
            }
            if (chunkLeft > 0) {
                while (buf.isEmpty()) {
                    const QByteArray more = readMore();
                    if (more.isEmpty())
                        throw std::runtime_error("incomplete chunk");
                    buf.append(more);
                }
                const qint64 take = std::min({maxLen, chunkLeft, static_cast<qint64>(buf.size())});
                if (take > 0) {
                    const QByteArray out = buf.left(static_cast<int>(take));
                    buf.remove(0, static_cast<int>(take));
                    chunkLeft -= take;
                    if (chunkLeft == 0) {
                        while (buf.size() < 2) {
                            const QByteArray more = readMore();
                            if (more.isEmpty())
                                throw std::runtime_error("incomplete chunk end");
                            buf.append(more);
                        }
                        if (!buf.startsWith("\r\n"))
                            throw std::runtime_error("bad chunk end");
                        buf.remove(0, 2);
                        chunkLeft = -1;
                    }
                    return out;
                }
            }
        }
    }

    QByteArray readBodyChunk(qint64 maxLen)
    {
        if (maxLen <= 0 || responseDone)
            return QByteArray();
        if (chunked)
            return readChunked(maxLen);
        if (eofMode) {
            if (!buf.isEmpty()) {
                const int take = static_cast<int>(std::min<qint64>(maxLen, buf.size()));
                const QByteArray out = buf.left(take);
                buf.remove(0, take);
                return out;
            }
            const QByteArray more = readMore();
            if (more.isEmpty()) {
                eofMode = false;
                responseDone = true;
                return QByteArray();
            }
            const int take = static_cast<int>(std::min<qint64>(maxLen, more.size()));
            const QByteArray out = more.left(take);
            if (take < more.size())
                buf.append(more.mid(take));
            return out;
        }
        // Content-Length framing
        if (remaining <= 0) {
            responseDone = true;
            return QByteArray();
        }
        while (buf.isEmpty()) {
            const QByteArray more = readMore();
            if (more.isEmpty())
                throw std::runtime_error("incomplete read");
            buf.append(more);
        }
        const qint64 take = std::min({maxLen, remaining, static_cast<qint64>(buf.size())});
        const QByteArray out = buf.left(static_cast<int>(take));
        buf.remove(0, static_cast<int>(take));
        remaining -= take;
        if (remaining == 0)
            responseDone = true;
        return out;
    }

    void drainBody()
    {
        while (!responseDone) {
            const QByteArray chunk = readBodyChunk(65536);
            if (chunk.isEmpty() && responseDone)
                break;
        }
    }

    QByteArray readBodyAll(int maxBytes)
    {
        QByteArray out;
        while (out.size() < maxBytes) {
            const QByteArray chunk = readBodyChunk(maxBytes - out.size());
            if (chunk.isEmpty())
                break;
            out.append(chunk);
        }
        return out;
    }

    void sendGet(const QString &pathQuery, const QString &hostHeader,
                 const QList<QPair<QString, QString>> &headers)
    {
        QByteArray req = "GET " + pathQuery.toUtf8() + " HTTP/1.1\r\n";
        req += "Host: " + hostHeader.toUtf8() + "\r\n";
        for (const auto &h : headers)
            req += h.first.toUtf8() + ": " + h.second.toUtf8() + "\r\n";
        req += "\r\n";
        writeRaw(req);
    }
};

std::unique_ptr<HttpConn> openHttpsMeasured(const QString &host, int port, double timeoutS,
                                            std::atomic<bool> *stop = nullptr,
                                            const QAtomicInt *cancel = nullptr,
                                            double *handshakeMs = nullptr)
{
    const QString ip = resolveV4(host);
    const double t0 = monoNow();
    AbortToken token;
    token.stop = stop;
    token.cancel = cancel;
    const int timeoutMs = std::max(1, static_cast<int>(std::llround(timeoutS * 1000.0)));
    const int fd = connectIpv4(ip, port, timeoutMs, &token);

    auto *tls = new QSslSocket();
    QSslConfiguration cfg = QSslConfiguration::defaultConfiguration();
    cfg.setPeerVerifyMode(QSslSocket::VerifyPeer);
    tls->setSslConfiguration(cfg);
    tls->setPeerVerifyName(host);
    if (!tls->setSocketDescriptor(static_cast<qintptr>(fd), QAbstractSocket::ConnectedState,
                                  QIODevice::ReadWrite)) {
        const QString err = tls->errorString();
        ::close(fd);
        delete tls;
        throw std::runtime_error(("TLS socket: " + err).toStdString());
    }
    tls->setSocketOption(QAbstractSocket::LowDelayOption, true);
    tls->startClientEncryption();
    if (!tls->waitForEncrypted(timeoutMs) || !tls->isEncrypted()) {
        const QString err = tls->errorString();
        tls->abort();
        delete tls;
        throw std::runtime_error(("TLS: " + err).toStdString());
    }
    if (handshakeMs)
        *handshakeMs = (monoNow() - t0) * 1000.0;

    auto conn = std::make_unique<HttpConn>();
    conn->sock = tls;
    conn->timeoutMs = timeoutMs;
    conn->abortToken = token;
    return conn;
}

// ---- URL helpers ------------------------------------------------------------

struct UrlParts {
    QString host;
    QString netloc;
    int port = 443;
    QString pathQuery;
};

UrlParts parseHttpsUrl(const QString &url)
{
    QUrl u(url, QUrl::StrictMode);
    if (!u.isValid() || u.scheme() != QStringLiteral("https") || u.host().isEmpty())
        throw std::runtime_error("invalid HTTPS URL");
    UrlParts p;
    p.host = u.host();
    p.port = u.port(443);
    p.netloc = p.host;
    if (u.port() != -1 && u.port() != 443)
        p.netloc += QStringLiteral(":") + QString::number(p.port);
    QString path = u.path(QUrl::FullyEncoded);
    if (path.isEmpty())
        path = QStringLiteral("/");
    QString query = u.query(QUrl::FullyEncoded);
    p.pathQuery = path + (query.isEmpty() ? QString() : QStringLiteral("?") + query);
    return p;
}

QString withRid(const QString &pathAndQuery)
{
    const QChar sep = pathAndQuery.contains('?') ? '&' : '?';
    const int rid = QRandomGenerator::global()->bounded(1000000, 10000000);
    return pathAndQuery + sep + QStringLiteral("rid=") + QString::number(rid);
}

// ---- Endpoints --------------------------------------------------------------

struct EndpointBundle {
    QStringList latUrls;
    QStringList dlUrls;
    QStringList ulUrls;
    QList<QPair<QString, QString>> extraLatHeaders;
    QString note;
    QString locHint;
};

struct Candidate {
    EndpointBundle bundle;
    bool useRid = true;
};

QString parseYandexLocHint(const QString &hostname)
{
    const QString h = hostname.toLower();
    QRegularExpression re1(QStringLiteral("cloudcdn-ru([a-z]{3})\\d"));
    auto m = re1.match(h);
    if (m.hasMatch())
        return QStringLiteral("RU · ") + m.captured(1).toUpper();
    QRegularExpression re2(QStringLiteral("cloudcdn-([a-z]{3})-"));
    auto m2 = re2.match(h);
    if (m2.hasMatch())
        return QStringLiteral("CDN · ") + m2.captured(1).toUpper();
    return QStringLiteral("RU · Яндекс CDN");
}

std::optional<EndpointBundle> fetchYandexProbes(double timeoutS = 6.0)
{
    try {
        const qint64 ms = QDateTime::currentMSecsSinceEpoch();
        const QString path = QStringLiteral("/internet/api/v0/get-probes?t=%1").arg(ms);
        auto conn = openHttpsMeasured(QStringLiteral("yandex.ru"), 443, timeoutS);
        QList<QPair<QString, QString>> headers;
        headers << qMakePair(QStringLiteral("User-Agent"),
                             QStringLiteral("Mozilla/5.0 (X11; Linux x86_64) Chrome/130.0.0.0 Safari/537.36"))
                << qMakePair(QStringLiteral("Referer"), QStringLiteral("https://yandex.ru/internet/"))
                << qMakePair(QStringLiteral("Origin"), QStringLiteral("https://yandex.ru"))
                << qMakePair(QStringLiteral("Accept-Encoding"), QStringLiteral("identity"))
                << qMakePair(QStringLiteral("Cache-Control"), QStringLiteral("no-cache"))
                << qMakePair(QStringLiteral("Connection"), QStringLiteral("close"));
        conn->sendGet(path, QStringLiteral("yandex.ru"), headers);
        const auto meta = conn->readHead();
        if (meta.status < 200 || meta.status >= 300)
            return std::nullopt;
        const QByteArray body = conn->readBodyAll(65536);
        const QJsonDocument doc = QJsonDocument::fromJson(body);
        if (!doc.isObject())
            return std::nullopt;
        const QJsonObject cfg = doc.object();

        auto probeUrls = [](const QJsonObject &section, const QString &filter) {
            QStringList out;
            const QJsonArray probes = section.value(QStringLiteral("probes")).toArray();
            for (const auto &pv : probes) {
                if (!pv.isObject())
                    continue;
                const QJsonObject p = pv.toObject();
                const QJsonValue uv = p.value(QStringLiteral("url"));
                if (!pyTruthy(uv))
                    continue;
                const QString u = pyStr(uv);
                if (filter.isEmpty() || u.contains(filter))
                    out << u;
            }
            if (out.isEmpty() && !filter.isEmpty()) {
                for (const auto &pv : probes) {
                    if (!pv.isObject())
                        continue;
                    const QJsonObject p = pv.toObject();
                    const QJsonValue uv = p.value(QStringLiteral("url"));
                    if (pyTruthy(uv))
                        out << pyStr(uv);
                }
            }
            return out;
        };

        const QStringList lat = probeUrls(cfg.value(QStringLiteral("latency")).toObject(), QString());
        const QStringList dl = probeUrls(cfg.value(QStringLiteral("download")).toObject(),
                                         QStringLiteral("50mb"));
        QStringList ul;
        {
            const QJsonArray probes = cfg.value(QStringLiteral("upload")).toObject()
                                          .value(QStringLiteral("probes")).toArray();
            for (const auto &pv : probes) {
                if (!pv.isObject())
                    continue;
                const QJsonObject p = pv.toObject();
                const QJsonValue uv = p.value(QStringLiteral("url"));
                if (!pyTruthy(uv))
                    continue;
                if (pyTruthy(p.value(QStringLiteral("timeout"))))
                    continue;
                ul << pyStr(uv);
            }
            if (ul.isEmpty()) {
                for (const auto &pv : probes) {
                    if (!pv.isObject())
                        continue;
                    const QJsonObject p = pv.toObject();
                    const QJsonValue uv = p.value(QStringLiteral("url"));
                    if (pyTruthy(uv))
                        ul << pyStr(uv);
                }
            }
        }
        if (!lat.isEmpty() && !dl.isEmpty() && !ul.isEmpty()) {
            EndpointBundle b;
            b.latUrls = lat;
            b.dlUrls = dl;
            b.ulUrls = ul;
            b.note = QStringLiteral("Яндекс CDN (региональный РФ)");
            return b;
        }
    } catch (...) {
    }
    return std::nullopt;
}

QString detectExitLocation(bool isDirect)
{
    if (isDirect)
        return QStringLiteral("RU · Провайдер");
    const QStringList hosts = {QStringLiteral("1.0.0.1"), QStringLiteral("speed.cloudflare.com")};
    for (const QString &host : hosts) {
        try {
            auto conn = openHttpsMeasured(host, 443, 4.5);
            QList<QPair<QString, QString>> headers;
            headers << qMakePair(QStringLiteral("User-Agent"), QStringLiteral("CaelestiaVpnBench/1.1"))
                    << qMakePair(QStringLiteral("Connection"), QStringLiteral("close"));
            conn->sendGet(QStringLiteral("/cdn-cgi/trace"), host, headers);
            const auto meta = conn->readHead();
            const QByteArray body = conn->readBodyAll(4096);
            if (meta.status == 200) {
                QHash<QString, QString> kv;
                const QString text = QString::fromUtf8(body);
                for (const QString &line : text.split('\n')) {
                    QString ln = line;
                    if (ln.endsWith('\r'))
                        ln.chop(1);
                    const int eq = ln.indexOf('=');
                    if (eq >= 0)
                        kv.insert(ln.left(eq), ln.mid(eq + 1));
                }
                const QString loc = kv.value(QStringLiteral("loc")).trimmed().toUpper();
                const QString colo = kv.value(QStringLiteral("colo")).trimmed().toUpper();
                if (!loc.isEmpty() && !colo.isEmpty())
                    return QStringLiteral("%1 · %2").arg(loc, colo);
                if (!loc.isEmpty())
                    return loc;
            }
        } catch (...) {
            continue;
        }
    }
    return QStringLiteral("VPN");
}

// ---- Latency ---------------------------------------------------------------

using SampleCb = std::function<void(int, int, double)>;

struct LatencyResult {
    double pingMs = 0.0;
    double jitterMs = 0.0;
    double lossPct = 0.0;
    double ttfbMs = 0.0;
    QString host;
};

LatencyResult measureLatencyUrls(const QStringList &latUrls,
                                 const QList<QPair<QString, QString>> &extraHeaders,
                                 int samples, const QAtomicInt *cancel, const SampleCb &onSample,
                                 double deadline)
{
    auto cancelled = [cancel]() { return cancel && cancel->loadAcquire() != 0; };
    QString bestUrl;
    double bestProbeRtt = std::numeric_limits<double>::infinity();
    double bestColdTtfb = 0.0;

    if (latUrls.size() > 1) {
        for (const QString &candU : latUrls) {
            if (cancelled())
                break;
            if (deadline >= 0.0 && monoNow() >= deadline)
                break;
            try {
                const UrlParts pu = parseHttpsUrl(candU);
                double hsMs = 0.0;
                auto conn = openHttpsMeasured(pu.host, pu.port, 3.5, nullptr, nullptr, &hsMs);
                QList<QPair<QString, QString>> hdr;
                hdr << qMakePair(QStringLiteral("User-Agent"), QStringLiteral("Mozilla/5.0"))
                    << qMakePair(QStringLiteral("Connection"), QStringLiteral("keep-alive"));
                for (const auto &h : extraHeaders)
                    hdr << h;
                const double t0 = monoNow();
                conn->sendGet(withRid(pu.pathQuery), pu.netloc, hdr);
                const auto m1 = conn->readHead();
                Q_UNUSED(m1)
                conn->drainBody();
                const double cold = hsMs + (monoNow() - t0) * 1000.0;
                const double t1 = monoNow();
                conn->sendGet(withRid(pu.pathQuery), pu.netloc, hdr);
                const auto m2 = conn->readHead();
                Q_UNUSED(m2)
                conn->drainBody();
                const double warmRtt = (monoNow() - t1) * 1000.0;
                if (warmRtt < bestProbeRtt) {
                    bestProbeRtt = warmRtt;
                    bestUrl = candU;
                    bestColdTtfb = cold;
                }
            } catch (...) {
                continue;
            }
        }
    }

    const QString chosenUrl = bestUrl.isEmpty() ? latUrls.at(0) : bestUrl;
    const UrlParts pu = parseHttpsUrl(chosenUrl);
    const QString host = pu.netloc;
    const QString basePq = pu.pathQuery;

    QList<QPair<QString, QString>> hdrs;
    hdrs << qMakePair(QStringLiteral("User-Agent"), QStringLiteral("Mozilla/5.0"))
         << qMakePair(QStringLiteral("Connection"), QStringLiteral("keep-alive"))
         << qMakePair(QStringLiteral("Cache-Control"), QStringLiteral("no-store"));
    for (const auto &h : extraHeaders)
        hdrs << h;

    std::unique_ptr<HttpConn> connMain;
    QList<double> rtts;
    QString lastDnsErr;
    int sent = 0;
    int lost = 0;
    double coldTtfbMs = bestColdTtfb;

    try {
        double hsMs = 0.0;
        connMain = openHttpsMeasured(pu.host, pu.port, 5.5, nullptr, nullptr, &hsMs);
        const double tFirst = monoNow();
        connMain->sendGet(withRid(basePq), host, hdrs);
        const auto mFirst = connMain->readHead();
        Q_UNUSED(mFirst)
        connMain->drainBody();
        if (coldTtfbMs <= 0.0)
            coldTtfbMs = hsMs + (monoNow() - tFirst) * 1000.0;

        int consecutiveFail = 0;
        for (int idx = 0; idx < samples; ++idx) {
            if (cancelled())
                break;
            if (deadline >= 0.0 && monoNow() >= deadline)
                break;
            ++sent;
            try {
                if (!connMain || !connMain->usable()) {
                    connMain.reset();
                    double dummy = 0.0;
                    connMain = openHttpsMeasured(pu.host, pu.port, 4.5, nullptr, nullptr, &dummy);
                    connMain->sendGet(withRid(basePq), host, hdrs);
                    const auto mw = connMain->readHead();
                    Q_UNUSED(mw)
                    connMain->drainBody();
                }
                const double t0 = monoNow();
                connMain->sendGet(withRid(basePq), host, hdrs);
                const auto meta = connMain->readHead();
                connMain->drainBody();
                if (meta.status != 200 && meta.status != 204 && meta.status != 206) {
                    ++lost;
                } else {
                    const double rtt = (monoNow() - t0) * 1000.0;
                    rtts.append(rtt);
                    consecutiveFail = 0;
                    if (onSample)
                        onSample(idx + 1, samples, rtt);
                }
            } catch (const VpnBenchError &e) {
                ++lost;
                ++consecutiveFail;
                if (consecutiveFail >= kPingMaxTimeouts)
                    lastDnsErr = QString::fromUtf8(e.what());
                if (consecutiveFail >= kPingMaxTimeouts)
                    break;
                connMain.reset();
                sleepMs(35);
                continue;
            } catch (const std::exception &) {
                ++lost;
                ++consecutiveFail;
                if (consecutiveFail >= kPingMaxTimeouts)
                    break;
                connMain.reset();
                sleepMs(35);
                continue;
            }
            sleepMs(35);
        }
    } catch (...) {
        connMain.reset();
        throw;
    }
    connMain.reset();

    if (rtts.isEmpty()) {
        if (!lastDnsErr.isEmpty())
            throw VpnBenchError(lastDnsErr);
        throw VpnBenchError(QStringLiteral("Узел %1 не ответил на серию замеров пинга").arg(host));
    }

    QList<double> sorted = rtts;
    std::sort(sorted.begin(), sorted.end());
    QList<double> trimmed = sorted;
    if (trimmed.size() >= 6)
        trimmed.removeLast();
    double sum = 0.0;
    for (double v : trimmed)
        sum += v;
    const double pingMs = sum / trimmed.size();
    double jitter = 0.0;
    if (rtts.size() >= 2) {
        double jsum = 0.0;
        for (int i = 0; i + 1 < rtts.size(); ++i)
            jsum += std::fabs(rtts.at(i + 1) - rtts.at(i));
        jitter = jsum / (rtts.size() - 1);
    }
    const double lossPct = (static_cast<double>(lost) / std::max(1, sent)) * 100.0;
    LatencyResult out;
    out.pingMs = roundTo(pingMs, 2);
    out.jitterMs = roundTo(jitter, 2);
    out.lossPct = roundTo(lossPct, 1);
    out.ttfbMs = roundTo(coldTtfbMs, 1);
    out.host = host;
    return out;
}

// ---- Throughput ------------------------------------------------------------

using TickCb = std::function<void(double, double, bool)>;

double windowedMbps(const QList<QPair<double, qint64>> &snaps, double windowS = 2.0)
{
    if (snaps.size() < 2)
        return 0.0;
    const double tNow = snaps.last().first;
    const qint64 bNow = snaps.last().second;
    const double tCut = tNow - windowS;
    int idx = 0;
    for (int i = 0; i < snaps.size(); ++i) {
        if (snaps.at(i).first <= tCut)
            idx = i;
        else
            break;
    }
    const double t0 = snaps.at(idx).first;
    const qint64 b0 = snaps.at(idx).second;
    const double dt = tNow - t0;
    if (dt <= 0.02)
        return 0.0;
    return ((static_cast<double>(bNow - b0) * 8.0) / (dt * 1000000.0));
}

double measureDownloadMbps(const QStringList &dlUrls, int workers, double warmupS,
                           double measureS, bool useRid, const QAtomicInt *cancel,
                           const TickCb &onTick)
{
    QList<UrlParts> parsed;
    for (const QString &u : dlUrls)
        parsed.append(parseHttpsUrl(u));
    if (parsed.isEmpty())
        throw VpnBenchError(QStringLiteral("Не удалось получить поток Download от тестового узла"));

    std::vector<std::atomic<qint64>> counts(static_cast<size_t>(workers));
    for (auto &c : counts)
        c.store(0);
    std::atomic<bool> stopEv{false};
    AbortToken token;
    token.stop = &stopEv;
    token.cancel = cancel;

    const double totalDur = warmupS + measureS;
    const double tStart = monoNow();
    std::atomic<double> deadline{tStart + totalDur};
    const double hardCap = tStart + totalDur + 3.5;

    auto cancelled = [cancel]() { return cancel && cancel->loadAcquire() != 0; };

    std::vector<std::thread> pool;
    pool.reserve(static_cast<size_t>(workers));
    for (int slot = 0; slot < workers; ++slot) {
        pool.emplace_back([&, slot]() {
            const UrlParts pu = parsed.at(slot % parsed.size());
            std::unique_ptr<HttpConn> conn;
            try {
                while (!stopEv.load() && monoNow() < deadline.load()) {
                    if (cancelled())
                        break;
                    try {
                        if (!conn || !conn->usable()) {
                            conn.reset();
                            conn = openHttpsMeasured(pu.host, pu.port, 6.5, &stopEv, cancel);
                        }
                        const QString reqPq = useRid ? withRid(pu.pathQuery) : pu.pathQuery;
                        QList<QPair<QString, QString>> headers;
                        headers << qMakePair(QStringLiteral("User-Agent"), QStringLiteral("Mozilla/5.0"))
                                << qMakePair(QStringLiteral("Referer"),
                                             QStringLiteral("https://yandex.ru/internet/"))
                                << qMakePair(QStringLiteral("Connection"), QStringLiteral("keep-alive"))
                                << qMakePair(QStringLiteral("Accept-Encoding"), QStringLiteral("identity"));
                        conn->sendGet(reqPq, pu.netloc, headers);
                        const auto meta = conn->readHead();
                        if (meta.status != 200 && meta.status != 206) {
                            conn->drainBody();
                            break;
                        }
                        while (!stopEv.load() && monoNow() < deadline.load()) {
                            if (cancelled())
                                break;
                            const QByteArray chunk = conn->readBodyChunk(262144);
                            if (chunk.isEmpty())
                                break;
                            counts[static_cast<size_t>(slot)].fetch_add(chunk.size());
                        }
                    } catch (const AbortedError &) {
                        conn.reset();
                        break;
                    } catch (const std::exception &) {
                        conn.reset();
                        if (stopEv.load() || cancelled())
                            break;
                        sleepMs(40);
                    }
                }
            } catch (...) {
                conn.reset();
            }
        });
    }

    QList<QPair<double, qint64>> allSnaps;
    bool hasFirstData = false;
    double firstDataT = 0.0;
    std::optional<QPair<double, qint64>> warmMark;
    auto sumCounts = [&]() {
        qint64 s = 0;
        for (auto &c : counts)
            s += c.load();
        return s;
    };

    while (true) {
        if (cancelled()) {
            stopEv.store(true);
            break;
        }
        const double now = monoNow();
        const qint64 curB = sumCounts();
        allSnaps.append(qMakePair(now, curB));

        if (curB > 0 && !hasFirstData) {
            hasFirstData = true;
            firstDataT = now;
            deadline.store(std::min(hardCap, firstDataT + totalDur));
        }

        const double dataElapsed = hasFirstData ? (now - firstDataT) : 0.0;
        const bool inWarmup = !hasFirstData || dataElapsed < warmupS;
        if (!inWarmup && !warmMark.has_value())
            warmMark = qMakePair(now, curB);

        const double liveMbps = windowedMbps(allSnaps, 1.4);
        const double frac = std::min(1.0, std::max(0.0, dataElapsed / std::max(0.5, totalDur)));
        if (onTick && curB > 0)
            onTick(roundTo(liveMbps, 1), frac, inWarmup);

        if (now >= deadline.load() || now >= hardCap) {
            stopEv.store(true);
            break;
        }
        sleepMs(100);
    }
    stopEv.store(true);
    for (auto &th : pool) {
        if (th.joinable())
            th.join();
    }

    double tEnd;
    qint64 bEnd;
    if (!allSnaps.isEmpty()) {
        tEnd = allSnaps.last().first;
        bEnd = allSnaps.last().second;
    } else {
        tEnd = monoNow();
        bEnd = sumCounts();
    }
    if (bEnd <= 0)
        throw VpnBenchError(QStringLiteral("Не удалось получить поток Download от тестового узла"));

    if (warmMark.has_value() && (tEnd - warmMark->first) >= 0.4
        && (bEnd - warmMark->second) > 0) {
        const double steady = (static_cast<double>(bEnd - warmMark->second) * 8.0)
                              / ((tEnd - warmMark->first) * 1000000.0);
        return roundTo(steady, 1);
    }
    const double fallbackDt = std::max(0.15, tEnd - tStart);
    return roundTo((static_cast<double>(bEnd) * 8.0) / (fallbackDt * 1000000.0), 1);
}

double measureUploadMbps(const QStringList &ulUrls, int workers, double warmupS,
                         double measureS, bool useRid, const QAtomicInt *cancel,
                         const TickCb &onTick)
{
    QList<UrlParts> parsed;
    for (const QString &u : ulUrls)
        parsed.append(parseHttpsUrl(u));
    if (parsed.isEmpty())
        throw VpnBenchError(QStringLiteral("Не удалось получить подтверждение HTTP 200 при тесте Upload"));

    static const QByteArray uploadBuf = QByteArray(2 * 1024 * 1024, '0');
    constexpr int kUploadSlice = 65536;
    const int bodyLen = uploadBuf.size();
    const QByteArray clenStr = QByteArray::number(bodyLen);

    std::vector<std::atomic<qint64>> liveWireCounts(static_cast<size_t>(workers));
    for (auto &c : liveWireCounts)
        c.store(0);
    struct AckRecord {
        double t0;
        double t1;
        int bytes;
    };
    std::mutex ackMutex;
    QList<AckRecord> ackedRecords;

    std::atomic<bool> stopEv{false};
    const double totalDur = warmupS + measureS;
    const double tStart = monoNow();
    std::atomic<double> deadline{tStart + totalDur};
    const double hardCap = tStart + totalDur + 3.5;

    auto cancelled = [cancel]() { return cancel && cancel->loadAcquire() != 0; };

    std::vector<std::thread> pool;
    pool.reserve(static_cast<size_t>(workers));
    for (int slot = 0; slot < workers; ++slot) {
        pool.emplace_back([&, slot]() {
            const UrlParts pu = parsed.at(slot % parsed.size());
            std::unique_ptr<HttpConn> conn;
            try {
                while (!stopEv.load() && monoNow() < deadline.load()) {
                    if (cancelled())
                        break;
                    try {
                        if (!conn || !conn->usable()) {
                            conn.reset();
                            conn = openHttpsMeasured(pu.host, pu.port, 7.5, &stopEv, cancel);
                        }
                        const QString reqPq = useRid ? withRid(pu.pathQuery) : pu.pathQuery;
                        const double tReq0 = monoNow();
                        QByteArray head = "POST " + reqPq.toUtf8() + " HTTP/1.1\r\n";
                        head += "Host: " + pu.netloc.toUtf8() + "\r\n";
                        head += "User-Agent: Mozilla/5.0\r\n";
                        head += "Origin: https://yandex.ru\r\n";
                        head += "Referer: https://yandex.ru/internet/\r\n";
                        head += "Content-Type: application/octet-stream\r\n";
                        head += "Content-Length: " + clenStr + "\r\n";
                        head += "Connection: keep-alive\r\n\r\n";
                        conn->writeRaw(head);

                        int sentThis = 0;
                        bool aborted = false;
                        while (sentThis < bodyLen) {
                            if (stopEv.load() || cancelled()) {
                                aborted = true;
                                break;
                            }
                            const int endIdx = std::min(bodyLen, sentThis + kUploadSlice);
                            const int step = endIdx - sentThis;
                            conn->writeRaw(QByteArray::fromRawData(uploadBuf.constData() + sentThis, step));
                            liveWireCounts[static_cast<size_t>(slot)].fetch_add(step);
                            sentThis = endIdx;
                        }
                        if (aborted)
                            break;

                        const auto meta = conn->readHead();
                        conn->drainBody();
                        const double tAck = monoNow();
                        if (meta.status != 200 && meta.status != 201 && meta.status != 204)
                            break;
                        {
                            std::lock_guard<std::mutex> lk(ackMutex);
                            ackedRecords.append(AckRecord{tReq0, tAck, bodyLen});
                        }
                    } catch (const AbortedError &) {
                        conn.reset();
                        break;
                    } catch (const std::exception &) {
                        conn.reset();
                        if (stopEv.load() || cancelled())
                            break;
                        sleepMs(40);
                    }
                }
            } catch (...) {
                conn.reset();
            }
        });
    }

    QList<QPair<double, qint64>> wireSnaps;
    bool hasFirstSend = false;
    double firstSendT = 0.0;
    double tWarmActual = tStart + warmupS;
    auto sumWire = [&]() {
        qint64 s = 0;
        for (auto &c : liveWireCounts)
            s += c.load();
        return s;
    };

    while (true) {
        if (cancelled()) {
            stopEv.store(true);
            break;
        }
        const double now = monoNow();
        const qint64 curWire = sumWire();
        wireSnaps.append(qMakePair(now, curWire));

        if (curWire > 0 && !hasFirstSend) {
            hasFirstSend = true;
            firstSendT = now;
            tWarmActual = firstSendT + warmupS;
            deadline.store(std::min(hardCap, firstSendT + totalDur));
        }

        const double sendElapsed = hasFirstSend ? (now - firstSendT) : 0.0;
        const bool inWarmup = !hasFirstSend || sendElapsed < warmupS;
        const double liveMbps = windowedMbps(wireSnaps, 1.5);
        const double frac = std::min(1.0, std::max(0.0, sendElapsed / std::max(0.5, totalDur)));
        if (onTick && curWire > 0)
            onTick(roundTo(liveMbps, 1), frac, inWarmup);

        if (now >= deadline.load() || now >= hardCap) {
            sleepMs(250);
            stopEv.store(true);
            break;
        }
        sleepMs(100);
    }
    stopEv.store(true);
    for (auto &th : pool) {
        if (th.joinable())
            th.join();
    }

    const double tFinal = monoNow();
    QList<AckRecord> recs;
    {
        std::lock_guard<std::mutex> lk(ackMutex);
        recs = ackedRecords;
    }
    if (recs.isEmpty())
        throw VpnBenchError(QStringLiteral("Не удалось получить подтверждение HTTP 200 при тесте Upload"));

    double steadyBytes = 0.0;
    double maxAckT = tWarmActual;
    for (const AckRecord &rec : recs) {
        const double dur = std::max(0.005, rec.t1 - rec.t0);
        const double ov = std::min(rec.t1, tFinal) - std::max(rec.t0, tWarmActual);
        if (ov > 0.0) {
            steadyBytes += rec.bytes * (ov / dur);
            if (rec.t1 > maxAckT)
                maxAckT = rec.t1;
        }
    }
    const double effDt = maxAckT - tWarmActual;
    if (steadyBytes > 0 && effDt >= 0.35)
        return roundTo((steadyBytes * 8.0) / (effDt * 1000000.0), 1);

    double totalAcked = 0.0;
    double tMin = std::numeric_limits<double>::infinity();
    double tMax = 0.0;
    for (const AckRecord &rec : recs) {
        totalAcked += rec.bytes;
        tMin = std::min(tMin, rec.t0);
        tMax = std::max(tMax, rec.t1);
    }
    return roundTo((totalAcked * 8.0) / (std::max(0.2, tMax - tMin) * 1000000.0), 1);
}

QList<Candidate> buildCandidatesForTarget(const Target &target, const QString &directMode)
{
    QList<Candidate> out;
    EndpointBundle clouvider;
    clouvider.latUrls = {QStringLiteral("https://fra.speedtest.clouvider.net/backend/empty.php"),
                         QStringLiteral("https://ams.speedtest.clouvider.net/backend/empty.php")};
    clouvider.dlUrls = {QStringLiteral("https://fra.speedtest.clouvider.net/backend/garbage.php?ckSize=50"),
                        QStringLiteral("https://ams.speedtest.clouvider.net/backend/garbage.php?ckSize=50")};
    clouvider.ulUrls = {QStringLiteral("https://fra.speedtest.clouvider.net/backend/empty.php"),
                        QStringLiteral("https://ams.speedtest.clouvider.net/backend/empty.php")};
    clouvider.note = QStringLiteral("Clouvider EU");

    if (target.isDirect) {
        if (directMode == QStringLiteral("yandex_ru")) {
            auto ya = fetchYandexProbes();
            if (ya.has_value())
                out.append(Candidate{*ya, true});
        }
        EndpointBundle selectel;
        selectel.latUrls = {QStringLiteral("https://speedtest.selectel.ru/10MB")};
        selectel.dlUrls = {QStringLiteral("https://speedtest.selectel.ru/100MB")};
        selectel.ulUrls = {QStringLiteral("https://fra.speedtest.clouvider.net/backend/empty.php")};
        selectel.extraLatHeaders << qMakePair(QStringLiteral("Range"), QStringLiteral("bytes=0-0"));
        selectel.note = QStringLiteral("Selectel РФ + Clouvider");
        out.append(Candidate{selectel, false});
        out.append(Candidate{clouvider, true});
        return out;
    }

    EndpointBundle cf;
    cf.latUrls = {QStringLiteral("https://speed.cloudflare.com/__down?bytes=0")};
    cf.dlUrls = {QStringLiteral("https://speed.cloudflare.com/__down?bytes=100000000")};
    cf.ulUrls = {QStringLiteral("https://speed.cloudflare.com/__up")};
    cf.note = QStringLiteral("Cloudflare Edge");
    out.append(Candidate{cf, false});
    out.append(Candidate{clouvider, true});
    return out;
}

using Timing = std::array<double, 4>;

Timing timingForMode(const QString &mode)
{
    if (mode == QStringLiteral("fast"))
        return Timing{1.6, 3.2, 1.4, 3.0};
    return Timing{1.8, 5.0, 1.6, 4.5};
}

using StageCb = std::function<void(const QString &, const QString &, double, double)>;

QJsonObject benchmarkActiveConnection(const Target &target, const QString &directMode,
                                      const Timing &timing, const QAtomicInt *cancel,
                                      const StageCb &onStage, double deadline)
{
    const double wDl = timing[0];
    const double mDl = timing[1];
    const double wUl = timing[2];
    const double mUl = timing[3];

    QJsonObject res = makeResult(target, QStringLiteral("running"));
    res[QStringLiteral("measured_at")] = resultTimestamp();
    auto cancelled = [cancel]() { return cancel && cancel->loadAcquire() != 0; };

    if (cancelled()) {
        res[QStringLiteral("status")] = QStringLiteral("skipped");
        return res;
    }
    if (!budgetLeft(deadline, 3.0)) {
        res[QStringLiteral("status")] = QStringLiteral("error");
        res[QStringLiteral("error")] = budgetError(deadline);
        return res;
    }

    if (onStage)
        onStage(QStringLiteral("prepare"),
                QStringLiteral("Проверка узла выхода и подбор ближайшего CDN…"), 0.0, 0.04);
    res[QStringLiteral("exit_loc")] = detectExitLocation(target.isDirect);
    const QList<Candidate> candidates = buildCandidatesForTarget(target, directMode);

    QString lastErr;
    int chosenIdx = -1;
    bool chosenRid = true;
    for (int ci = 0; ci < candidates.size(); ++ci) {
        if (cancelled()) {
            res[QStringLiteral("status")] = QStringLiteral("skipped");
            return res;
        }
        const Candidate &cand = candidates.at(ci);
        try {
            SampleCb scb;
            if (onStage) {
                scb = [onStage](int idx, int tot, double rtt) {
                    onStage(QStringLiteral("ping"),
                            QStringLiteral("Пинг %1/%2: %3 мс").arg(idx).arg(tot).arg(fmt1(rtt)),
                            rtt, 0.05 + 0.18 * (static_cast<double>(idx) / tot));
                };
            }
            LatencyResult lr = measureLatencyUrls(cand.bundle.latUrls, cand.bundle.extraLatHeaders,
                                                  10, cancel, scb, deadline);
            res[QStringLiteral("ping_ms")] = lr.pingMs;
            res[QStringLiteral("jitter_ms")] = lr.jitterMs;
            res[QStringLiteral("loss_pct")] = lr.lossPct;
            res[QStringLiteral("ttfb_ms")] = lr.ttfbMs;
            res[QStringLiteral("backend_note")] = cand.bundle.note;
            if (target.isDirect && lr.host.contains(QStringLiteral("yandex.net")))
                res[QStringLiteral("exit_loc")] = parseYandexLocHint(lr.host);
            chosenIdx = ci;
            chosenRid = cand.useRid;
            break;
        } catch (const std::exception &e) {
            lastErr = QString::fromUtf8(e.what());
        }
    }
    if (chosenIdx < 0) {
        res[QStringLiteral("status")] = QStringLiteral("error");
        res[QStringLiteral("error")] = lastErr.isEmpty() ? QStringLiteral("Ошибка измерения пинга") : lastErr;
        return res;
    }
    if (cancelled()) {
        res[QStringLiteral("status")] = QStringLiteral("skipped");
        return res;
    }

    QList<int> dlOrder;
    dlOrder.append(chosenIdx);
    for (int i = 0; i < candidates.size(); ++i) {
        if (i != chosenIdx)
            dlOrder.append(i);
    }

    if (!budgetLeft(deadline, wDl + mDl + 2.0)) {
        res[QStringLiteral("status")] = QStringLiteral("error");
        res[QStringLiteral("error")] = budgetError(deadline);
        return res;
    }
    bool dlOk = false;
    for (int ci : dlOrder) {
        if (cancelled()) {
            res[QStringLiteral("status")] = QStringLiteral("skipped");
            return res;
        }
        const Candidate &cand = candidates.at(ci);
        try {
            const bool useRid = (ci == chosenIdx) ? chosenRid : cand.useRid;
            TickCb tcb;
            if (onStage) {
                tcb = [onStage](double mbps, double frac, bool warm) {
                    onStage(QStringLiteral("download"),
                            QStringLiteral("Скачивание (%1 ×12): %2 Мбит/с")
                                .arg(warm ? QStringLiteral("прогрев") : QStringLiteral("замер"), fmt1(mbps)),
                            mbps, 0.23 + 0.42 * frac);
                };
            }
            const double dl = measureDownloadMbps(cand.bundle.dlUrls, 12, wDl, mDl, useRid,
                                                  cancel, tcb);
            res[QStringLiteral("download_mbps")] = dl;
            dlOk = true;
            break;
        } catch (const std::exception &e) {
            lastErr = QString::fromUtf8(e.what());
        }
    }
    if (!dlOk) {
        res[QStringLiteral("status")] = QStringLiteral("error");
        res[QStringLiteral("error")] = lastErr.isEmpty() ? QStringLiteral("Ошибка измерения Download") : lastErr;
        return res;
    }
    if (cancelled()) {
        res[QStringLiteral("status")] = QStringLiteral("skipped");
        return res;
    }

    if (!budgetLeft(deadline, wUl + mUl + 2.0)) {
        res[QStringLiteral("status")] = QStringLiteral("error");
        res[QStringLiteral("error")] = budgetError(deadline);
        return res;
    }
    bool ulOk = false;
    for (int ci : dlOrder) {
        if (cancelled()) {
            res[QStringLiteral("status")] = QStringLiteral("skipped");
            return res;
        }
        const Candidate &cand = candidates.at(ci);
        try {
            const bool useRid = (ci == chosenIdx) ? chosenRid : cand.useRid;
            TickCb tcb;
            if (onStage) {
                tcb = [onStage](double mbps, double frac, bool warm) {
                    onStage(QStringLiteral("upload"),
                            QStringLiteral("Отдача (%1 ×10): %2 Мбит/с")
                                .arg(warm ? QStringLiteral("прогрев") : QStringLiteral("замер"), fmt1(mbps)),
                            mbps, 0.65 + 0.35 * frac);
                };
            }
            const double ul = measureUploadMbps(cand.bundle.ulUrls, 10, wUl, mUl, useRid,
                                                cancel, tcb);
            res[QStringLiteral("upload_mbps")] = ul;
            ulOk = true;
            break;
        } catch (const std::exception &e) {
            lastErr = QString::fromUtf8(e.what());
        }
    }
    if (!ulOk) {
        res[QStringLiteral("status")] = QStringLiteral("error");
        res[QStringLiteral("error")] = lastErr.isEmpty() ? QStringLiteral("Ошибка измерения Upload") : lastErr;
        return res;
    }

    res[QStringLiteral("status")] = QStringLiteral("ok");
    return res;
}

// ---- Navigation -------------------------------------------------------------

QStringList listLiveVpnIfaces()
{
    const ProcResult r = runProcess({QStringLiteral("ip"), QStringLiteral("-o"),
                                     QStringLiteral("link"), QStringLiteral("show")},
                                    3000);
    if (!r.finished)
        return {};
    const QString text = QString::fromUtf8(r.out);
    QStringList found;
    QRegularExpression re(QStringLiteral(":\\s+(caelestia-[a-z0-9_-]+):"));
    auto it = re.globalMatch(text);
    while (it.hasNext()) {
        const auto m = it.next();
        const QString ifc = m.captured(1);
        if (!found.contains(ifc))
            found.append(ifc);
    }
    return found;
}

QString detectUplink()
{
    const ProcResult r = runProcess({QStringLiteral("ip"), QStringLiteral("-4"), QStringLiteral("route"),
                                     QStringLiteral("show"), QStringLiteral("default")},
                                    3000);
    if (!r.finished)
        return QString::fromLatin1(kDefaultUplink);
    const QRegularExpression ws(QStringLiteral("\\s+"));
    for (const QString &line : QString::fromUtf8(r.out).split('\n')) {
        const QStringList parts = line.split(ws, Qt::SkipEmptyParts);
        const int devIdx = parts.indexOf(QStringLiteral("dev"));
        if (devIdx >= 0 && devIdx + 1 < parts.size()) {
            const QString dev = parts.at(devIdx + 1);
            if (!dev.startsWith(QStringLiteral("caelestia-")))
                return dev;
        }
    }
    return QString::fromLatin1(kDefaultUplink);
}

Snapshot captureSnapshotImpl()
{
    const QStringList live = listLiveVpnIfaces();
    Snapshot snap;
    snap.activeIface = live.isEmpty() ? QString() : live.first();
    snap.activeMode = QStringLiteral("off");

    if (!snap.activeIface.isEmpty()) {
        snap.activeMode = QStringLiteral("selective");
        try {
            const ProcResult r = runProcess({QStringLiteral("ip"), QStringLiteral("-4"),
                                             QStringLiteral("route"), QStringLiteral("show"),
                                             QStringLiteral("default")},
                                            3000);
            if (r.finished) {
                const QRegularExpression ws(QStringLiteral("\\s+"));
                for (const QString &ln : QString::fromUtf8(r.out).split('\n')) {
                    const QStringList toks = ln.split(ws, Qt::SkipEmptyParts);
                    const int devIdx = toks.indexOf(QStringLiteral("dev"));
                    if (devIdx >= 0 && devIdx + 1 < toks.size()
                        && toks.at(devIdx + 1) == snap.activeIface) {
                        snap.activeMode = QStringLiteral("full");
                        break;
                    }
                }
            }
        } catch (...) {
        }
    }

    snap.shellEnabled = false;
    snap.shellSelected = QStringLiteral("caelestia-se-selective");
    const QString sp = shellJsonPathImpl();
    if (QFileInfo(sp).isFile()) {
        try {
            QFile f(sp);
            if (f.open(QIODevice::ReadOnly)) {
                const QJsonDocument doc = QJsonDocument::fromJson(f.readAll());
                if (doc.isObject()) {
                    const QJsonObject d = doc.object();
                    const QJsonObject vcfg = d.value(QStringLiteral("utilities")).toObject()
                                                 .value(QStringLiteral("vpn")).toObject();
                    snap.shellEnabled = pyTruthy(vcfg.value(QStringLiteral("enabled")));
                    if (vcfg.contains(QStringLiteral("selectedProvider")))
                        snap.shellSelected = pyStr(vcfg.value(QStringLiteral("selectedProvider")));
                }
            }
        } catch (...) {
        }
    }
    snap.uplinkIface = detectUplink();
    return snap;
}

void syncShellJsonSelection(const std::optional<QString> &iface, const QString &mode = QStringLiteral("selective"))
{
    const QString sp = shellJsonPathImpl();
    if (!QFileInfo(sp).isFile())
        return;
    QFile f(sp);
    if (!f.open(QIODevice::ReadOnly))
        throw VpnBenchError(QStringLiteral("Не удалось прочитать shell.json"));
    const QByteArray raw = f.readAll();
    f.close();
    QJsonParseError pe{};
    const QJsonDocument doc = QJsonDocument::fromJson(raw, &pe);
    if (pe.error != QJsonParseError::NoError || !doc.isObject())
        throw VpnBenchError(QStringLiteral("Некорректный JSON в shell.json"));
    QJsonObject data = doc.object();

    QJsonValue utilVal = data.value(QStringLiteral("utilities"));
    QJsonObject utilities;
    if (utilVal.isUndefined()) {
        utilities = QJsonObject();
    } else if (utilVal.isObject()) {
        utilities = utilVal.toObject();
    } else {
        throw VpnBenchError(QStringLiteral("Некорректная структура shell.json"));
    }
    QJsonValue vpnVal = utilities.value(QStringLiteral("vpn"));
    QJsonObject vpn;
    if (vpnVal.isUndefined()) {
        vpn = QJsonObject();
    } else if (vpnVal.isObject()) {
        vpn = vpnVal.toObject();
    } else {
        throw VpnBenchError(QStringLiteral("Некорректная структура shell.json"));
    }

    bool changed = false;
    if (!iface.has_value()) {
        const QJsonValue cur = vpn.value(QStringLiteral("enabled"));
        const bool isStrictFalse = cur.isBool() && !cur.toBool();
        if (!isStrictFalse) {
            vpn[QStringLiteral("enabled")] = false;
            changed = true;
        }
    } else {
        const QString desiredId = *iface + QStringLiteral("-") + mode;
        const QJsonValue providersVal = vpn.value(QStringLiteral("provider"));
        bool known = false;
        if (providersVal.isArray()) {
            for (const auto &pv : providersVal.toArray()) {
                if (!pv.isObject())
                    continue;
                const QJsonValue idVal = pv.toObject().value(QStringLiteral("id"));
                if (idVal.isString() && idVal.toString() == desiredId) {
                    known = true;
                    break;
                }
            }
        }
        if (known && vpn.value(QStringLiteral("selectedProvider")) != QJsonValue(desiredId)) {
            vpn[QStringLiteral("selectedProvider")] = desiredId;
            changed = true;
        }
        const QJsonValue enabled = vpn.value(QStringLiteral("enabled"));
        const bool isStrictTrue = enabled.isBool() && enabled.toBool();
        if (!isStrictTrue) {
            vpn[QStringLiteral("enabled")] = true;
            changed = true;
        }
    }

    if (changed) {
        utilities[QStringLiteral("vpn")] = vpn;
        data[QStringLiteral("utilities")] = utilities;
        struct stat st;
        mode_t modeBits = 0644;
        if (::stat(QFile::encodeName(sp).constData(), &st) == 0 && (st.st_mode & 0777) != 0)
            modeBits = st.st_mode & 0777;
        atomicWriteText(sp, prettyJson(data), modeBits);
    }
}

bool ispDnsReady(const QString &uplink)
{
    try {
        const ProcResult r = runProcess({QStringLiteral("resolvectl"), QStringLiteral("dns"), uplink},
                                        3000);
        if (!r.started && !r.finished)
            return true;
        if (r.timeout)
            return true;
        const QString out = QString::fromUtf8(r.out);
        const int colon = out.indexOf(':');
        const QString rhs = colon >= 0 ? out.mid(colon + 1).trimmed() : QString();
        return !rhs.isEmpty();
    } catch (...) {
        return true;
    }
}

class TunnelController {
public:
    TunnelController(const QList<Target> &targets, const Snapshot &initial)
        : m_targets(targets)
        , m_initial(initial)
        , m_stateOwner(initial.activeIface)
    {
        for (const Target &t : targets)
            m_byId.insert(t.id, t);
    }

    void switchToDirect()
    {
        QStringList toDown;
        for (const QString &ifc : listLiveVpnIfaces()) {
            if (!toDown.contains(ifc))
                toDown.append(ifc);
        }
        if (!m_stateOwner.isEmpty() && !toDown.contains(m_stateOwner))
            toDown.append(m_stateOwner);

        for (const QString &ifc : toDown)
            runDown(ifc);

        if (!ispDnsReady(m_initial.uplinkIface)) {
            for (const Target &t : m_targets) {
                if (!t.isDirect && !toDown.contains(t.id)) {
                    runDown(t.id);
                    if (ispDnsReady(m_initial.uplinkIface))
                        break;
                }
            }
        }
        m_stateOwner.clear();
    }

    void switchToVpn(const QString &iface, const QString &mode = QStringLiteral("full"),
                     int timeoutS = 60)
    {
        dnsCacheClear();
        const auto it = m_byId.constFind(iface);
        QStringList cmd;
        if (mode == QStringLiteral("full")) {
            cmd = (it != m_byId.constEnd() && !it->upFull.isEmpty())
                      ? it->upFull
                      : QStringList{QStringLiteral("pkexec"),
                                    QStringLiteral("/usr/local/bin/%1-up-full").arg(iface)};
        } else {
            cmd = (it != m_byId.constEnd() && !it->upSelective.isEmpty())
                      ? it->upSelective
                      : QStringList{QStringLiteral("pkexec"),
                                    QStringLiteral("/usr/local/bin/%1-up-selective").arg(iface)};
        }
        m_stateOwner = iface;
        const ProcResult r = runProcess(cmd, timeoutS * 1000);
        if (!r.finished || r.exitCode != 0) {
            const int code = r.timeout ? -1 : r.exitCode;
            if (!r.started) {
                throw VpnBenchError(QStringLiteral("Не удалось поднять туннель %1 (%2, код %3)")
                                        .arg(iface, mode, QString::number(code)));
            }
            throw VpnBenchError(QStringLiteral("Не удалось поднять туннель %1 (%2, код %3)")
                                    .arg(iface, mode, QString::number(code)));
        }
    }

    void restoreInitial()
    {
        if (m_initial.activeIface.isEmpty()) {
            switchToDirect();
            if (!m_initial.shellEnabled)
                syncShellJsonSelection(std::nullopt);
            return;
        }
        const QString targetMode = m_initial.activeMode == QStringLiteral("full")
                                       ? QStringLiteral("full")
                                       : QStringLiteral("selective");
        const QStringList live = listLiveVpnIfaces();
        const Snapshot cur = captureSnapshotImpl();
        if (live == QStringList{m_initial.activeIface} && cur.activeMode == targetMode)
            return;
        switchToVpn(m_initial.activeIface, targetMode, 75);
    }

private:
    void runDown(const QString &iface)
    {
        const auto it = m_byId.constFind(iface);
        QStringList cmd;
        if (it != m_byId.constEnd() && !it->down.isEmpty())
            cmd = it->down;
        else
            cmd = QStringList{QStringLiteral("pkexec"), QStringLiteral("/usr/local/bin/%1-down").arg(iface)};
        if (cmd.isEmpty() || !pathIsFile(cmd.last()))
            return;
        runProcess(cmd, 45000);
    }

    QList<Target> m_targets;
    QHash<QString, Target> m_byId;
    Snapshot m_initial;
    QString m_stateOwner;
};

} // namespace

// ---- Public API -------------------------------------------------------------

QString configDir() { return configDirImpl(); }
QString stateDir() { return stateDirImpl(); }
QString runtimeDir() { return runtimeDirImpl(); }
QString shellJsonPath() { return shellJsonPathImpl(); }

QJsonObject Target::toJson() const
{
    QJsonObject o;
    o[QStringLiteral("target_id")] = id;
    o[QStringLiteral("display_name")] = displayName;
    o[QStringLiteral("protocol")] = protocol;
    o[QStringLiteral("is_direct")] = isDirect;
    o[QStringLiteral("is_p2p")] = isP2p;
    o[QStringLiteral("has_selective")] = hasSelective;
    o[QStringLiteral("has_full")] = hasFull;
    o[QStringLiteral("up_full_cmd")] = stringsToJson(upFull);
    o[QStringLiteral("up_selective_cmd")] = stringsToJson(upSelective);
    o[QStringLiteral("down_cmd")] = stringsToJson(down);
    return o;
}

QJsonObject Snapshot::toJson() const
{
    QJsonObject o;
    o[QStringLiteral("active_iface")] = activeIface.isEmpty() ? QJsonValue(QJsonValue::Null)
                                                              : QJsonValue(activeIface);
    o[QStringLiteral("active_mode")] = activeMode;
    o[QStringLiteral("shell_enabled")] = shellEnabled;
    o[QStringLiteral("shell_selected")] = shellSelected;
    o[QStringLiteral("uplink_iface")] = uplinkIface;
    return o;
}

QString Snapshot::humanSummary(const QList<Target> &targets) const
{
    if (activeIface.isEmpty())
        return QStringLiteral("Без VPN (Прямое · %1)").arg(uplinkIface);
    QString base = activeIface;
    for (const Target &t : targets) {
        if (t.id == activeIface) {
            base = t.displayName;
            break;
        }
    }
    const QString modeLbl = activeMode == QStringLiteral("full") ? QStringLiteral("Full")
                                                                 : QStringLiteral("Selective");
    return QStringLiteral("%1 (%2)").arg(base, modeLbl);
}

QJsonObject Settings::toJson() const
{
    QJsonObject o;
    o[QStringLiteral("score_preset")] = scorePreset;
    o[QStringLiteral("target_mode")] = targetMode;
    o[QStringLiteral("auto_apply_best")] = autoApplyBest;
    o[QStringLiteral("gauge_expanded")] = gaugeExpanded;
    o[QStringLiteral("direct_mode")] = directMode;
    o[QStringLiteral("duration_mode")] = durationMode;
    o[QStringLiteral("lang")] = lang;
    o[QStringLiteral("disabled_targets")] = stringsToJson(disabledTargets);
    return o;
}

Settings Settings::fromJson(const QJsonObject &obj)
{
    Settings s;
    const QJsonValue sp = obj.value(QStringLiteral("score_preset"));
    if (sp.isString()) {
        const QString v = sp.toString();
        if (v == QStringLiteral("balanced") || v == QStringLiteral("latency")
            || v == QStringLiteral("throughput"))
            s.scorePreset = v;
    }
    const QJsonValue tm = obj.value(QStringLiteral("target_mode"));
    if (tm.isString()) {
        const QString v = tm.toString();
        if (v == QStringLiteral("selective") || v == QStringLiteral("full"))
            s.targetMode = v;
    }
    if (obj.contains(QStringLiteral("auto_apply_best")))
        s.autoApplyBest = pyTruthy(obj.value(QStringLiteral("auto_apply_best")));
    else
        s.autoApplyBest = false;
    if (obj.contains(QStringLiteral("gauge_expanded")))
        s.gaugeExpanded = pyTruthy(obj.value(QStringLiteral("gauge_expanded")));

    QString dm;
    if (obj.contains(QStringLiteral("direct_mode")))
        dm = pyStr(obj.value(QStringLiteral("direct_mode")));
    else
        dm = QStringLiteral("yandex_ru");
    if (dm == QStringLiteral("ru_hybrid"))
        dm = QStringLiteral("yandex_ru");
    if (dm == QStringLiteral("yandex_ru") || dm == QStringLiteral("eu_unified"))
        s.directMode = dm;

    const QJsonValue dur = obj.value(QStringLiteral("duration_mode"));
    if (dur.isString()) {
        const QString v = dur.toString();
        if (v == QStringLiteral("standard") || v == QStringLiteral("fast"))
            s.durationMode = v;
    }
    QString langRaw;
    if (obj.contains(QStringLiteral("lang")))
        langRaw = pyStr(obj.value(QStringLiteral("lang"))).toLower();
    else
        langRaw = QStringLiteral("ru");
    if (langRaw == QStringLiteral("ru") || langRaw == QStringLiteral("en"))
        s.lang = langRaw;

    const QJsonValue dis = obj.value(QStringLiteral("disabled_targets"));
    if (dis.isArray())
        s.disabledTargets = jsonArrayToStrings(dis.toArray());
    return s;
}

Settings Settings::load()
{
    const QString p = configDirImpl() + QStringLiteral("/settings.json");
    if (!QFileInfo(p).isFile())
        return Settings();
    try {
        QFile f(p);
        if (!f.open(QIODevice::ReadOnly))
            return Settings();
        const QByteArray raw = f.readAll();
        QJsonParseError pe{};
        const QJsonDocument doc = QJsonDocument::fromJson(raw, &pe);
        if (pe.error != QJsonParseError::NoError || !doc.isObject())
            return Settings();
        return Settings::fromJson(doc.object());
    } catch (...) {
        return Settings();
    }
}

void Settings::save() const
{
    atomicWriteText(configDirImpl() + QStringLiteral("/settings.json"),
                    prettyJson(toJson()), 0600);
}

QList<Target> discoverTargets()
{
    const QString uplink = detectUplink();
    QList<Target> targets;

    Target direct;
    direct.id = QString::fromLatin1(kDirectId);
    direct.displayName = QStringLiteral("Без VPN (Прямое · %1)").arg(uplink);
    direct.protocol = QStringLiteral("ISP Direct");
    direct.isDirect = true;
    direct.isP2p = false;
    direct.hasSelective = true;
    direct.hasFull = true;
    targets.append(direct);

    const QString sPath = shellJsonPathImpl();
    if (!QFileInfo(sPath).isFile())
        return targets;

    QJsonArray providers;
    try {
        QFile f(sPath);
        if (f.open(QIODevice::ReadOnly)) {
            const QJsonDocument doc = QJsonDocument::fromJson(f.readAll());
            if (doc.isObject()) {
                const QJsonValue pv = doc.object().value(QStringLiteral("utilities")).toObject()
                                          .value(QStringLiteral("vpn")).toObject()
                                          .value(QStringLiteral("provider"));
                if (pv.isArray())
                    providers = pv.toArray();
            }
        }
    } catch (...) {
        providers = QJsonArray();
    }

    QHash<QString, Target> byIface;
    QStringList order;
    const QRegularExpression suffixRe(QStringLiteral("\\s+(Selective|Full)$"),
                                      QRegularExpression::CaseInsensitiveOption);

    for (const auto &ev : providers) {
        if (!ev.isObject())
            continue;
        const QJsonObject entry = ev.toObject();
        const QString iface = (entry.contains(QStringLiteral("interface"))
                                   ? pyStr(entry.value(QStringLiteral("interface")))
                                   : QString())
                                  .trimmed();
        if (iface.isEmpty())
            continue;
        const QJsonValue dnVal = entry.contains(QStringLiteral("displayName"))
                                     ? entry.value(QStringLiteral("displayName"))
                                     : QJsonValue(iface);
        const QString rawDn = pyStr(dnVal).trimmed();
        QString cleanDn = rawDn;
        cleanDn.remove(suffixRe);
        const QString pid = (entry.contains(QStringLiteral("id"))
                                 ? pyStr(entry.value(QStringLiteral("id")))
                                 : QString())
                                .trimmed()
                                .toLower();
        const bool isFullEntry = pid.endsWith(QStringLiteral("-full"))
                                 || rawDn.toLower().endsWith(QStringLiteral(" full"));

        if (!byIface.contains(iface)) {
            Target t;
            t.id = iface;
            t.displayName = cleanDn;
            t.protocol = (cleanDn.toLower().contains(QStringLiteral("vless"))
                          || iface.endsWith(QStringLiteral("v")))
                             ? QStringLiteral("VLESS Xray")
                             : QStringLiteral("AmneziaWG");
            t.isDirect = false;
            t.isP2p = cleanDn.toLower().contains(QStringLiteral("[p2p]"));
            t.hasSelective = false;
            t.hasFull = false;
            t.upFull = {QStringLiteral("pkexec"),
                        QStringLiteral("/usr/local/bin/%1-up-full").arg(iface)};
            t.upSelective = {QStringLiteral("pkexec"),
                             QStringLiteral("/usr/local/bin/%1-up-selective").arg(iface)};
            t.down = {QStringLiteral("pkexec"), QStringLiteral("/usr/local/bin/%1-down").arg(iface)};
            byIface.insert(iface, t);
            order.append(iface);
        }

        Target &t = byIface[iface];
        const QJsonValue conVal = entry.value(QStringLiteral("connectCmd"));
        const QJsonValue discVal = entry.value(QStringLiteral("disconnectCmd"));
        if (discVal.isArray()) {
            const QStringList c = jsonArrayToStrings(discVal.toArray());
            if (!c.isEmpty())
                t.down = c;
        }
        if (isFullEntry) {
            t.hasFull = true;
            if (conVal.isArray()) {
                const QStringList c = jsonArrayToStrings(conVal.toArray());
                if (!c.isEmpty())
                    t.upFull = c;
            }
        } else {
            t.hasSelective = true;
            if (conVal.isArray()) {
                const QStringList c = jsonArrayToStrings(conVal.toArray());
                if (!c.isEmpty())
                    t.upSelective = c;
            }
        }
    }

    for (const QString &iface : order) {
        const Target &t = byIface.value(iface);
        const QString upBin = !t.upFull.isEmpty()
                                  ? t.upFull.last()
                                  : QStringLiteral("/usr/local/bin/%1-up-full").arg(iface);
        if (pathIsExecutableFile(upBin))
            targets.append(t);
    }
    return targets;
}

Snapshot captureSnapshot() { return captureSnapshotImpl(); }

void clearLastReport()
{
    const QString p = stateDirImpl() + QStringLiteral("/last-results.json");
    QFile::remove(p);
}

QJsonArray loadLastReport(QString *preset)
{
    const QString p = stateDirImpl() + QStringLiteral("/last-results.json");
    if (!QFileInfo(p).isFile())
        return {};
    try {
        QFile f(p);
        if (!f.open(QIODevice::ReadOnly))
            return {};
        const QJsonDocument doc = QJsonDocument::fromJson(f.readAll());
        if (!doc.isObject())
            return {};
        const QJsonObject d = doc.object();
        const QJsonValue rv = d.value(QStringLiteral("results"));
        if (!rv.isArray())
            return {};
        QJsonArray out;
        for (const auto &itemVal : rv.toArray()) {
            if (!itemVal.isObject())
                continue;
            const QJsonObject item = itemVal.toObject();
            if (!item.contains(QStringLiteral("target_id")))
                continue;
            if (!item.contains(QStringLiteral("display_name"))
                || !item.contains(QStringLiteral("protocol"))
                || !item.contains(QStringLiteral("is_direct")))
                return {};
            out.append(canonicalizeResult(item));
        }
        if (preset && d.value(QStringLiteral("score_preset")).isString())
            *preset = d.value(QStringLiteral("score_preset")).toString();
        return out;
    } catch (...) {
        return {};
    }
}

void saveLastReport(const QJsonArray &results, const QString &preset)
{
    QJsonObject payload;
    payload[QStringLiteral("schema")] = QStringLiteral("caelestia-vpn-bench-v1");
    payload[QStringLiteral("saved_at")] = isoLocalTimestamp();
    payload[QStringLiteral("score_preset")] = preset;
    payload[QStringLiteral("results")] = results;
    atomicWriteText(stateDirImpl() + QStringLiteral("/last-results.json"),
                    prettyJson(payload), 0600);
}

QJsonObject scoreResults(const QJsonArray &results, const QString &preset)
{
    QJsonArray out;
    QList<int> vpnPositions;
    for (const auto &v : results) {
        if (!v.isObject()) {
            out.append(v);
            continue;
        }
        QJsonObject o = canonicalizeResult(v.toObject());
        o[QStringLiteral("score")] = 0.0;
        o[QStringLiteral("is_best")] = false;
        const bool eligible = !o.value(QStringLiteral("is_direct")).toBool(false)
                              && o.value(QStringLiteral("status")).toString() == QStringLiteral("ok")
                              && o.value(QStringLiteral("ping_ms")).toDouble(0.0) > 0.0
                              && o.value(QStringLiteral("download_mbps")).toDouble(0.0) > 0.0;
        if (eligible)
            vpnPositions.append(out.size());
        out.append(o);
    }
    if (vpnPositions.isEmpty()) {
        QJsonObject res;
        res[QStringLiteral("results")] = out;
        res[QStringLiteral("best")] = QJsonValue(QJsonValue::Null);
        return res;
    }

    double maxDl = 0.0;
    double maxUl = 1.0;
    double minPing = std::numeric_limits<double>::infinity();
    double minTtfb = std::numeric_limits<double>::infinity();
    for (int pos : vpnPositions) {
        const QJsonObject o = out.at(pos).toObject();
        const double dl = o.value(QStringLiteral("download_mbps")).toDouble();
        const double ul = o.value(QStringLiteral("upload_mbps")).toDouble();
        const double ping = o.value(QStringLiteral("ping_ms")).toDouble();
        const double ttfb = std::max(o.value(QStringLiteral("ttfb_ms")).toDouble(), 1.0);
        maxDl = std::max(maxDl, dl);
        maxUl = std::max(maxUl, ul);
        minPing = std::min(minPing, ping);
        minTtfb = std::min(minTtfb, ttfb);
    }

    double wDl, wPing, wTtfb, wUl, wStab;
    if (preset == QStringLiteral("latency")) {
        wDl = 0.15; wPing = 0.50; wTtfb = 0.15; wUl = 0.00; wStab = 0.20;
    } else if (preset == QStringLiteral("throughput")) {
        wDl = 0.70; wPing = 0.15; wTtfb = 0.00; wUl = 0.15; wStab = 0.00;
    } else {
        wDl = 0.45; wPing = 0.25; wTtfb = 0.10; wUl = 0.10; wStab = 0.10;
    }

    double bestScore = -1.0;
    double bestDl = -1.0;
    double bestPing = std::numeric_limits<double>::infinity();
    int bestPos = -1;

    for (int pos : vpnPositions) {
        QJsonObject o = out.at(pos).toObject();
        const double dl = o.value(QStringLiteral("download_mbps")).toDouble();
        const double ul = o.value(QStringLiteral("upload_mbps")).toDouble();
        const double ping = o.value(QStringLiteral("ping_ms")).toDouble();
        const double ttfb = o.value(QStringLiteral("ttfb_ms")).toDouble();
        const double jitter = o.value(QStringLiteral("jitter_ms")).toDouble();
        const double loss = o.value(QStringLiteral("loss_pct")).toDouble();

        const double dlNorm = maxDl > 0.0 ? std::pow(dl / maxDl, 0.75) : 0.0;
        const double ulNorm = maxUl > 0.0 ? std::pow(ul / maxUl, 0.75) : 0.0;
        const double pingNorm = std::min(1.0, minPing / std::max(ping, 1.0));
        const double ttfbNorm = std::min(1.0, minTtfb / std::max(ttfb, 1.0));
        const double jitScore = std::max(0.0, 1.0 - jitter / 30.0);
        const double lossScore = std::max(0.0, 1.0 - loss / 20.0);
        const double stabNorm = 0.65 * jitScore + 0.35 * lossScore;

        const double raw = 100.0 * (wDl * dlNorm + wPing * pingNorm + wTtfb * ttfbNorm
                                    + wUl * ulNorm + wStab * stabNorm);
        const double score = roundTo(std::min(100.0, std::max(0.0, raw)), 1);
        o[QStringLiteral("score")] = score;
        out[pos] = o;

        bool better = false;
        if (score != bestScore)
            better = score > bestScore;
        else if (dl != bestDl)
            better = dl > bestDl;
        else
            better = ping < bestPing;
        if (bestPos < 0 || better) {
            bestPos = pos;
            bestScore = score;
            bestDl = dl;
            bestPing = ping;
        }
    }

    QJsonObject bestObj = out.at(bestPos).toObject();
    bestObj[QStringLiteral("is_best")] = true;
    out[bestPos] = bestObj;

    QJsonObject res;
    res[QStringLiteral("results")] = out;
    res[QStringLiteral("best")] = bestObj;
    return res;
}

void applyTarget(const QString &targetId, const QList<Target> &targets, const QString &mode)
{
    const Target *tgt = nullptr;
    for (const auto &t : targets) {
        if (t.id == targetId) {
            tgt = &t;
            break;
        }
    }
    if (!tgt)
        throw VpnBenchError(QStringLiteral("Канал не найден: %1").arg(targetId));
    const Snapshot snap = captureSnapshotImpl();
    TunnelController ctrl(targets, snap);
    if (tgt->isDirect) {
        ctrl.switchToDirect();
        syncShellJsonSelection(std::nullopt);
        return;
    }
    const QString targetMode = mode == QStringLiteral("full") ? QStringLiteral("full")
                                                              : QStringLiteral("selective");
    ctrl.switchToVpn(targetId, targetMode, 75);
    syncShellJsonSelection(targetId, targetMode);
}

void applyBest(const QJsonObject &best, const QList<Target> &targets, const QString &mode)
{
    if (best.value(QStringLiteral("is_direct")).toBool(false))
        throw VpnBenchError(QStringLiteral("Прямое подключение не является VPN-туннелем."));
    const Snapshot snap = captureSnapshotImpl();
    TunnelController ctrl(targets, snap);
    const QString targetMode = mode == QStringLiteral("full") ? QStringLiteral("full")
                                                              : QStringLiteral("selective");
    const QString id = best.value(QStringLiteral("target_id")).toString();
    ctrl.switchToVpn(id, targetMode, 75);
    syncShellJsonSelection(id, targetMode);
}

// ---- Asynchronous engine ----------------------------------------------------

struct Engine::Worker {
    Engine *engine = nullptr;
    QList<Target> allTargets;
    QStringList selectedIds;
    Settings settings;
    QJsonArray existingResults;
    QString trigger;
    std::thread thread;

    void emitProgress(int index, int total, const QString &targetId, const QString &phase,
                      const QString &text, double value, double fraction)
    {
        QMetaObject::invokeMethod(
            engine,
            [e = engine, index, total, targetId, phase, text, value, fraction]() {
                emit e->progress(index, total, targetId, phase, text, value, fraction);
            },
            Qt::QueuedConnection);
    }

    void emitTargetDone(const QJsonObject &result)
    {
        QMetaObject::invokeMethod(
            engine,
            [e = engine, result]() { emit e->targetDone(result); },
            Qt::QueuedConnection);
    }

    void emitFinished(const QJsonObject &outcome)
    {
        QMetaObject::invokeMethod(
            engine,
            [e = engine, outcome]() {
                e->m_busy.storeRelease(0);
                emit e->finished(outcome);
            },
            Qt::QueuedConnection);
    }

    void emitFailed(const QString &error)
    {
        QMetaObject::invokeMethod(
            engine,
            [e = engine, error]() {
                e->m_busy.storeRelease(0);
                emit e->failed(error);
            },
            Qt::QueuedConnection);
    }

    static QJsonArray buildOrdered(const QList<Target> &all,
                                   const QHash<QString, QJsonObject> &map)
    {
        QJsonArray arr;
        for (const Target &t : all) {
            const auto it = map.constFind(t.id);
            if (it != map.constEnd())
                arr.append(*it);
        }
        return arr;
    }

    void run()
    {
        try {
            QStringList chosenIds;
            const QSet<QString> sel(selectedIds.begin(), selectedIds.end());
            QList<Target> chosen;
            for (const Target &t : allTargets) {
                if (sel.contains(t.id)) {
                    chosen.append(t);
                    chosenIds.append(t.id);
                }
            }
            if (chosen.isEmpty())
                throw VpnBenchError(QStringLiteral("Не выбрано ни одного подключения для проверки."));

            const QAtomicInt *cancel = &engine->m_cancel;
            auto cancelled = [cancel]() { return cancel->loadAcquire() != 0; };

            const QString startedAt = historyTimestamp();
            QHash<QString, QJsonObject> resultsMap;
            for (const auto &v : existingResults) {
                if (!v.isObject())
                    continue;
                const QJsonObject o = canonicalizeResult(v.toObject());
                const QString id = o.value(QStringLiteral("target_id")).toString();
                if (!id.isEmpty())
                    resultsMap.insert(id, o);
            }

            const Snapshot initial = captureSnapshotImpl();
            TunnelController ctrl(allTargets, initial);
            QJsonObject bestObj;
            bool appliedBest = false;
            QString finalSummary = initial.humanSummary(allTargets);

            std::exception_ptr bodyEx;
            try {
                const int total = chosen.size();
                for (int idx = 0; idx < total; ++idx) {
                    if (cancelled())
                        break;
                    const Target tgt = chosen.at(idx);
                    const double tgtDeadline = monoNow() + kTargetBudgetS;

                    const QString act = tgt.isDirect
                                            ? QStringLiteral("Отключение VPN для замера прямого канала…")
                                            : QStringLiteral("Подъём туннеля %1…").arg(tgt.displayName);
                    emitProgress(idx + 1, total, tgt.id, QStringLiteral("prepare"), act, 0.0,
                                 static_cast<double>(idx) / total);

                    try {
                        if (tgt.isDirect) {
                            ctrl.switchToDirect();
                            sleepMs(600);
                        } else {
                            const int bringupS = std::max(1, static_cast<int>(tgtDeadline - monoNow()));
                            ctrl.switchToVpn(tgt.id, QStringLiteral("full"), std::min(65, bringupS));
                            sleepMs(500);
                        }
                    } catch (const std::exception &e) {
                        QJsonObject err = makeResult(tgt, QStringLiteral("error"),
                                                     QString::fromUtf8(e.what()));
                        err[QStringLiteral("measured_at")] = resultTimestamp();
                        resultsMap.insert(tgt.id, err);
                        emitTargetDone(err);
                        continue;
                    }

                    if (cancelled())
                        break;
                    if (!budgetLeft(tgtDeadline, 3.0)) {
                        QJsonObject err = makeResult(tgt, QStringLiteral("error"),
                                                     budgetError(tgtDeadline));
                        err[QStringLiteral("measured_at")] = resultTimestamp();
                        resultsMap.insert(tgt.id, err);
                        emitTargetDone(err);
                        continue;
                    }

                    StageCb onStage = [this, idx, total, tgt](const QString &phase,
                                                             const QString &txt, double val,
                                                             double sub) {
                        emitProgress(idx + 1, total, tgt.id, phase, txt, val,
                                     (static_cast<double>(idx) + sub) / total);
                    };
                    QJsonObject res = benchmarkActiveConnection(
                        tgt, settings.directMode, timingForMode(settings.durationMode), cancel,
                        onStage, tgtDeadline);
                    resultsMap.insert(tgt.id, res);
                    emitTargetDone(res);
                }

                QJsonArray ordered = buildOrdered(allTargets, resultsMap);
                const QJsonObject scored = scoreResults(ordered, settings.scorePreset);
                ordered = scored.value(QStringLiteral("results")).toArray();
                const QJsonValue bv = scored.value(QStringLiteral("best"));
                if (bv.isObject())
                    bestObj = bv.toObject();
                else
                    bestObj = QJsonObject();
                if (!ordered.isEmpty())
                    saveLastReport(ordered, settings.scorePreset);
            } catch (...) {
                bodyEx = std::current_exception();
            }

            // finally: restore network or apply best
            if (!cancelled() && settings.autoApplyBest && !bestObj.isEmpty()) {
                try {
                    const QString tmode = settings.targetMode == QStringLiteral("full")
                                              ? QStringLiteral("full")
                                              : QStringLiteral("selective");
                    const QString bid = bestObj.value(QStringLiteral("target_id")).toString();
                    const QString bname = bestObj.value(QStringLiteral("display_name")).toString();
                    emitProgress(chosen.size(), chosen.size(), bid, QStringLiteral("connect"),
                                 QStringLiteral("Переключение на лучший VPN (%1)…").arg(bname),
                                 bestObj.value(QStringLiteral("score")).toDouble(), 0.98);
                    ctrl.switchToVpn(bid, tmode, 75);
                    syncShellJsonSelection(bid, tmode);
                    appliedBest = true;
                    const QString mlbl = tmode == QStringLiteral("full") ? QStringLiteral("Full")
                                                                         : QStringLiteral("Selective");
                    finalSummary = QStringLiteral("%1 (%2)").arg(bname, mlbl);
                } catch (...) {
                    ctrl.restoreInitial();
                    finalSummary = initial.humanSummary(allTargets);
                }
            } else {
                emitProgress(chosen.size(), chosen.size(), chosen.last().id,
                             QStringLiteral("connect"),
                             QStringLiteral("Возврат исходного состояния сети (%1)…")
                                 .arg(initial.humanSummary(allTargets)),
                             0.0, 0.98);
                ctrl.restoreInitial();
                finalSummary = initial.humanSummary(allTargets);
            }
            if (bodyEx)
                std::rethrow_exception(bodyEx);

            const QJsonArray orderedFinalRaw = buildOrdered(allTargets, resultsMap);
            const QJsonObject scoredFinal = scoreResults(orderedFinalRaw, settings.scorePreset);
            const QJsonArray orderedFinal = scoredFinal.value(QStringLiteral("results")).toArray();
            const QJsonValue bestFinal = scoredFinal.value(QStringLiteral("best"));

            QJsonObject outcome;
            outcome[QStringLiteral("results")] = orderedFinal;
            outcome[QStringLiteral("best")] = bestFinal;
            outcome[QStringLiteral("initial_snapshot")] = initial.toJson();
            outcome[QStringLiteral("final_summary")] = finalSummary;
            outcome[QStringLiteral("cancelled")] = cancelled();
            outcome[QStringLiteral("applied_best")] = appliedBest;
            outcome[QStringLiteral("started_at")] = startedAt;
            outcome[QStringLiteral("ended_at")] = historyTimestamp();
            outcome[QStringLiteral("trigger")] = trigger;
            outcome[QStringLiteral("settings")] = settings.toJson();
            emitFinished(outcome);
        } catch (const std::exception &e) {
            emitFailed(QString::fromUtf8(e.what()));
        } catch (...) {
            emitFailed(QStringLiteral("Ошибка измерительного ядра."));
        }
    }
};

Engine::Engine(QObject *parent)
    : QObject(parent)
{
    m_cancel.storeRelease(0);
    m_busy.storeRelease(0);
}

Engine::~Engine()
{
    if (m_worker) {
        m_cancel.storeRelease(1);
        if (m_worker->thread.joinable())
            m_worker->thread.join();
        delete m_worker;
        m_worker = nullptr;
    }
}

void Engine::run(const QList<Target> &allTargets, const QStringList &selectedIds,
                 const Settings &settings, const QJsonArray &existingResults,
                 const QString &trigger)
{
    if (!m_busy.testAndSetOrdered(0, 1)) {
        emit failed(QStringLiteral("Другой экземпляр проверки скорости уже выполняется."));
        return;
    }
    if (m_worker) {
        if (m_worker->thread.joinable())
            m_worker->thread.join();
        delete m_worker;
        m_worker = nullptr;
    }
    m_cancel.storeRelease(0);
    auto *w = new Worker();
    w->engine = this;
    w->allTargets = allTargets;
    w->selectedIds = selectedIds;
    w->settings = settings;
    w->existingResults = existingResults;
    w->trigger = trigger;
    m_worker = w;
    w->thread = std::thread([w]() { w->run(); });
}

void Engine::requestCancel()
{
    if (m_busy.loadAcquire() != 0)
        m_cancel.storeRelease(1);
}

bool Engine::isBusy() const
{
    return m_busy.loadAcquire() != 0;
}

} // namespace Bench
