// SPDX-License-Identifier: GPL-3.0-or-later
//
// Live benchmark visualisation: stage row, wavy progress, quality metrics,
// concentric ping/jitter rings and one speed chart beside them.

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import "GaugeMath.js" as GaugeMath

Item {
    id: root

    property bool running: false
    property string phase: ""
    property string stageText: ""
    property string targetId: ""
    property int runSeq: 0
    property string targetName: ""
    property int targetIndex: 0
    property int targetTotal: 0
    property real pingMs: 0
    property real jitterMs: 0
    property real speedMbps: 0
    property bool hasSpeed: false
    property real progress: 0

    // Ring state
    property var _basePing: NaN
    property var _baseJitter: NaN
    property bool _pingSeen: false
    property bool _jitterSeen: false
    property real _pingTarget: 0
    property real _jitterTarget: 0
    property real _pingShown: 0
    property real _jitterShown: 0
    property real _pingArc: 0
    property real _jitterArc: 0
    property int _pingCap: 5
    property int _jitterCap: 2
    property real _pingCapDisp: 5
    property real _jitterCapDisp: 2
    property real _pingLastChange: -9
    property real _jitterLastChange: -9
    property real _ringLastT: 0
    property string _chartPhase: "download"
    property string _ringResetKey: ""

    readonly property string ringResetKey: String(root.runSeq) + ":" + root.targetId
    readonly property string chartResetKey: String(root.runSeq) + ":" + root.targetId + ":" + root._chartPhase
    readonly property var paletteParts: [
        Colours.parts(Colours.colours.primary),
        Colours.parts(Colours.colours.success),
        Colours.parts(Colours.colours.tertiary),
        Colours.parts(Colours.colours.error)
    ]
    readonly property var limits: GaugeMath.thresholds(root._basePing, root._baseJitter)
    readonly property color pingColor: {
        let c = GaugeMath.qualityColor(root._pingSeen ? root._pingShown : NaN,
                                       root.limits.ping, root.paletteParts);
        return Qt.rgba(c[0], c[1], c[2], 1);
    }
    readonly property color jitterColor: {
        let c = GaugeMath.qualityColor(root._jitterSeen ? root._jitterShown : NaN,
                                       root.limits.jitter, root.paletteParts);
        return Qt.rgba(c[0], c[1], c[2], 1);
    }
    readonly property int pingQuality: root._pingSeen
        ? GaugeMath.qualIndex(root._pingShown, root.limits.ping) : -1
    readonly property int jitterQuality: root._jitterSeen
        ? GaugeMath.qualIndex(root._jitterShown, root.limits.jitter) : -1
    readonly property var qualityKeys: ["Отлично", "Хорошо", "Так себе", "Плохо"]
    readonly property string phaseLabel: {
        if (root.phase === "prepare") return I18n.t("Подготовка");
        if (root.phase === "ping") return I18n.t("Пинг");
        if (root.phase === "download") return I18n.t("Скачивание");
        if (root.phase === "upload") return I18n.t("Отдача");
        if (root.phase === "connect") return I18n.t("Подключение");
        return "";
    }
    readonly property string shownStage: root.stageText !== "" ? root.stageText : root.phaseLabel
    readonly property string liveRawText: {
        if (root.phase === "ping" && root.pingMs > 0)
            return GaugeMath.formatNumber(root.pingMs, 1) + " " + I18n.t("мс");
        if ((root.phase === "download" || root.phase === "upload") && root.hasSpeed)
            return GaugeMath.formatNumber(root.speedMbps, 1) + " " + I18n.t("Мбит/с");
        return "\u2026";
    }
    readonly property real ringSize: Tokens.font.title.large.pointSize * 7

    implicitHeight: layout.implicitHeight

    function resetRings() {
        root._basePing = NaN;
        root._baseJitter = NaN;
        root._pingSeen = false;
        root._jitterSeen = false;
        root._pingTarget = 0;
        root._jitterTarget = 0;
        root._pingShown = 0;
        root._jitterShown = 0;
        root._pingArc = 0;
        root._jitterArc = 0;
        root._pingCap = 5;
        root._jitterCap = 2;
        root._pingCapDisp = 5;
        root._jitterCapDisp = 2;
        root._pingLastChange = -9;
        root._jitterLastChange = -9;
        root._ringLastT = 0;
    }

    function ringTick() {
        let now = Date.now() / 1000;
        let dt = root._ringLastT > 0 ? GaugeMath.clamp(now - root._ringLastT, 0, 0.1) : 0;
        root._ringLastT = now;
        let k = 1 - Math.exp(-2.2 * dt * 4);
        let rk = 1 - Math.exp(-dt / 0.55);
        let fk = 1 - Math.exp(-dt / 0.30);

        if (GaugeMath.valid(root.pingMs) && root.pingMs > 0) {
            root._pingSeen = true;
            root._basePing = isFinite(root._basePing) ? Math.min(root._basePing, root.pingMs) : root.pingMs;
            root._pingTarget = root.pingMs;
            let ps = GaugeMath.pickStep(root.pingMs, root._pingCap, now,
                                        root._pingLastChange, GaugeMath.PING_LADDER);
            root._pingCap = ps.cap;
            root._pingLastChange = ps.at;
        }
        if (GaugeMath.valid(root.jitterMs) && root.jitterMs > 0) {
            root._jitterSeen = true;
            root._baseJitter = isFinite(root._baseJitter)
                ? Math.min(root._baseJitter, root.jitterMs) : root.jitterMs;
            root._jitterTarget = root.jitterMs;
            let js = GaugeMath.pickStep(root.jitterMs, root._jitterCap, now,
                                        root._jitterLastChange, GaugeMath.JITTER_LADDER);
            root._jitterCap = js.cap;
            root._jitterLastChange = js.at;
        }

        if (root._pingSeen) {
            root._pingShown += (root._pingTarget - root._pingShown) * k;
            root._pingCapDisp += (root._pingCap - root._pingCapDisp) * fk;
            let pf = GaugeMath.clamp(root._pingShown / Math.max(1, root._pingCapDisp), 0, 1);
            root._pingArc += (pf - root._pingArc) * rk;
        }
        if (root._jitterSeen) {
            root._jitterShown += (root._jitterTarget - root._jitterShown) * k;
            root._jitterCapDisp += (root._jitterCap - root._jitterCapDisp) * fk;
            let jf = GaugeMath.clamp(root._jitterShown / Math.max(0.5, root._jitterCapDisp), 0, 1);
            root._jitterArc += (jf - root._jitterArc) * rk;
        }
    }

    onRingResetKeyChanged: root.resetRings()
    onPhaseChanged: {
        if (root.phase === "download" || root.phase === "upload")
            root._chartPhase = root.phase;
    }
    onTargetIdChanged: root._chartPhase = "download"
    Component.onCompleted: root.resetRings()

    ColumnLayout {
        id: layout
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: Tokens.spacing.medium

        Text {
            Layout.fillWidth: true
            text: "[" + root.targetIndex + "/" + root.targetTotal + "] "
                  + root.targetName + " \u2014 " + root.shownStage
            color: Colours.colours.onSurface
            font: Tokens.font.title.small
            wrapMode: Text.Wrap
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.medium

            GaugeProgress {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                progress: root.progress
                active: root.running && root.phase !== "connect"
            }

            Text {
                text: root.liveRawText
                color: Colours.colours.primary
                font.family: Tokens.font.title.large.family
                font.pointSize: Tokens.font.title.large.pointSize
                font.weight: Tokens.font.title.large.weight
                font.features: ({ "tnum": 1 })
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.large

            GaugeMetric {
                Layout.fillWidth: true
                label: I18n.t("Пинг, внешнее кольцо")
                valueText: root._pingSeen
                    ? GaugeMath.formatNumber(root._pingShown, 1) : "\u2014"
                unit: I18n.t("мс")
                qualityIndex: root.pingQuality
                qualityText: root.pingQuality >= 0
                    ? I18n.t(root.qualityKeys[root.pingQuality]) : ""
                accentColor: root.pingColor
                ceilingText: I18n.tf("Шкала до %1 мс", root._pingCap)
            }

            GaugeMetric {
                Layout.fillWidth: true
                label: I18n.t("Джиттер, внутреннее кольцо")
                valueText: root._jitterSeen
                    ? GaugeMath.formatNumber(root._jitterShown, 2) : "\u2014"
                unit: I18n.t("мс")
                qualityIndex: root.jitterQuality
                qualityText: root.jitterQuality >= 0
                    ? I18n.t(root.qualityKeys[root.jitterQuality]) : ""
                accentColor: root.jitterColor
                ceilingText: I18n.tf("Шкала до %1 мс", root._jitterCap)
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.large

            Item {
                Layout.preferredWidth: root.ringSize
                Layout.preferredHeight: root.ringSize
                Layout.alignment: Qt.AlignTop

                GaugeRing {
                    anchors.fill: parent
                    fraction: root._pingArc
                    radiusRatio: 0.418
                    strokeRatio: 0.041
                    color: root.pingColor
                }

                GaugeRing {
                    anchors.fill: parent
                    fraction: root._jitterArc
                    radiusRatio: 0.309
                    strokeRatio: 0.032
                    color: root.jitterColor
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: Tokens.spacing.small

                GaugeChart {
                    id: chart
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.max(implicitHeight, root.ringSize)
                    speedMbps: root.speedMbps
                    hasSpeed: root.hasSpeed
                    resetKey: root.chartResetKey
                    active: root.running && root.visible
                    frozen: root.phase === "connect" || !root.running
                }

                Text {
                    Layout.fillWidth: true
                    text: I18n.tf("Шкала: 0 \u2014 %1 Мбит/с", chart.cap)
                    color: Colours.colours.onSurfaceVariant
                    font: Tokens.font.label.small
                }
            }
        }
    }

    Timer {
        interval: 16
        repeat: true
        running: root.visible && root.running
        onTriggered: root.ringTick()
    }
}
