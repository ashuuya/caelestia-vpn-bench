// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#include <QDate>
#include <QDateTime>
#include <QJsonArray>
#include <QJsonObject>
#include <QString>
#include <QStringList>

// SQLite v1 port of the original stats.py and statsview.py aggregations.
class Stats {
public:
    explicit Stats(const QString &path = {});

    QString path() const { return m_path; }
    bool ensureSchema();
    int schemaVersion();

    QJsonArray samplesBetween(int days, const QString &scope = QStringLiteral("all"),
                              const QStringList &targetIds = {});
    QJsonObject providerNamesMap(const QStringList &targetIds = {});
    QJsonArray leaderboard(int days, const QString &scope = QStringLiteral("all"),
                           const QStringList &targetIds = {});
    QJsonObject headToHead(const QString &aId, const QString &bId, int days,
                           const QString &scope = QStringLiteral("all"));
    QJsonObject providerProfile(const QString &targetId, int days,
                                const QString &scope = QStringLiteral("all"));
    QJsonObject yearMatrix(const QJsonArray &rows, const QDate &today);
    QJsonObject hoursMatrix(const QJsonArray &rows);
    QJsonObject computeKpis(const QJsonArray &rows, const QJsonArray &board,
                            const QDateTime &now);
    QJsonArray boardSorted(const QJsonArray &board, const QString &key);
    QJsonObject dayDetail(const QJsonArray &rows, const QString &day,
                          const QJsonObject &names = {});
    QJsonArray dayRuns(const QJsonArray &rows, const QString &day,
                       const QJsonObject &names = {});

    int recordRun(const QJsonArray &results, const QString &startedAt,
                  const QString &endedAt, const QString &appVersion,
                  const QString &thresholdMode, const QString &mode,
                  const QString &trigger, const QJsonValue &baseDirectPing,
                  const QJsonValue &baseDirectJitter);
    int clearHistory();
    QJsonArray lastRuns(int limit = 20);
    int runCount();
    int exportData(const QString &format, const QString &dest, int days,
                   const QString &scope, const QStringList &targetIds = {});

private:
    QString m_path;
};
