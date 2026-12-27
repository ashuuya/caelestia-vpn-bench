// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#include <QAtomicInt>
#include <QJsonArray>
#include <QJsonObject>
#include <QList>
#include <QMetaType>
#include <QObject>
#include <QString>
#include <QStringList>

namespace Bench {

#ifndef PROJECT_VERSION
#error "PROJECT_VERSION must be defined by the build"
#endif

inline constexpr const char *kDirectId = "direct";
inline constexpr const char *kVersion = PROJECT_VERSION;

struct Target {
    QString id;
    QString displayName;
    QString protocol;
    bool isDirect = false;
    bool isP2p = false;
    bool hasSelective = true;
    bool hasFull = true;
    QStringList upFull;
    QStringList upSelective;
    QStringList down;
    QJsonObject toJson() const;
};

struct Snapshot {
    QString activeIface; // empty = off
    QString activeMode;  // selective | full | off
    bool shellEnabled = false;
    QString shellSelected;
    QString uplinkIface;
    QJsonObject toJson() const;
    QString humanSummary(const QList<Target> &targets) const;
};

struct Settings {
    QString scorePreset = QStringLiteral("balanced");
    QString targetMode = QStringLiteral("selective");
    bool autoApplyBest = false;
    bool gaugeExpanded = true;
    QString directMode = QStringLiteral("yandex_ru");
    QString durationMode = QStringLiteral("standard");
    QString lang = QStringLiteral("ru");
    QStringList disabledTargets;
    QJsonObject toJson() const;
    static Settings fromJson(const QJsonObject &obj);
    static Settings load();
    void save() const;
};

QString configDir();
QString stateDir();
QString runtimeDir();
QString shellJsonPath();
void clearLastReport();
QJsonArray loadLastReport(QString *preset = nullptr);
void saveLastReport(const QJsonArray &results, const QString &preset);
QList<Target> discoverTargets();
Snapshot captureSnapshot();
QJsonObject scoreResults(const QJsonArray &results, const QString &preset);
void applyBest(const QJsonObject &best, const QList<Target> &targets,
               const QString &mode);
void applyTarget(const QString &targetId, const QList<Target> &targets, const QString &mode);

class Engine : public QObject {
    Q_OBJECT
public:
    explicit Engine(QObject *parent = nullptr);
    ~Engine() override;

    // Starts an asynchronous run; a second call while busy is rejected.
    void run(const QList<Target> &allTargets, const QStringList &selectedIds,
             const Settings &settings, const QJsonArray &existingResults,
             const QString &trigger);
    void requestCancel();
    bool isBusy() const;

signals:
    void progress(int index, int total, const QString &targetId, const QString &phase,
                  const QString &text, double value, double fraction);
    void targetDone(const QJsonObject &result);
    void finished(const QJsonObject &outcome);
    void failed(const QString &error);

private:
    struct Worker;
    Worker *m_worker = nullptr;
    QAtomicInt m_cancel;
    QAtomicInt m_busy;
};

} // namespace Bench

Q_DECLARE_METATYPE(Bench::Target)
