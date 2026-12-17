// SPDX-License-Identifier: GPL-3.0-or-later
#include "stats.h"

#include <QAtomicInteger>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QHash>
#include <QMetaType>
#include <QRegularExpression>
#include <QSqlDatabase>
#include <QSqlError>
#include <QSqlQuery>
#include <QSqlRecord>
#include <QStandardPaths>
#include <QTime>

#include <algorithm>
#include <charconv>
#include <cmath>
#include <limits>
#include <optional>
#include <vector>

namespace {

constexpr int kSchemaVersion = 1;
constexpr int kMinRunsForRank = 3;
constexpr int kFullWeeks = 53;

const QStringList kProtos = {
    QStringLiteral("AmneziaWG"),
    QStringLiteral("VLESS"),
    QStringLiteral("WireGuard"),
    QStringLiteral("Xray"),
};

const QStringList kSchemaStatements = {
    QStringLiteral(
        "CREATE TABLE IF NOT EXISTS meta (\n"
        "    key   TEXT PRIMARY KEY,\n"
        "    value TEXT NOT NULL\n"
        ")"),
    QStringLiteral(
        "CREATE TABLE IF NOT EXISTS providers (\n"
        "    id           TEXT PRIMARY KEY,\n"
        "    first_seen   TEXT NOT NULL,\n"
        "    last_seen    TEXT NOT NULL,\n"
        "    status       TEXT NOT NULL DEFAULT 'active',\n"
        "    missing_since TEXT,\n"
        "    merged_into  TEXT,\n"
        "    created_at_attrs TEXT\n"
        ")"),
    QStringLiteral(
        "CREATE TABLE IF NOT EXISTS provider_names (\n"
        "    provider_id TEXT NOT NULL,\n"
        "    name        TEXT NOT NULL,\n"
        "    valid_from  TEXT NOT NULL,\n"
        "    valid_to    TEXT,\n"
        "    PRIMARY KEY (provider_id, valid_from)\n"
        ")"),
    QStringLiteral(
        "CREATE TABLE IF NOT EXISTS provider_attrs (\n"
        "    provider_id TEXT NOT NULL,\n"
        "    kind        TEXT,\n"
        "    country     TEXT,\n"
        "    proto       TEXT,\n"
        "    mode        TEXT,\n"
        "    valid_from  TEXT NOT NULL,\n"
        "    valid_to    TEXT,\n"
        "    PRIMARY KEY (provider_id, valid_from)\n"
        ")"),
    QStringLiteral(
        "CREATE TABLE IF NOT EXISTS runs (\n"
        "    run_id            INTEGER PRIMARY KEY AUTOINCREMENT,\n"
        "    started_at        TEXT NOT NULL,\n"
        "    ended_at          TEXT NOT NULL,\n"
        "    app_version       TEXT,\n"
        "    threshold_mode    TEXT,\n"
        "    trigger           TEXT,\n"
        "    base_direct_ping  REAL,\n"
        "    base_direct_jitter REAL,\n"
        "    ok                INTEGER NOT NULL DEFAULT 1\n"
        ")"),
    QStringLiteral(
        "CREATE TABLE IF NOT EXISTS samples (\n"
        "    run_id        INTEGER NOT NULL,\n"
        "    target_id     TEXT NOT NULL,\n"
        "    ping_ms       REAL,\n"
        "    jitter_ms     REAL,\n"
        "    ttfb_ms       REAL,\n"
        "    loss_pct      REAL,\n"
        "    download_mbps REAL,\n"
        "    upload_mbps   REAL,\n"
        "    score         REAL,\n"
        "    status        TEXT,\n"
        "    error         TEXT,\n"
        "    backend_note  TEXT,\n"
        "    threshold_mode TEXT,\n"
        "    measured_at   TEXT,\n"
        "    PRIMARY KEY (run_id, target_id)\n"
        ")"),
    QStringLiteral(
        "CREATE TABLE IF NOT EXISTS events (\n"
        "    run_id  INTEGER NOT NULL,\n"
        "    ts      TEXT NOT NULL,\n"
        "    kind    TEXT NOT NULL,\n"
        "    payload TEXT\n"
        ")"),
    QStringLiteral("CREATE INDEX IF NOT EXISTS idx_samples_target ON samples(target_id)"),
    QStringLiteral("CREATE INDEX IF NOT EXISTS idx_samples_run ON samples(run_id)"),
    QStringLiteral("CREATE INDEX IF NOT EXISTS idx_runs_started ON runs(started_at)"),
    QStringLiteral(
        "CREATE VIEW IF NOT EXISTS v_runs_daily AS\n"
        "SELECT substr(started_at, 1, 10) AS day,\n"
        "       COUNT(*) AS runs,\n"
        "       SUM(ok)  AS runs_ok\n"
        "FROM runs\n"
        "GROUP BY substr(started_at, 1, 10)"),
};

QString defaultDbPath()
{
    QString base = qEnvironmentVariable("XDG_STATE_HOME");
    if (base.isEmpty())
        base = QDir::homePath() + QStringLiteral("/.local/state");
    return QDir(base).filePath(QStringLiteral("caelestia-vpn-bench-2/stats.db"));
}

struct DbGuard {
    QString name;
    QSqlDatabase db;
    bool ok = false;

    explicit DbGuard(const QString &path)
    {
        static QAtomicInteger<quint64> counter;
        const quint64 id = counter.fetchAndAddRelaxed(1) + 1;
        name = QStringLiteral("caelestia-vpn-bench-2-stats-%1").arg(id);

        if (!path.isEmpty() && path != QStringLiteral(":memory:")
            && !path.startsWith(QStringLiteral("file:"))) {
            const QFileInfo fi(path);
            QDir().mkpath(fi.absolutePath());
        }

        db = QSqlDatabase::addDatabase(QStringLiteral("QSQLITE"), name);
        db.setDatabaseName(path);
        if (!db.open())
            return;

        QSqlQuery q(db);
        q.exec(QStringLiteral("PRAGMA journal_mode=WAL"));
        q.finish();
        q.exec(QStringLiteral("PRAGMA synchronous=NORMAL"));
        q.finish();
        q.exec(QStringLiteral("PRAGMA foreign_keys=ON"));
        q.finish();

        for (const QString &stmt : kSchemaStatements) {
            if (!q.exec(stmt)) {
                q.finish();
                return;
            }
            q.finish();
        }

        if (!q.exec(QStringLiteral("SELECT value FROM meta WHERE key = 'schema_version'"))) {
            q.finish();
            return;
        }
        const bool hasVersion = q.next();
        q.finish();
        if (!hasVersion) {
            QSqlQuery ins(db);
            ins.prepare(QStringLiteral("INSERT INTO meta(key, value) VALUES('schema_version', ?)"));
            ins.addBindValue(QString::number(kSchemaVersion));
            if (!ins.exec())
                return;
            ins.finish();
        }
        ok = true;
    }

    ~DbGuard()
    {
        if (db.isValid())
            db.close();
        db = QSqlDatabase();
        QSqlDatabase::removeDatabase(name);
    }
};

QString jsonEscape(const QString &s)
{
    QString out;
    out.reserve(s.size() + 8);
    for (const QChar ch : s) {
        const ushort u = ch.unicode();
        switch (u) {
        case '"': out += QStringLiteral("\\\""); break;
        case '\\': out += QStringLiteral("\\\\"); break;
        case '\b': out += QStringLiteral("\\b"); break;
        case '\f': out += QStringLiteral("\\f"); break;
        case '\n': out += QStringLiteral("\\n"); break;
        case '\r': out += QStringLiteral("\\r"); break;
        case '\t': out += QStringLiteral("\\t"); break;
        default:
            if (u < 0x20) {
                out += QStringLiteral("\\u%1").arg(u, 4, 16, QLatin1Char('0'));
            } else {
                out += ch;
            }
            break;
        }
    }
    return out;
}

QString jsonQuoted(const QString &s)
{
    return QLatin1Char('"') + jsonEscape(s) + QLatin1Char('"');
}

QString pyFloatString(double d)
{
    if (std::isnan(d))
        return QStringLiteral("nan");
    if (std::isinf(d))
        return d < 0 ? QStringLiteral("-inf") : QStringLiteral("inf");
    char buf[64];
    const auto res = std::to_chars(buf, buf + sizeof(buf), d);
    QString s = QString::fromLatin1(buf, int(res.ptr - buf));
    if (!s.contains(QLatin1Char('.')) && !s.contains(QLatin1Char('e'))
        && !s.contains(QLatin1Char('E'))) {
        s += QStringLiteral(".0");
    }
    return s;
}

QString variantNumberString(const QVariant &v)
{
    switch (v.typeId()) {
    case QMetaType::Int:
    case QMetaType::UInt:
    case QMetaType::Long:
    case QMetaType::ULong:
    case QMetaType::LongLong:
    case QMetaType::ULongLong:
    case QMetaType::Short:
    case QMetaType::UShort:
        return QString::number(v.toLongLong());
    case QMetaType::Double:
    case QMetaType::Float:
        return pyFloatString(v.toDouble());
    default:
        return v.toString();
    }
}

QJsonValue variantToJson(const QVariant &v)
{
    if (!v.isValid() || v.isNull())
        return QJsonValue(QJsonValue::Null);
    switch (v.typeId()) {
    case QMetaType::Bool:
        return QJsonValue(v.toBool());
    case QMetaType::Int:
    case QMetaType::UInt:
    case QMetaType::Long:
    case QMetaType::ULong:
    case QMetaType::LongLong:
    case QMetaType::ULongLong:
    case QMetaType::Short:
    case QMetaType::UShort:
    case QMetaType::Double:
    case QMetaType::Float:
        return QJsonValue(v.toDouble());
    case QMetaType::QString:
        return QJsonValue(v.toString());
    case QMetaType::QByteArray:
        return QJsonValue(QString::fromUtf8(v.toByteArray()));
    default:
        return QJsonValue::fromVariant(v);
    }
}

QJsonValue optToJson(const std::optional<double> &v)
{
    if (!v)
        return QJsonValue(QJsonValue::Null);
    return QJsonValue(*v);
}

QString scalarString(const QJsonValue &v)
{
    if (v.isString())
        return v.toString();
    if (v.isDouble())
        return pyFloatString(v.toDouble());
    if (v.isBool())
        return v.toBool() ? QStringLiteral("True") : QStringLiteral("False");
    return QString();
}

bool jsonNumber(const QJsonValue &v, double *out)
{
    if (v.isDouble()) {
        *out = v.toDouble();
        return true;
    }
    if (v.isString()) {
        bool ok = false;
        const double d = v.toString().trimmed().toDouble(&ok);
        if (ok) {
            *out = d;
            return true;
        }
    }
    return false;
}

bool rowNumber(const QJsonObject &row, const QString &key, double *out)
{
    const auto it = row.constFind(key);
    if (it == row.constEnd())
        return false;
    return jsonNumber(*it, out);
}

bool rowIsOk(const QJsonObject &row)
{
    const QJsonValue v = row.value(QStringLiteral("status"));
    return v.isString() && v.toString() == QStringLiteral("ok");
}

QString rowStatus(const QJsonObject &row)
{
    return scalarString(row.value(QStringLiteral("status")));
}

std::optional<double> median(std::vector<double> values)
{
    if (values.empty())
        return std::nullopt;
    std::sort(values.begin(), values.end());
    const size_t n = values.size();
    const size_t mid = n / 2;
    if (n % 2)
        return values[mid];
    return (values[mid - 1] + values[mid]) / 2.0;
}

double round1(double value)
{
    if (!std::isfinite(value))
        return value;
    char buf[64];
    const auto res = std::to_chars(buf, buf + sizeof(buf), value,
                                   std::chars_format::fixed, 1);
    double out = 0.0;
    if (res.ec == std::errc()) {
        const auto parsed = std::from_chars(buf, res.ptr, out);
        if (parsed.ec != std::errc())
            out = std::round(value * 10.0) / 10.0;
    } else {
        out = std::round(value * 10.0) / 10.0;
    }
    if (out == 0.0)
        out = 0.0;
    return out;
}

std::optional<double> roundedMedian(std::vector<double> values)
{
    const auto m = median(std::move(values));
    if (!m)
        return std::nullopt;
    return round1(*m);
}

QDateTime parseTs(const QJsonValue &value)
{
    if (!value.isString())
        return {};
    const QString s = value.toString();
    static const QRegularExpression re(
        QStringLiteral("^\\d{4}-\\d{2}-\\d{2}(?:[ T]\\d{2}:\\d{2}:\\d{2})?$"));
    if (!re.match(s).hasMatch())
        return {};
    if (s.size() == 10) {
        const QDate d = QDate::fromString(s, QStringLiteral("yyyy-MM-dd"));
        if (!d.isValid())
            return {};
        return QDateTime(d, QTime(0, 0, 0));
    }
    QString normalized = s;
    if (normalized.at(10) == QLatin1Char('T'))
        normalized[10] = QLatin1Char(' ');
    const QDateTime dt = QDateTime::fromString(normalized, QStringLiteral("yyyy-MM-dd HH:mm:ss"));
    if (!dt.isValid())
        return {};
    return dt;
}

QDateTime rowTs(const QJsonObject &row)
{
    return parseTs(row.value(QStringLiteral("started_at")));
}

QString tsString(const QDateTime &dt)
{
    return dt.toString(QStringLiteral("yyyy-MM-dd HH:mm:ss"));
}

QJsonArray niceLevels(const std::vector<double> &values)
{
    QJsonArray out;
    if (values.empty())
        return out;
    std::vector<double> vals = values;
    std::sort(vals.begin(), vals.end());
    if (vals.size() == 1) {
        for (int i = 0; i < 5; ++i)
            out.append(vals[0]);
        return out;
    }
    const int last = int(vals.size()) - 1;
    for (int i = 0; i < 5; ++i) {
        const double pos = double(i) * double(last) / 4.0;
        int idx = int(std::nearbyint(pos));
        idx = std::clamp(idx, 0, last);
        out.append(vals[size_t(idx)]);
    }
    return out;
}

struct Attrs {
    QString kind;
    QString country;
    QString proto;
};

bool isPyUpper(const QString &s)
{
    bool hasCased = false;
    for (const QChar ch : s) {
        if (ch.isUpper()) {
            hasCased = true;
        } else if (ch.isLower()) {
            return false;
        }
    }
    return hasCased;
}

Attrs parseDisplayName(const QString &displayName, const QString &protocol)
{
    Attrs out;
    const QString text = displayName.trimmed();
    if (text.isEmpty())
        return out;
    QStringList head = text.split(QRegularExpression(QStringLiteral("\\s+")), Qt::SkipEmptyParts);
    if (!head.isEmpty() && isPyUpper(head.first()) && head.first().size() <= 4) {
        out.kind = head.first();
        head.removeFirst();
    }
    QString proto;
    for (const QString &word : head) {
        if (kProtos.contains(word)) {
            proto = word;
            break;
        }
    }
    QStringList rest;
    for (const QString &word : head) {
        if (!kProtos.contains(word) && !word.startsWith(QLatin1Char('[')))
            rest.append(word);
    }
    out.country = rest.join(QLatin1Char(' ')).trimmed();
    out.proto = !proto.isEmpty() ? proto : protocol;
    return out;
}

QString attrsJson(const Attrs &attrs)
{
    return QStringLiteral("{\"kind\": ") + jsonQuoted(attrs.kind)
        + QStringLiteral(", \"country\": ") + jsonQuoted(attrs.country)
        + QStringLiteral(", \"proto\": ") + jsonQuoted(attrs.proto) + QLatin1Char('}');
}

bool upsertProvider(QSqlDatabase &db, const QString &targetId, const QString &displayName,
                    const QString &protocol, const QString &mode, const QString &day)
{
    const Attrs attrs = parseDisplayName(displayName, protocol);

    QSqlQuery sel(db);
    sel.prepare(QStringLiteral("SELECT id, created_at_attrs FROM providers WHERE id = ?"));
    sel.addBindValue(targetId);
    if (!sel.exec())
        return false;
    const bool exists = sel.next();
    sel.finish();

    if (!exists) {
        QSqlQuery insProv(db);
        insProv.prepare(QStringLiteral(
            "INSERT INTO providers(id, first_seen, last_seen, status, created_at_attrs) "
            "VALUES(?, ?, ?, 'active', ?)"));
        insProv.addBindValue(targetId);
        insProv.addBindValue(day);
        insProv.addBindValue(day);
        insProv.addBindValue(attrsJson(attrs));
        if (!insProv.exec())
            return false;
        insProv.finish();

        QSqlQuery insName(db);
        insName.prepare(QStringLiteral(
            "INSERT INTO provider_names(provider_id, name, valid_from, valid_to) "
            "VALUES(?, ?, ?, NULL)"));
        insName.addBindValue(targetId);
        insName.addBindValue(displayName);
        insName.addBindValue(day);
        if (!insName.exec())
            return false;
        insName.finish();

        QSqlQuery insAttrs(db);
        insAttrs.prepare(QStringLiteral(
            "INSERT INTO provider_attrs(provider_id, kind, country, proto, mode, "
            "valid_from, valid_to) VALUES(?, ?, ?, ?, ?, ?, NULL)"));
        insAttrs.addBindValue(targetId);
        insAttrs.addBindValue(attrs.kind);
        insAttrs.addBindValue(attrs.country);
        insAttrs.addBindValue(attrs.proto);
        insAttrs.addBindValue(mode);
        insAttrs.addBindValue(day);
        if (!insAttrs.exec())
            return false;
        insAttrs.finish();
        return true;
    }

    QSqlQuery upd(db);
    upd.prepare(QStringLiteral(
        "UPDATE providers SET last_seen = ?, status = 'active', "
        "missing_since = NULL WHERE id = ?"));
    upd.addBindValue(day);
    upd.addBindValue(targetId);
    if (!upd.exec())
        return false;
    upd.finish();

    QSqlQuery nameSel(db);
    nameSel.prepare(QStringLiteral(
        "SELECT name FROM provider_names WHERE provider_id = ? AND valid_to IS NULL "
        "ORDER BY valid_from DESC LIMIT 1"));
    nameSel.addBindValue(targetId);
    if (!nameSel.exec())
        return false;
    bool haveName = nameSel.next();
    QString currentName;
    if (haveName)
        currentName = nameSel.value(0).toString();
    nameSel.finish();
    if (!haveName || currentName != displayName) {
        QSqlQuery closeName(db);
        closeName.prepare(QStringLiteral(
            "UPDATE provider_names SET valid_to = ? "
            "WHERE provider_id = ? AND valid_to IS NULL"));
        closeName.addBindValue(day);
        closeName.addBindValue(targetId);
        if (!closeName.exec())
            return false;
        closeName.finish();

        QSqlQuery insName(db);
        insName.prepare(QStringLiteral(
            "INSERT INTO provider_names(provider_id, name, valid_from, valid_to) "
            "VALUES(?, ?, ?, NULL)"));
        insName.addBindValue(targetId);
        insName.addBindValue(displayName);
        insName.addBindValue(day);
        if (!insName.exec())
            return false;
        insName.finish();
    }

    QSqlQuery attrSel(db);
    attrSel.prepare(QStringLiteral(
        "SELECT kind, country, proto, mode FROM provider_attrs WHERE provider_id = ? "
        "AND valid_to IS NULL ORDER BY valid_from DESC LIMIT 1"));
    attrSel.addBindValue(targetId);
    if (!attrSel.exec())
        return false;
    const bool haveAttr = attrSel.next();
    QString oldKind, oldCountry, oldProto;
    if (haveAttr) {
        oldKind = attrSel.value(0).toString();
        oldCountry = attrSel.value(1).toString();
        oldProto = attrSel.value(2).toString();
    }
    attrSel.finish();

    const bool changed = !haveAttr || oldKind != attrs.kind || oldCountry != attrs.country
        || oldProto != attrs.proto;
    if (changed) {
        QSqlQuery closeAttr(db);
        closeAttr.prepare(QStringLiteral(
            "UPDATE provider_attrs SET valid_to = ? "
            "WHERE provider_id = ? AND valid_to IS NULL"));
        closeAttr.addBindValue(day);
        closeAttr.addBindValue(targetId);
        if (!closeAttr.exec())
            return false;
        closeAttr.finish();

        QSqlQuery insAttrs(db);
        insAttrs.prepare(QStringLiteral(
            "INSERT INTO provider_attrs(provider_id, kind, country, proto, mode, "
            "valid_from, valid_to) VALUES(?, ?, ?, ?, ?, ?, NULL)"));
        insAttrs.addBindValue(targetId);
        insAttrs.addBindValue(attrs.kind);
        insAttrs.addBindValue(attrs.country);
        insAttrs.addBindValue(attrs.proto);
        insAttrs.addBindValue(mode);
        insAttrs.addBindValue(day);
        if (!insAttrs.exec())
            return false;
        insAttrs.finish();
    }
    return true;
}

QVariant nullableNumber(const QJsonValue &v)
{
    double d = 0.0;
    if (jsonNumber(v, &d))
        return QVariant(d);
    return QVariant();
}

QString sampleStatusText(const QJsonValue &v)
{
    return scalarString(v);
}

bool fetchSamples(QSqlDatabase &db, int days, const QString &scope,
                  const QStringList &targetIds, QStringList *fields,
                  QList<QList<QVariant>> *rows)
{
    const QDateTime since = QDateTime::currentDateTime().addSecs(-qint64(days) * 86400);
    QString sql = QStringLiteral(
        "SELECT s.*, r.started_at FROM samples s "
        "JOIN runs r ON r.run_id = s.run_id WHERE r.started_at >= ?");

    if (scope == QStringLiteral("vpn") || scope == QStringLiteral("direct")) {
        sql += scope == QStringLiteral("direct")
            ? QStringLiteral(" AND s.target_id IN "
                             "(SELECT id FROM providers WHERE id LIKE 'direct%')")
            : QStringLiteral(" AND s.target_id NOT IN "
                             "(SELECT id FROM providers WHERE id LIKE 'direct%')");
    }
    if (!targetIds.isEmpty()) {
        QStringList marks;
        for (int i = 0; i < targetIds.size(); ++i)
            marks.append(QStringLiteral("?"));
        sql += QStringLiteral(" AND s.target_id IN (") + marks.join(QLatin1Char(','))
            + QLatin1Char(')');
    }
    sql += QStringLiteral(" ORDER BY r.started_at");

    QSqlQuery q(db);
    if (!q.prepare(sql))
        return false;
    q.addBindValue(since.toString(QStringLiteral("yyyy-MM-dd HH:mm:ss")));
    for (const QString &id : targetIds)
        q.addBindValue(id);
    if (!q.exec())
        return false;

    const QSqlRecord rec = q.record();
    fields->clear();
    for (int i = 0; i < rec.count(); ++i)
        fields->append(rec.fieldName(i));

    rows->clear();
    while (q.next()) {
        QList<QVariant> values;
        values.reserve(rec.count());
        for (int i = 0; i < rec.count(); ++i)
            values.append(q.value(i));
        rows->append(values);
    }
    return true;
}

QJsonObject rowToJson(const QStringList &fields, const QList<QVariant> &values)
{
    QJsonObject obj;
    const int n = std::min(fields.size(), values.size());
    for (int i = 0; i < n; ++i)
        obj.insert(fields.at(i), variantToJson(values.at(i)));
    return obj;
}

QJsonArray samplesArray(const QString &path, int days, const QString &scope,
                        const QStringList &targetIds)
{
    QJsonArray out;
    DbGuard guard(path);
    if (!guard.ok)
        return out;
    QStringList fields;
    QList<QList<QVariant>> rows;
    if (!fetchSamples(guard.db, days, scope, targetIds, &fields, &rows))
        return out;
    for (const auto &values : rows)
        out.append(rowToJson(fields, values));
    return out;
}

QString resolveName(const QString &targetId, const QJsonObject &names,
                    const QJsonObject &row)
{
    const QJsonValue fromNames = names.value(targetId);
    if (fromNames.isString() && !fromNames.toString().isEmpty())
        return fromNames.toString();
    const QString shown = scalarString(row.value(QStringLiteral("display_name")));
    return !shown.isEmpty() ? shown : targetId;
}

QString variantToCsv(const QVariant &v)
{
    if (!v.isValid() || v.isNull())
        return QString();
    switch (v.typeId()) {
    case QMetaType::Bool:
        return v.toBool() ? QStringLiteral("True") : QStringLiteral("False");
    case QMetaType::Int:
    case QMetaType::UInt:
    case QMetaType::Long:
    case QMetaType::ULong:
    case QMetaType::LongLong:
    case QMetaType::ULongLong:
    case QMetaType::Short:
    case QMetaType::UShort:
    case QMetaType::Double:
    case QMetaType::Float:
        return variantNumberString(v);
    case QMetaType::QByteArray:
        return QString::fromUtf8(v.toByteArray());
    default:
        return v.toString();
    }
}

QString csvEscape(const QString &s)
{
    const bool needQuote = s.contains(QLatin1Char(',')) || s.contains(QLatin1Char('"'))
        || s.contains(QLatin1Char('\n')) || s.contains(QLatin1Char('\r'));
    if (!needQuote)
        return s;
    QString out = QStringLiteral("\"");
    for (const QChar ch : s) {
        if (ch == QLatin1Char('"'))
            out += QStringLiteral("\"\"");
        else
            out += ch;
    }
    out += QLatin1Char('"');
    return out;
}

QString variantToJsonLiteral(const QVariant &v)
{
    if (!v.isValid() || v.isNull())
        return QStringLiteral("null");
    switch (v.typeId()) {
    case QMetaType::Bool:
        return v.toBool() ? QStringLiteral("true") : QStringLiteral("false");
    case QMetaType::Int:
    case QMetaType::UInt:
    case QMetaType::Long:
    case QMetaType::ULong:
    case QMetaType::LongLong:
    case QMetaType::ULongLong:
    case QMetaType::Short:
    case QMetaType::UShort:
        return QString::number(v.toLongLong());
    case QMetaType::Double:
    case QMetaType::Float:
        return pyFloatString(v.toDouble());
    case QMetaType::QByteArray:
        return jsonQuoted(QString::fromUtf8(v.toByteArray()));
    default:
        return jsonQuoted(v.toString());
    }
}

} // namespace

Stats::Stats(const QString &path)
    : m_path(path.isEmpty() ? defaultDbPath() : path)
{
}

bool Stats::ensureSchema()
{
    DbGuard guard(m_path);
    return guard.ok;
}

int Stats::schemaVersion()
{
    DbGuard guard(m_path);
    if (!guard.ok)
        return 0;
    QSqlQuery q(guard.db);
    if (!q.exec(QStringLiteral("SELECT value FROM meta WHERE key = 'schema_version'")))
        return 0;
    if (!q.next())
        return 0;
    bool ok = false;
    const int version = q.value(0).toString().toInt(&ok);
    return ok ? version : 0;
}

QJsonArray Stats::samplesBetween(int days, const QString &scope,
                                 const QStringList &targetIds)
{
    return samplesArray(m_path, days, scope, targetIds);
}

QJsonObject Stats::providerNamesMap(const QStringList &targetIds)
{
    QJsonObject out;
    DbGuard guard(m_path);
    if (!guard.ok)
        return out;
    QString sql = QStringLiteral("SELECT provider_id, name FROM provider_names");
    if (!targetIds.isEmpty()) {
        QStringList marks;
        for (int i = 0; i < targetIds.size(); ++i)
            marks.append(QStringLiteral("?"));
        sql += QStringLiteral(" WHERE provider_id IN (") + marks.join(QLatin1Char(','))
            + QLatin1Char(')');
    }
    sql += QStringLiteral(" ORDER BY provider_id, valid_from");
    QSqlQuery q(guard.db);
    if (!q.prepare(sql))
        return out;
    for (const QString &id : targetIds)
        q.addBindValue(id);
    if (!q.exec())
        return out;
    while (q.next())
        out.insert(q.value(0).toString(), q.value(1).toString());
    return out;
}

QJsonArray Stats::leaderboard(int days, const QString &scope,
                              const QStringList &targetIds)
{
    QJsonArray out;
    DbGuard guard(m_path);
    if (!guard.ok)
        return out;
    QStringList fields;
    QList<QList<QVariant>> rows;
    if (!fetchSamples(guard.db, days, scope, targetIds, &fields, &rows))
        return out;

    const int targetIdx = fields.indexOf(QStringLiteral("target_id"));
    const int scoreIdx = fields.indexOf(QStringLiteral("score"));
    const int pingIdx = fields.indexOf(QStringLiteral("ping_ms"));
    const int jitterIdx = fields.indexOf(QStringLiteral("jitter_ms"));
    const int downIdx = fields.indexOf(QStringLiteral("download_mbps"));
    const int upIdx = fields.indexOf(QStringLiteral("upload_mbps"));
    const int lossIdx = fields.indexOf(QStringLiteral("loss_pct"));
    const int statusIdx = fields.indexOf(QStringLiteral("status"));
    const int startedIdx = fields.indexOf(QStringLiteral("started_at"));
    if (targetIdx < 0 || startedIdx < 0)
        return out;

    struct Group {
        QString targetId;
        QList<QList<QVariant>> items;
    };
    QStringList order;
    QHash<QString, int> indexOf;
    QList<Group> groups;
    for (const auto &values : rows) {
        const QString tid = values.at(targetIdx).toString();
        if (!indexOf.contains(tid)) {
            indexOf.insert(tid, groups.size());
            order.append(tid);
            groups.append(Group{tid, {}});
        }
        groups[indexOf.value(tid)].items.append(values);
    }

    auto valAt = [](const QList<QVariant> &row, int idx) -> QVariant {
        return (idx >= 0 && idx < row.size()) ? row.at(idx) : QVariant();
    };
    auto optDouble = [](const QVariant &v) -> std::optional<double> {
        if (!v.isValid() || v.isNull())
            return std::nullopt;
        bool ok = false;
        const double d = v.toDouble(&ok);
        return ok ? std::optional<double>(d) : std::nullopt;
    };
    auto optString = [](const QVariant &v) -> QString {
        return v.isValid() && !v.isNull() ? v.toString() : QString();
    };

    struct BoardEntry {
        QJsonObject obj;
        std::optional<double> scoreMedian;
    };
    QList<BoardEntry> entries;
    for (const Group &group : groups) {
        QList<QList<QVariant>> okItems;
        for (const auto &row : group.items) {
            if (optString(valAt(row, statusIdx)) == QStringLiteral("ok"))
                okItems.append(row);
        }
        const QList<QList<QVariant>> &src = okItems.isEmpty() ? group.items : okItems;

        std::vector<double> scoreVals, pingVals, jitterVals, downVals, upVals, lossVals;
        std::optional<double> best;
        for (const auto &row : src) {
            const auto s = optDouble(valAt(row, scoreIdx));
            if (s) {
                scoreVals.push_back(*s);
                if (!best || *s > *best)
                    best = *s;
            }
            const auto p = optDouble(valAt(row, pingIdx));
            if (p) pingVals.push_back(*p);
            const auto j = optDouble(valAt(row, jitterIdx));
            if (j) jitterVals.push_back(*j);
            const auto d = optDouble(valAt(row, downIdx));
            if (d) downVals.push_back(*d);
            const auto u = optDouble(valAt(row, upIdx));
            if (u) upVals.push_back(*u);
            const auto l = optDouble(valAt(row, lossIdx));
            if (l) lossVals.push_back(*l);
        }

        QString name = group.targetId;
        {
            QSqlQuery nq(guard.db);
            nq.prepare(QStringLiteral(
                "SELECT name FROM provider_names WHERE provider_id = ? "
                "ORDER BY valid_from DESC LIMIT 1"));
            nq.addBindValue(group.targetId);
            if (nq.exec() && nq.next())
                name = nq.value(0).toString();
        }

        const int runs = src.size();
        QString lastSeen;
        for (const auto &row : src) {
            const QVariant v = valAt(row, startedIdx);
            if (v.isValid() && !v.isNull()) {
                const QString ts = v.toString();
                if (lastSeen.isEmpty() || ts > lastSeen)
                    lastSeen = ts;
            }
        }

        const auto scoreMed = median(std::move(scoreVals));
        QJsonObject obj;
        obj.insert(QStringLiteral("target_id"), group.targetId);
        obj.insert(QStringLiteral("name"), name);
        obj.insert(QStringLiteral("runs"), runs);
        obj.insert(QStringLiteral("score_median"), optToJson(scoreMed));
        obj.insert(QStringLiteral("score_best"), optToJson(best));
        obj.insert(QStringLiteral("ping_median"), optToJson(median(std::move(pingVals))));
        obj.insert(QStringLiteral("jitter_median"), optToJson(median(std::move(jitterVals))));
        obj.insert(QStringLiteral("down_median"), optToJson(median(std::move(downVals))));
        obj.insert(QStringLiteral("up_median"), optToJson(median(std::move(upVals))));
        obj.insert(QStringLiteral("loss_median"), optToJson(median(std::move(lossVals))));
        obj.insert(QStringLiteral("last_seen"), lastSeen);
        obj.insert(QStringLiteral("few_data"), runs < kMinRunsForRank);
        entries.append(BoardEntry{obj, scoreMed});
    }

    std::stable_sort(entries.begin(), entries.end(), [](const BoardEntry &a, const BoardEntry &b) {
        if (a.scoreMedian.has_value() != b.scoreMedian.has_value())
            return a.scoreMedian.has_value();
        const double av = a.scoreMedian.value_or(0.0);
        const double bv = b.scoreMedian.value_or(0.0);
        return av > bv;
    });
    for (const auto &entry : entries)
        out.append(entry.obj);
    return out;
}

QJsonObject Stats::headToHead(const QString &aId, const QString &bId, int days,
                              const QString &scope)
{
    QJsonObject result;
    DbGuard guard(m_path);
    if (!guard.ok)
        return result;

    QJsonObject names;
    {
        const QStringList ids = {aId, bId};
        QSqlQuery q(guard.db);
        q.prepare(QStringLiteral(
            "SELECT provider_id, name FROM provider_names WHERE provider_id IN (?, ?) "
            "ORDER BY provider_id, valid_from"));
        q.addBindValue(aId);
        q.addBindValue(bId);
        if (q.exec()) {
            while (q.next())
                names.insert(q.value(0).toString(), q.value(1).toString());
        }
    }

    QStringList fields;
    QList<QList<QVariant>> allRows;
    if (!fetchSamples(guard.db, days, scope, QStringList{aId, bId}, &fields, &allRows))
        return result;

    const int targetIdx = fields.indexOf(QStringLiteral("target_id"));
    const int startedIdx = fields.indexOf(QStringLiteral("started_at"));
    const int scoreIdx = fields.indexOf(QStringLiteral("score"));
    const int downIdx = fields.indexOf(QStringLiteral("download_mbps"));
    const int upIdx = fields.indexOf(QStringLiteral("upload_mbps"));
    const int pingIdx = fields.indexOf(QStringLiteral("ping_ms"));
    const int jitterIdx = fields.indexOf(QStringLiteral("jitter_ms"));
    const int lossIdx = fields.indexOf(QStringLiteral("loss_pct"));
    const int ttfbIdx = fields.indexOf(QStringLiteral("ttfb_ms"));
    const int statusIdx = fields.indexOf(QStringLiteral("status"));
    if (targetIdx < 0 || startedIdx < 0)
        return result;

    auto valAt = [](const QList<QVariant> &row, int idx) -> QVariant {
        return (idx >= 0 && idx < row.size()) ? row.at(idx) : QVariant();
    };
    auto optDouble = [](const QVariant &v) -> std::optional<double> {
        if (!v.isValid() || v.isNull())
            return std::nullopt;
        bool ok = false;
        const double d = v.toDouble(&ok);
        return ok ? std::optional<double>(d) : std::nullopt;
    };
    auto strAt = [](const QList<QVariant> &row, int idx) -> QString {
        const QVariant v = (idx >= 0 && idx < row.size()) ? row.at(idx) : QVariant();
        return v.isValid() && !v.isNull() ? v.toString() : QString();
    };

    QList<QList<QVariant>> aRows, bRows;
    for (const auto &row : allRows) {
        const QString tid = strAt(row, targetIdx);
        if (tid == aId)
            aRows.append(row);
        else if (tid == bId)
            bRows.append(row);
    }

    struct MetricDef {
        const char *key;
        int column;
        bool higher;
    };
    const MetricDef defs[] = {
        {"score", scoreIdx, true},
        {"down", downIdx, true},
        {"up", upIdx, true},
        {"ping", pingIdx, false},
        {"jitter", jitterIdx, false},
        {"loss", lossIdx, false},
        {"ttfb", ttfbIdx, false},
    };

    struct Side {
        QJsonObject obj;
        QHash<QString, std::optional<double>> metrics;
    };

    auto buildSide = [&](const QList<QList<QVariant>> &rows, const QString &targetId) -> Side {
        QList<QList<QVariant>> okRows;
        for (const auto &row : rows) {
            if (strAt(row, statusIdx) == QStringLiteral("ok"))
                okRows.append(row);
        }
        const QList<QList<QVariant>> &src = okRows.isEmpty() ? rows : okRows;
        QJsonObject metricsObj;
        QHash<QString, std::optional<double>> metricMap;
        for (const MetricDef &def : defs) {
            std::vector<double> vals;
            for (const auto &row : src) {
                const auto v = optDouble(valAt(row, def.column));
                if (v)
                    vals.push_back(*v);
            }
            const auto m = roundedMedian(std::move(vals));
            metricMap.insert(QString::fromLatin1(def.key), m);
            metricsObj.insert(QString::fromLatin1(def.key), optToJson(m));
        }
        QString lastSeen;
        for (const auto &row : src) {
            const QString ts = strAt(row, startedIdx);
            if (!ts.isEmpty() && (lastSeen.isEmpty() || ts > lastSeen))
                lastSeen = ts;
        }
        QJsonObject sideObj;
        const QString name = names.contains(targetId) && names.value(targetId).isString()
            ? names.value(targetId).toString()
            : targetId;
        sideObj.insert(QStringLiteral("target_id"), targetId);
        sideObj.insert(QStringLiteral("name"), name);
        sideObj.insert(QStringLiteral("runs"), src.size());
        sideObj.insert(QStringLiteral("metrics"), metricsObj);
        sideObj.insert(QStringLiteral("last_seen"), lastSeen);
        sideObj.insert(QStringLiteral("few_data"), src.size() < kMinRunsForRank);
        return Side{sideObj, metricMap};
    };

    const Side aSide = buildSide(aRows, aId);
    const Side bSide = buildSide(bRows, bId);

    QJsonArray metricsArr;
    for (const MetricDef &def : defs) {
        const QString key = QString::fromLatin1(def.key);
        const auto left = aSide.metrics.value(key);
        const auto right = bSide.metrics.value(key);
        std::optional<double> delta;
        if (left && right)
            delta = round1(*left - *right);
        QString winner;
        if (delta && round1(*delta) != 0.0) {
            const bool better = def.higher ? (*delta > 0) : (*delta < 0);
            winner = better ? QStringLiteral("a") : QStringLiteral("b");
        }
        QJsonObject mo;
        mo.insert(QStringLiteral("key"), key);
        mo.insert(QStringLiteral("a"), optToJson(left));
        mo.insert(QStringLiteral("b"), optToJson(right));
        mo.insert(QStringLiteral("delta"), optToJson(delta));
        mo.insert(QStringLiteral("winner"), winner);
        mo.insert(QStringLiteral("higher"), def.higher);
        metricsArr.append(mo);
    }

    // Paired score by day.
    struct DayScores {
        std::vector<double> a;
        std::vector<double> b;
    };
    QMap<QString, DayScores> perDay;
    for (const auto &row : allRows) {
        if (strAt(row, statusIdx) != QStringLiteral("ok"))
            continue;
        const QString started = strAt(row, startedIdx);
        const QString day = started.left(10);
        if (day.isEmpty())
            continue;
        const QString tid = strAt(row, targetIdx);
        const auto score = optDouble(valAt(row, scoreIdx));
        auto &bucket = perDay[day];
        if (tid == aId) {
            if (score)
                bucket.a.push_back(*score);
        } else if (tid == bId) {
            if (score)
                bucket.b.push_back(*score);
        }
    }

    int aDays = 0, bDays = 0, tieDays = 0;
    std::vector<double> deltas;
    for (auto it = perDay.constBegin(); it != perDay.constEnd(); ++it) {
        const DayScores &bucket = it.value();
        if (bucket.a.empty() || bucket.b.empty())
            continue;
        const auto left = median(bucket.a);
        const auto right = median(bucket.b);
        if (!left || !right)
            continue;
        const double leftR = round1(*left);
        const double rightR = round1(*right);
        const double delta = leftR - rightR;
        deltas.push_back(delta);
        const double roundedDelta = round1(delta);
        if (roundedDelta > 0)
            ++aDays;
        else if (roundedDelta < 0)
            ++bDays;
        else
            ++tieDays;
    }

    QJsonObject paired;
    const int pairedDays = aDays + bDays + tieDays;
    paired.insert(QStringLiteral("days"), pairedDays);
    paired.insert(QStringLiteral("a_days"), aDays);
    paired.insert(QStringLiteral("b_days"), bDays);
    paired.insert(QStringLiteral("tie_days"), tieDays);
    paired.insert(QStringLiteral("median_delta"), optToJson(roundedMedian(deltas)));
    paired.insert(QStringLiteral("few_data"), pairedDays < kMinRunsForRank);

    result.insert(QStringLiteral("a"), aSide.obj);
    result.insert(QStringLiteral("b"), bSide.obj);
    result.insert(QStringLiteral("metrics"), metricsArr);
    result.insert(QStringLiteral("paired"), paired);
    result.insert(QStringLiteral("same"), aId == bId);
    return result;
}

QJsonObject Stats::providerProfile(const QString &targetId, int days,
                                   const QString &scope)
{
    QJsonObject result;
    DbGuard guard(m_path);
    if (!guard.ok)
        return result;

    QJsonObject names;
    {
        QSqlQuery q(guard.db);
        q.prepare(QStringLiteral(
            "SELECT provider_id, name FROM provider_names WHERE provider_id = ? "
            "ORDER BY provider_id, valid_from"));
        q.addBindValue(targetId);
        if (q.exec()) {
            while (q.next())
                names.insert(q.value(0).toString(), q.value(1).toString());
        }
    }

    QStringList fields;
    QList<QList<QVariant>> rows;
    if (!fetchSamples(guard.db, days, scope, QStringList{targetId}, &fields, &rows))
        return result;

    const int startedIdx = fields.indexOf(QStringLiteral("started_at"));
    const int scoreIdx = fields.indexOf(QStringLiteral("score"));
    const int downIdx = fields.indexOf(QStringLiteral("download_mbps"));
    const int upIdx = fields.indexOf(QStringLiteral("upload_mbps"));
    const int pingIdx = fields.indexOf(QStringLiteral("ping_ms"));
    const int jitterIdx = fields.indexOf(QStringLiteral("jitter_ms"));
    const int lossIdx = fields.indexOf(QStringLiteral("loss_pct"));
    const int ttfbIdx = fields.indexOf(QStringLiteral("ttfb_ms"));
    const int statusIdx = fields.indexOf(QStringLiteral("status"));
    if (startedIdx < 0)
        return result;

    auto valAt = [](const QList<QVariant> &row, int idx) -> QVariant {
        return (idx >= 0 && idx < row.size()) ? row.at(idx) : QVariant();
    };
    auto optDouble = [](const QVariant &v) -> std::optional<double> {
        if (!v.isValid() || v.isNull())
            return std::nullopt;
        bool ok = false;
        const double d = v.toDouble(&ok);
        return ok ? std::optional<double>(d) : std::nullopt;
    };
    auto strAt = [](const QList<QVariant> &row, int idx) -> QString {
        const QVariant v = (idx >= 0 && idx < row.size()) ? row.at(idx) : QVariant();
        return v.isValid() && !v.isNull() ? v.toString() : QString();
    };

    QList<QList<QVariant>> okRows;
    for (const auto &row : rows) {
        if (strAt(row, statusIdx) == QStringLiteral("ok"))
            okRows.append(row);
    }
    const QList<QList<QVariant>> &src = okRows.isEmpty() ? rows : okRows;

    struct MetricDef {
        const char *key;
        int column;
    };
    const MetricDef defs[] = {
        {"score", scoreIdx}, {"down", downIdx}, {"up", upIdx}, {"ping", pingIdx},
        {"jitter", jitterIdx}, {"loss", lossIdx}, {"ttfb", ttfbIdx},
    };
    QJsonObject metricsObj;
    for (const MetricDef &def : defs) {
        std::vector<double> vals;
        for (const auto &row : src) {
            const auto v = optDouble(valAt(row, def.column));
            if (v)
                vals.push_back(*v);
        }
        metricsObj.insert(QString::fromLatin1(def.key),
                          optToJson(roundedMedian(std::move(vals))));
    }

    QMap<QString, std::vector<double>> perDay;
    QMap<QString, int> runsPerDay;
    for (const auto &row : okRows) {
        const QString day = strAt(row, startedIdx).left(10);
        if (day.isEmpty())
            continue;
        runsPerDay[day] += 1;
        const auto score = optDouble(valAt(row, scoreIdx));
        if (score) {
            perDay[day].push_back(*score);
        } else {
            perDay[day]; // ensure key exists as in Python setdefault
        }
    }

    QJsonArray series;
    QString bestDay;
    std::optional<double> bestScore;
    for (auto it = runsPerDay.constBegin(); it != runsPerDay.constEnd(); ++it) {
        const QString day = it.key();
        const auto score = roundedMedian(perDay.value(day));
        QJsonObject item;
        item.insert(QStringLiteral("day"), day);
        item.insert(QStringLiteral("runs"), it.value());
        item.insert(QStringLiteral("score"), optToJson(score));
        series.append(item);
        if (score && (!bestScore || *score > *bestScore)) {
            bestDay = day;
            bestScore = score;
        }
    }

    QString lastSeen;
    for (const auto &row : src) {
        const QString ts = strAt(row, startedIdx);
        if (!ts.isEmpty() && (lastSeen.isEmpty() || ts > lastSeen))
            lastSeen = ts;
    }

    const QString name = names.contains(targetId) && names.value(targetId).isString()
        ? names.value(targetId).toString()
        : targetId;

    result.insert(QStringLiteral("target_id"), targetId);
    result.insert(QStringLiteral("name"), name);
    result.insert(QStringLiteral("runs"), src.size());
    result.insert(QStringLiteral("total"), rows.size());
    result.insert(QStringLiteral("ok_runs"), okRows.size());
    result.insert(QStringLiteral("error_runs"), rows.size() - okRows.size());
    result.insert(QStringLiteral("days_with_runs"), runsPerDay.size());
    result.insert(QStringLiteral("last_seen"), lastSeen);
    result.insert(QStringLiteral("few_data"), src.size() < kMinRunsForRank);
    result.insert(QStringLiteral("metrics"), metricsObj);
    result.insert(QStringLiteral("best_day"),
                  bestDay.isEmpty() ? QJsonValue(QJsonValue::Null) : QJsonValue(bestDay));
    result.insert(QStringLiteral("best_score"), optToJson(bestScore));
    result.insert(QStringLiteral("series"), series);
    return result;
}

QJsonObject Stats::yearMatrix(const QJsonArray &rows, const QDate &today)
{
    QDate ref = today;
    if (!ref.isValid())
        ref = QDate::currentDate();

    QHash<QDate, std::vector<double>> perDay;
    QHash<QDate, int> runsPerDay;
    for (const QJsonValue &value : rows) {
        if (!value.isObject())
            continue;
        const QJsonObject row = value.toObject();
        const QDateTime ts = rowTs(row);
        if (!ts.isValid())
            continue;
        const QDate day = ts.date();
        runsPerDay[day] += 1;
        if (!perDay.contains(day))
            perDay.insert(day, {});
        double score = 0.0;
        if (rowIsOk(row) && rowNumber(row, QStringLiteral("score"), &score))
            perDay[day].push_back(score);
    }

    const QDate monday = ref.addDays(-(ref.dayOfWeek() - 1));
    const QDate start = monday.addDays(-7 * (kFullWeeks - 1));
    QJsonArray cells;
    std::vector<double> values;
    for (int week = 0; week < kFullWeeks; ++week) {
        for (int wd = 0; wd < 7; ++wd) {
            const QDate day = start.addDays(week * 7 + wd);
            const bool future = day > ref;
            QJsonObject cell;
            cell.insert(QStringLiteral("col"), week);
            cell.insert(QStringLiteral("row"), wd);
            cell.insert(QStringLiteral("day"),
                        future ? QJsonValue(QJsonValue::Null)
                               : QJsonValue(day.toString(QStringLiteral("yyyy-MM-dd"))));
            const auto med = future ? std::nullopt : median(perDay.value(day));
            if (med)
                values.push_back(*med);
            cell.insert(QStringLiteral("value"), optToJson(med));
            cell.insert(QStringLiteral("runs"), future ? 0 : runsPerDay.value(day, 0));
            cells.append(cell);
        }
    }
    QJsonObject out;
    out.insert(QStringLiteral("cells"), cells);
    out.insert(QStringLiteral("cols"), kFullWeeks);
    out.insert(QStringLiteral("rows"), 7);
    out.insert(QStringLiteral("start"), start.toString(QStringLiteral("yyyy-MM-dd")));
    out.insert(QStringLiteral("bounds"), niceLevels(values));
    return out;
}

QJsonObject Stats::hoursMatrix(const QJsonArray &rows)
{
    QHash<int, std::vector<double>> buckets;
    QHash<int, int> runsIn;
    for (const QJsonValue &value : rows) {
        if (!value.isObject())
            continue;
        const QJsonObject row = value.toObject();
        const QDateTime ts = rowTs(row);
        if (!ts.isValid())
            continue;
        const int hour = ts.time().hour();
        const int wd = ts.date().dayOfWeek() - 1;
        const int key = hour * 7 + wd;
        runsIn[key] += 1;
        double down = 0.0;
        if (rowIsOk(row) && rowNumber(row, QStringLiteral("download_mbps"), &down))
            buckets[key].push_back(down);
    }

    QJsonArray cells;
    std::vector<double> values;
    for (int hour = 0; hour < 24; ++hour) {
        for (int wd = 0; wd < 7; ++wd) {
            const int key = hour * 7 + wd;
            const auto med = median(buckets.value(key));
            if (med)
                values.push_back(*med);
            QJsonObject cell;
            cell.insert(QStringLiteral("col"), hour);
            cell.insert(QStringLiteral("row"), wd);
            cell.insert(QStringLiteral("hour"), hour);
            cell.insert(QStringLiteral("value"), optToJson(med));
            cell.insert(QStringLiteral("runs"), runsIn.value(key, 0));
            cells.append(cell);
        }
    }
    QJsonObject out;
    out.insert(QStringLiteral("cells"), cells);
    out.insert(QStringLiteral("cols"), 24);
    out.insert(QStringLiteral("rows"), 7);
    out.insert(QStringLiteral("bounds"), niceLevels(values));
    return out;
}

QJsonObject Stats::computeKpis(const QJsonArray &rows, const QJsonArray &board,
                               const QDateTime &now)
{
    const QDateTime ref = now.isValid() ? now : QDateTime::currentDateTime();
    QList<QJsonObject> okRows;
    for (const QJsonValue &value : rows) {
        if (!value.isObject())
            continue;
        const QJsonObject row = value.toObject();
        if (rowIsOk(row))
            okRows.append(row);
    }

    QHash<QDate, std::vector<double>> perDay;
    QHash<QDate, int> runsPerDay;
    QList<QDate> dayOrder;
    for (const QJsonObject &row : okRows) {
        const QDateTime ts = rowTs(row);
        if (!ts.isValid())
            continue;
        const QDate day = ts.date();
        runsPerDay[day] += 1;
        double score = 0.0;
        if (rowNumber(row, QStringLiteral("score"), &score)) {
            if (!perDay.contains(day))
                dayOrder.append(day);
            perDay[day].push_back(score);
        }
    }

    QString bestDay;
    std::optional<double> bestScore;
    for (const QDate &day : dayOrder) {
        const auto value = median(perDay.value(day));
        if (!value)
            continue;
        if (!bestScore || *value > *bestScore) {
            bestDay = day.toString(QStringLiteral("yyyy-MM-dd"));
            bestScore = value;
        }
    }

    auto windowMedian = [&](int days, int shift) -> std::optional<double> {
        const QDateTime lo = ref.addDays(-(days + shift));
        const QDateTime hi = ref.addDays(-shift);
        std::vector<double> picked;
        for (const QJsonObject &row : okRows) {
            const QDateTime ts = rowTs(row);
            if (!ts.isValid() || ts < lo || ts >= hi)
                continue;
            double down = 0.0;
            if (rowNumber(row, QStringLiteral("download_mbps"), &down))
                picked.push_back(down);
        }
        return median(std::move(picked));
    };

    const auto lastWeek = windowMedian(7, 0);
    const auto prevWeek = windowMedian(7, 7);
    std::optional<double> trend;
    if (lastWeek && prevWeek && *prevWeek != 0.0)
        trend = (*lastWeek - *prevWeek) / *prevWeek * 100.0;

    std::optional<QDateTime> lastTs;
    for (const QJsonObject &row : okRows) {
        const QDateTime ts = rowTs(row);
        if (ts.isValid() && (!lastTs || ts > *lastTs))
            lastTs = ts;
    }

    std::vector<double> downVals, upVals, pingVals;
    for (const QJsonObject &row : okRows) {
        double v = 0.0;
        if (rowNumber(row, QStringLiteral("download_mbps"), &v))
            downVals.push_back(v);
        if (rowNumber(row, QStringLiteral("upload_mbps"), &v))
            upVals.push_back(v);
        if (rowNumber(row, QStringLiteral("ping_ms"), &v))
            pingVals.push_back(v);
    }

    QJsonObject out;
    out.insert(QStringLiteral("best_day"),
               bestDay.isEmpty() ? QJsonValue(QJsonValue::Null) : QJsonValue(bestDay));
    out.insert(QStringLiteral("best_day_score"), optToJson(bestScore));
    const QDate bestDate = bestDay.isEmpty() ? QDate()
                                             : QDate::fromString(bestDay, QStringLiteral("yyyy-MM-dd"));
    out.insert(QStringLiteral("best_day_runs"),
               bestDate.isValid() ? runsPerDay.value(bestDate, 0) : 0);
    out.insert(QStringLiteral("best_provider"),
               board.isEmpty() ? QJsonValue(QJsonValue::Null) : board.first());
    out.insert(QStringLiteral("down_median"), optToJson(median(std::move(downVals))));
    out.insert(QStringLiteral("up_median"), optToJson(median(std::move(upVals))));
    out.insert(QStringLiteral("ping_median"), optToJson(median(std::move(pingVals))));
    out.insert(QStringLiteral("trend_pct"), optToJson(trend));
    out.insert(QStringLiteral("last_run"),
               lastTs ? QJsonValue(tsString(*lastTs)) : QJsonValue(QJsonValue::Null));
    out.insert(QStringLiteral("days_with_runs"), runsPerDay.size());
    out.insert(QStringLiteral("samples"), okRows.size());
    return out;
}

QJsonArray Stats::boardSorted(const QJsonArray &board, const QString &key)
{
    QString field = QStringLiteral("score_median");
    if (key == QStringLiteral("score"))
        field = QStringLiteral("score_median");
    else if (key == QStringLiteral("ping"))
        field = QStringLiteral("ping_median");
    else if (key == QStringLiteral("down"))
        field = QStringLiteral("down_median");
    else if (key == QStringLiteral("up"))
        field = QStringLiteral("up_median");
    const bool ascending = key == QStringLiteral("ping");

    struct Entry {
        QJsonObject obj;
        int missing;
        double number;
        QString name;
    };
    QList<Entry> entries;
    for (const QJsonValue &value : board) {
        if (!value.isObject())
            continue;
        const QJsonObject obj = value.toObject();
        const QJsonValue fieldValue = obj.value(field);
        double number = 0.0;
        int missing = 1;
        if (jsonNumber(fieldValue, &number))
            missing = 0;
        else
            number = 0.0;
        QString name;
        const QJsonValue nameValue = obj.value(QStringLiteral("name"));
        if (nameValue.isString())
            name = nameValue.toString();
        else if (!nameValue.isUndefined())
            name = nameValue.isNull() ? QStringLiteral("None") : scalarString(nameValue);
        entries.append(Entry{obj, missing, number, name});
    }
    std::stable_sort(entries.begin(), entries.end(), [&](const Entry &a, const Entry &b) {
        if (a.missing != b.missing)
            return a.missing < b.missing;
        const double an = ascending ? a.number : -a.number;
        const double bn = ascending ? b.number : -b.number;
        if (an != bn)
            return an < bn;
        return a.name < b.name;
    });
    QJsonArray out;
    for (const Entry &entry : entries)
        out.append(entry.obj);
    return out;
}

QJsonObject Stats::dayDetail(const QJsonArray &rows, const QString &day,
                             const QJsonObject &names)
{
    QJsonObject out;
    const QDate target = QDate::fromString(day, QStringLiteral("yyyy-MM-dd"));
    struct Picked {
        QDateTime ts;
        QJsonObject row;
    };
    QList<Picked> picked;
    if (target.isValid()) {
        for (const QJsonValue &value : rows) {
            if (!value.isObject())
                continue;
            const QJsonObject row = value.toObject();
            const QDateTime ts = rowTs(row);
            if (!ts.isValid() || ts.date() != target)
                continue;
            picked.append(Picked{ts, row});
        }
    }
    std::stable_sort(picked.begin(), picked.end(),
                     [](const Picked &a, const Picked &b) { return a.ts < b.ts; });

    struct ProviderAcc {
        QString targetId;
        QList<QJsonObject> items;
        QDateTime lastTs;
        bool haveTs = false;
    };
    QStringList order;
    QHash<QString, int> indexOf;
    QList<ProviderAcc> accs;
    for (const Picked &p : picked) {
        const QString tid = scalarString(p.row.value(QStringLiteral("target_id")));
        if (!indexOf.contains(tid)) {
            indexOf.insert(tid, accs.size());
            order.append(tid);
            accs.append(ProviderAcc{tid, {}, QDateTime(), false});
        }
        ProviderAcc &acc = accs[indexOf.value(tid)];
        acc.items.append(p.row);
        if (!acc.haveTs || p.ts > acc.lastTs) {
            acc.lastTs = p.ts;
            acc.haveTs = true;
        }
    }

    auto numOf = [](const QJsonObject &row, const QString &key) -> std::optional<double> {
        double v = 0.0;
        if (rowNumber(row, key, &v))
            return v;
        return std::nullopt;
    };

    struct ProvOut {
        QJsonObject obj;
        std::optional<double> score;
    };
    QList<ProvOut> provs;
    for (const ProviderAcc &acc : accs) {
        QList<QJsonObject> okItems;
        for (const QJsonObject &r : acc.items) {
            if (rowIsOk(r))
                okItems.append(r);
        }
        const QList<QJsonObject> &src = okItems.isEmpty() ? acc.items : okItems;
        std::vector<double> downVals, upVals, pingVals, jitterVals, scoreVals;
        for (const QJsonObject &r : src) {
            const auto d = numOf(r, QStringLiteral("download_mbps"));
            if (d) downVals.push_back(*d);
            const auto u = numOf(r, QStringLiteral("upload_mbps"));
            if (u) upVals.push_back(*u);
            const auto p = numOf(r, QStringLiteral("ping_ms"));
            if (p) pingVals.push_back(*p);
            const auto j = numOf(r, QStringLiteral("jitter_ms"));
            if (j) jitterVals.push_back(*j);
            const auto s = numOf(r, QStringLiteral("score"));
            if (s) scoreVals.push_back(*s);
        }
        std::optional<double> score;
        if (!okItems.isEmpty())
            score = median(std::move(scoreVals));
        const QString name = resolveName(acc.targetId, names, src.first());
        QJsonObject obj;
        obj.insert(QStringLiteral("target_id"), acc.targetId);
        obj.insert(QStringLiteral("name"), name);
        obj.insert(QStringLiteral("runs"), acc.items.size());
        obj.insert(QStringLiteral("ok"), okItems.size());
        obj.insert(QStringLiteral("score"), optToJson(score));
        obj.insert(QStringLiteral("down"), optToJson(median(std::move(downVals))));
        obj.insert(QStringLiteral("up"), optToJson(median(std::move(upVals))));
        obj.insert(QStringLiteral("ping"), optToJson(median(std::move(pingVals))));
        obj.insert(QStringLiteral("jitter"), optToJson(median(std::move(jitterVals))));
        obj.insert(QStringLiteral("last_ts"),
                   acc.haveTs ? QJsonValue(tsString(acc.lastTs)) : QJsonValue(QJsonValue::Null));
        provs.append(ProvOut{obj, score});
    }
    std::stable_sort(provs.begin(), provs.end(), [](const ProvOut &a, const ProvOut &b) {
        if (a.score.has_value() != b.score.has_value())
            return a.score.has_value();
        const double av = a.score.value_or(0.0);
        const double bv = b.score.value_or(0.0);
        return av > bv;
    });

    QList<QJsonObject> okRows;
    for (const Picked &p : picked) {
        if (rowIsOk(p.row))
            okRows.append(p.row);
    }
    std::vector<double> downVals, upVals, pingVals, scoreVals;
    for (const QJsonObject &r : okRows) {
        const auto d = numOf(r, QStringLiteral("download_mbps"));
        if (d) downVals.push_back(*d);
        const auto u = numOf(r, QStringLiteral("upload_mbps"));
        if (u) upVals.push_back(*u);
        const auto p = numOf(r, QStringLiteral("ping_ms"));
        if (p) pingVals.push_back(*p);
        const auto s = numOf(r, QStringLiteral("score"));
        if (s) scoreVals.push_back(*s);
    }

    QJsonArray providers;
    for (const ProvOut &p : provs)
        providers.append(p.obj);

    out.insert(QStringLiteral("day"),
               target.isValid() ? target.toString(QStringLiteral("yyyy-MM-dd")) : day);
    out.insert(QStringLiteral("runs"), picked.size());
    out.insert(QStringLiteral("providers"), providers);
    out.insert(QStringLiteral("down"), optToJson(median(std::move(downVals))));
    out.insert(QStringLiteral("up"), optToJson(median(std::move(upVals))));
    out.insert(QStringLiteral("ping"), optToJson(median(std::move(pingVals))));
    out.insert(QStringLiteral("score"), optToJson(median(std::move(scoreVals))));
    out.insert(QStringLiteral("first_ts"),
               picked.isEmpty() ? QJsonValue(QJsonValue::Null)
                                : QJsonValue(tsString(picked.first().ts)));
    out.insert(QStringLiteral("last_ts"),
               picked.isEmpty() ? QJsonValue(QJsonValue::Null)
                                : QJsonValue(tsString(picked.last().ts)));
    return out;
}

QJsonArray Stats::dayRuns(const QJsonArray &rows, const QString &day,
                          const QJsonObject &names)
{
    QJsonArray out;
    const QDate target = QDate::fromString(day, QStringLiteral("yyyy-MM-dd"));
    if (!target.isValid())
        return out;
    struct Item {
        QDateTime ts;
        QString name;
        QJsonObject obj;
    };
    QList<Item> items;
    for (const QJsonValue &value : rows) {
        if (!value.isObject())
            continue;
        const QJsonObject row = value.toObject();
        const QDateTime ts = rowTs(row);
        if (!ts.isValid() || ts.date() != target)
            continue;
        const QString targetId = scalarString(row.value(QStringLiteral("target_id")));
        const QString name = resolveName(targetId, names, row);
        auto objVal = [&row](const QString &key) {
            const QJsonValue v = row.value(key);
            return v.isUndefined() ? QJsonValue(QJsonValue::Null) : v;
        };
        QJsonObject obj;
        obj.insert(QStringLiteral("ts"), tsString(ts));
        obj.insert(QStringLiteral("target_id"), targetId);
        obj.insert(QStringLiteral("name"), name);
        obj.insert(QStringLiteral("down"), objVal(QStringLiteral("download_mbps")));
        obj.insert(QStringLiteral("up"), objVal(QStringLiteral("upload_mbps")));
        obj.insert(QStringLiteral("ping"), objVal(QStringLiteral("ping_ms")));
        obj.insert(QStringLiteral("score"), objVal(QStringLiteral("score")));
        obj.insert(QStringLiteral("status"), rowStatus(row));
        items.append(Item{ts, name, obj});
    }
    std::stable_sort(items.begin(), items.end(), [](const Item &a, const Item &b) {
        if (a.ts != b.ts)
            return a.ts < b.ts;
        return a.name < b.name;
    });
    for (const Item &item : items)
        out.append(item.obj);
    return out;
}

int Stats::recordRun(const QJsonArray &results, const QString &startedAt,
                     const QString &endedAt, const QString &appVersion,
                     const QString &thresholdMode, const QString &mode,
                     const QString &trigger, const QJsonValue &baseDirectPing,
                     const QJsonValue &baseDirectJitter)
{
    DbGuard guard(m_path);
    if (!guard.ok)
        return -1;

    const QString started = startedAt.isEmpty()
        ? QDateTime::currentDateTime().toString(QStringLiteral("yyyy-MM-dd HH:mm:ss"))
        : startedAt;
    const QString ended = endedAt.isEmpty() ? started : endedAt;
    const QString day = started.left(10);

    bool anyOk = false;
    for (const QJsonValue &value : results) {
        if (!value.isObject())
            continue;
        const QJsonObject obj = value.toObject();
        if (rowIsOk(obj)) {
            anyOk = true;
            break;
        }
    }

    if (!guard.db.transaction())
        return -1;

    QSqlQuery runQuery(guard.db);
    runQuery.prepare(QStringLiteral(
        "INSERT INTO runs(started_at, ended_at, app_version, threshold_mode, "
        "trigger, base_direct_ping, base_direct_jitter, ok) "
        "VALUES(?, ?, ?, ?, ?, ?, ?, ?)"));
    runQuery.addBindValue(started);
    runQuery.addBindValue(ended);
    runQuery.addBindValue(appVersion);
    runQuery.addBindValue(thresholdMode);
    runQuery.addBindValue(trigger);
    runQuery.addBindValue(nullableNumber(baseDirectPing));
    runQuery.addBindValue(nullableNumber(baseDirectJitter));
    runQuery.addBindValue(anyOk ? 1 : 0);
    if (!runQuery.exec()) {
        guard.db.rollback();
        return -1;
    }
    const int runId = runQuery.lastInsertId().toInt();
    runQuery.finish();

    bool success = true;
    for (const QJsonValue &value : results) {
        if (!value.isObject())
            continue;
        const QJsonObject r = value.toObject();
        const QString targetId = scalarString(r.value(QStringLiteral("target_id")));
        if (targetId.isEmpty())
            continue;
        QString displayName = scalarString(r.value(QStringLiteral("display_name")));
        if (displayName.isEmpty())
            displayName = targetId;
        QString protocol = scalarString(r.value(QStringLiteral("protocol")));

        if (!upsertProvider(guard.db, targetId, displayName, protocol, mode, day)) {
            success = false;
            break;
        }

        const QString statusRaw = sampleStatusText(r.value(QStringLiteral("status")));
        QString error = scalarString(r.value(QStringLiteral("error")));
        QString backendNote = scalarString(r.value(QStringLiteral("backend_note")));
        QString measuredAt = scalarString(r.value(QStringLiteral("measured_at")));
        if (measuredAt.isEmpty())
            measuredAt = started;

        QSqlQuery sq(guard.db);
        sq.prepare(QStringLiteral(
            "INSERT OR REPLACE INTO samples(run_id, target_id, ping_ms, jitter_ms, "
            "ttfb_ms, loss_pct, download_mbps, upload_mbps, score, status, error, "
            "backend_note, threshold_mode, measured_at) "
            "VALUES(?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)"));
        sq.addBindValue(runId);
        sq.addBindValue(targetId);
        sq.addBindValue(nullableNumber(r.value(QStringLiteral("ping_ms"))));
        sq.addBindValue(nullableNumber(r.value(QStringLiteral("jitter_ms"))));
        sq.addBindValue(nullableNumber(r.value(QStringLiteral("ttfb_ms"))));
        sq.addBindValue(nullableNumber(r.value(QStringLiteral("loss_pct"))));
        sq.addBindValue(nullableNumber(r.value(QStringLiteral("download_mbps"))));
        sq.addBindValue(nullableNumber(r.value(QStringLiteral("upload_mbps"))));
        sq.addBindValue(nullableNumber(r.value(QStringLiteral("score"))));
        const QJsonValue statusValue = r.value(QStringLiteral("status"));
        sq.addBindValue(statusValue.isString() ? QVariant(statusValue.toString()) : QVariant());
        sq.addBindValue(error);
        sq.addBindValue(backendNote);
        sq.addBindValue(thresholdMode);
        sq.addBindValue(measuredAt);
        if (!sq.exec()) {
            success = false;
            break;
        }
        sq.finish();

        const QString status = statusRaw;
        if (!status.isEmpty() && status != QStringLiteral("ok")
            && status != QStringLiteral("skipped")) {
            QSqlQuery eq(guard.db);
            eq.prepare(QStringLiteral(
                "INSERT INTO events(run_id, ts, kind, payload) VALUES(?, ?, ?, ?)"));
            eq.addBindValue(runId);
            eq.addBindValue(started);
            eq.addBindValue(status);
            eq.addBindValue(error.left(500));
            if (!eq.exec()) {
                success = false;
                break;
            }
            eq.finish();
        }
    }

    if (!success) {
        guard.db.rollback();
        return -1;
    }
    if (!guard.db.commit()) {
        guard.db.rollback();
        return -1;
    }
    return runId;
}

int Stats::clearHistory()
{
    DbGuard guard(m_path);
    if (!guard.ok)
        return -1;
    int before = 0;
    {
        QSqlQuery q(guard.db);
        if (!q.exec(QStringLiteral("SELECT COUNT(*) FROM runs")))
            return -1;
        if (q.next())
            before = q.value(0).toInt();
    }
    if (!guard.db.transaction())
        return -1;
    const QStringList stmts = {
        QStringLiteral("DELETE FROM events"),
        QStringLiteral("DELETE FROM samples"),
        QStringLiteral("DELETE FROM runs"),
        QStringLiteral("DELETE FROM sqlite_sequence WHERE name = 'runs'"),
    };
    for (const QString &sql : stmts) {
        QSqlQuery q(guard.db);
        if (!q.exec(sql)) {
            q.finish();
            guard.db.rollback();
            return -1;
        }
    }
    if (!guard.db.commit()) {
        guard.db.rollback();
        return -1;
    }
    return before;
}

QJsonArray Stats::lastRuns(int limit)
{
    QJsonArray out;
    DbGuard guard(m_path);
    if (!guard.ok)
        return out;
    QSqlQuery q(guard.db);
    q.prepare(QStringLiteral("SELECT * FROM runs ORDER BY started_at DESC LIMIT ?"));
    q.addBindValue(limit);
    if (!q.exec())
        return out;
    const QSqlRecord rec = q.record();
    while (q.next()) {
        QJsonObject obj;
        for (int i = 0; i < rec.count(); ++i)
            obj.insert(rec.fieldName(i), variantToJson(q.value(i)));
        out.append(obj);
    }
    return out;
}

int Stats::runCount()
{
    DbGuard guard(m_path);
    if (!guard.ok)
        return -1;
    QSqlQuery q(guard.db);
    if (!q.exec(QStringLiteral("SELECT COUNT(*) AS n FROM runs")))
        return -1;
    if (!q.next())
        return 0;
    return q.value(0).toInt();
}

int Stats::exportData(const QString &format, const QString &dest, int days,
                      const QString &scope, const QStringList &targetIds)
{
    DbGuard guard(m_path);
    if (!guard.ok)
        return -1;
    QStringList fields;
    QList<QList<QVariant>> rows;
    if (!fetchSamples(guard.db, days, scope, targetIds, &fields, &rows))
        return -1;

    const QFileInfo fi(dest);
    if (!QDir().mkpath(fi.absolutePath()))
        return -1;

    if (format == QStringLiteral("csv")) {
        const QStringList wanted = {
            QStringLiteral("run_id"), QStringLiteral("target_id"),
            QStringLiteral("started_at"), QStringLiteral("ping_ms"),
            QStringLiteral("jitter_ms"), QStringLiteral("ttfb_ms"),
            QStringLiteral("loss_pct"), QStringLiteral("download_mbps"),
            QStringLiteral("upload_mbps"), QStringLiteral("score"),
            QStringLiteral("status"), QStringLiteral("error"),
            QStringLiteral("backend_note"), QStringLiteral("threshold_mode"),
        };
        QHash<QString, int> colIndex;
        for (int i = 0; i < fields.size(); ++i)
            colIndex.insert(fields.at(i), i);

        QString text = wanted.join(QLatin1Char(',')) + QStringLiteral("\r\n");
        for (const auto &values : rows) {
            QStringList cells;
            for (const QString &name : wanted) {
                const int idx = colIndex.value(name, -1);
                const QVariant v = (idx >= 0 && idx < values.size()) ? values.at(idx)
                                                                     : QVariant();
                cells.append(csvEscape(variantToCsv(v)));
            }
            text += cells.join(QLatin1Char(',')) + QStringLiteral("\r\n");
        }
        QFile file(dest);
        if (!file.open(QIODevice::WriteOnly | QIODevice::Truncate))
            return -1;
        const QByteArray bytes = text.toUtf8();
        if (file.write(bytes) != bytes.size())
            return -1;
        file.close();
        return rows.size();
    }

    if (format == QStringLiteral("json")) {
        QString text;
        if (rows.isEmpty()) {
            text = QStringLiteral("[]");
        } else {
            text += QStringLiteral("[\n");
            for (int r = 0; r < rows.size(); ++r) {
                const auto &values = rows.at(r);
                text += QStringLiteral(" {\n");
                const int n = std::min(fields.size(), values.size());
                for (int c = 0; c < n; ++c) {
                    text += QStringLiteral("  ") + jsonQuoted(fields.at(c))
                        + QStringLiteral(": ") + variantToJsonLiteral(values.at(c));
                    text += (c + 1 < n) ? QStringLiteral(",\n") : QStringLiteral("\n");
                }
                text += QStringLiteral(" }");
                text += (r + 1 < rows.size()) ? QStringLiteral(",\n") : QStringLiteral("\n");
            }
            text += QLatin1Char(']');
        }
        QFile file(dest);
        if (!file.open(QIODevice::WriteOnly | QIODevice::Truncate))
            return -1;
        const QByteArray bytes = text.toUtf8();
        if (file.write(bytes) != bytes.size())
            return -1;
        file.close();
        return rows.size();
    }
    return -1;
}
