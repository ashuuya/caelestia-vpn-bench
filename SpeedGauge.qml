// SPDX-License-Identifier: GPL-3.0-or-later
//
// Live gauge: ping/jitter ring meters, current speed readouts and a separate
// speed chart per phase, each on its own ladder-based scale and grid.

import QtQuick
import QtQuick.Layouts
import Quickshell
import Caelestia.Config

Item {
    id: root

    property real downloadMbps: 0
    property real uploadMbps: 0
    property real pingMs: 0
    property real jitterMs: 0
    property bool active: false
    property bool finished: false
    property real progress: 0
    property string phase: ""
    property string targetId: ""
    property var history: []
    property var paletteRev: Colours.colours
    property string langRev: I18n.language

    readonly property var ladder: [100, 250, 500, 800, 1000, 1600, 2000, 2500]
    readonly property var pingLadder: [1, 2, 5, 10, 25, 50, 100, 200, 400]
    readonly property var jitterLadder: [0.5, 1, 2, 5, 10, 25, 50, 100]
    readonly property int fpsCap: {
        const v = Number(Quickshell.env("VPN_BENCH_FPS") || "30");
        return isFinite(v) ? Math.max(10, Math.min(120, Math.round(v))) : 30;
    }
    readonly property string hudPath: Quickshell.env("VPN_BENCH_HUD") || ""
    readonly property bool narrow: width < Math.round(Tokens.font.body.medium.pointSize * 50)
    readonly property int ringSize: Math.max(84, Math.round(Tokens.font.body.medium.pointSize * 9.5))
    readonly property int chartHeight: Math.max(84, Math.round(Tokens.font.body.medium.pointSize * 8.5))
    property bool _dirty: false
    property int _hudFrames: 0
    property real _lastFrameAt: 0
    property real _worstFrameMs: 0

    implicitWidth: Math.round(Tokens.font.body.medium.pointSize * 32)
    implicitHeight: Math.max(1, content.implicitHeight)

    function schedulePaint() {
        root._dirty = true;
        if (!frameTimer.running)
            frameTimer.start();
    }

    function ladderFraction(value, steps) {
        const n = Number(value || 0);
        if (!(n > 0) || !steps || steps.length === 0)
            return 0;
        let ceiling = steps[steps.length - 1];
        for (const step of steps) {
            if (n <= step) {
                ceiling = step;
                break;
            }
        }
        return Math.max(0, Math.min(1, n / ceiling));
    }

    function ladderCeiling(value, steps) {
        const v = Number(value || 0);
        for (const step of steps) {
            if (v <= step)
                return step;
        }
        let cap = steps[steps.length - 1] || 1;
        while (cap < v)
            cap *= 2;
        return cap;
    }

    Timer {
        id: frameTimer
        interval: Math.max(1, Math.floor(1000 / root.fpsCap))
        repeat: false
        onTriggered: {
            root._dirty = false;
            if (root.active) {
                const now = Date.now();
                if (root._lastFrameAt > 0)
                    root._worstFrameMs = Math.max(root._worstFrameMs, now - root._lastFrameAt);
                root._lastFrameAt = now;
                root._hudFrames++;
            }
            pingRing.requestPaint();
            jitterRing.requestPaint();
            downChart.requestPaint();
            upChart.requestPaint();
        }
    }

    Timer {
        id: hudTimer
        interval: 2000
        repeat: true
        running: root.hudPath !== "" && (root.active || root.finished)
        onTriggered: {
            if (root.hudPath === "")
                return;
            const fps = root._hudFrames / 2;
            const worst = root._worstFrameMs;
            const line = `${fps.toFixed(0)} fps, худший кадр ${worst.toFixed(1)} мс`;
            root._hudFrames = 0;
            root._worstFrameMs = 0;
            root._lastFrameAt = 0;
            Quickshell.execDetached(["sh", "-c", "printf '%s\\n' \"$1\" >> \"$2\"", "hud", line, root.hudPath]);
        }
    }

    onDownloadMbpsChanged: root.schedulePaint()
    onUploadMbpsChanged: root.schedulePaint()
    onPingMsChanged: root.schedulePaint()
    onJitterMsChanged: root.schedulePaint()
    onActiveChanged: root.schedulePaint()
    onFinishedChanged: root.schedulePaint()
    onTargetIdChanged: root.schedulePaint()
    onHistoryChanged: root.schedulePaint()
    onPaletteRevChanged: root.schedulePaint()
    onLangRevChanged: root.schedulePaint()
    onWidthChanged: root.schedulePaint()
    onHeightChanged: root.schedulePaint()

    function css(color, alpha) {
        return Colours.css(color, alpha);
    }

    function roundedRect(ctx, x, y, w, h, r) {
        const rr = Math.min(r, w / 2, h / 2);
        ctx.beginPath();
        ctx.moveTo(x + rr, y);
        ctx.lineTo(x + w - rr, y);
        ctx.quadraticCurveTo(x + w, y, x + w, y + rr);
        ctx.lineTo(x + w, y + h - rr);
        ctx.quadraticCurveTo(x + w, y + h, x + w - rr, y + h);
        ctx.lineTo(x + rr, y + h);
        ctx.quadraticCurveTo(x, y + h, x, y + h - rr);
        ctx.lineTo(x, y + rr);
        ctx.quadraticCurveTo(x, y, x + rr, y);
        ctx.closePath();
    }

    function tickText(value) {
        if (Math.abs(value - Math.round(value)) < 0.05)
            return String(Math.round(value));
        return String(Math.round(value * 10) / 10);
    }

    function paintRing(canvas, fraction, colourKey) {
        const ctx = canvas.getContext("2d");
        const w = canvas.width;
        const h = canvas.height;
        ctx.clearRect(0, 0, w, h);
        const c = Colours.colours;
        if (!c || !c.primary || w < 2 || h < 2)
            return;
        const colour = c[colourKey] || c.primary;
        const size = Math.min(w, h);
        const cx = w / 2;
        const cy = h / 2;
        const r = size * 0.36;
        const start = Math.PI * 5 / 6;
        const sweep = Math.PI * 5 / 3;
        const f = Math.max(0, Math.min(1, fraction));
        const trackW = Math.max(1, r * 0.14);
        ctx.lineCap = "round";
        ctx.beginPath();
        ctx.arc(cx, cy, r, start, start + sweep, false);
        ctx.strokeStyle = css(c.surfaceContainerHighest, 1);
        ctx.lineWidth = trackW;
        ctx.stroke();
        if (f > 0.001) {
            const end = start + sweep * f;
            ctx.beginPath();
            ctx.arc(cx, cy, r, start, end, false);
            ctx.strokeStyle = css(colour, 0.22);
            ctx.lineWidth = trackW * 2.2;
            ctx.stroke();
            ctx.beginPath();
            ctx.arc(cx, cy, r, start, end, false);
            ctx.strokeStyle = css(colour, 1);
            ctx.lineWidth = trackW;
            ctx.stroke();
            const kx = cx + Math.cos(end) * r;
            const ky = cy + Math.sin(end) * r;
            ctx.beginPath();
            ctx.arc(kx, ky, Math.max(1, trackW * 0.55), 0, Math.PI * 2);
            ctx.fillStyle = css(colour, 1);
            ctx.fill();
        }
    }

    function paintChart(canvas, kind, isActive) {
        const ctx = canvas.getContext("2d");
        const w = canvas.width;
        const h = canvas.height;
        ctx.clearRect(0, 0, w, h);
        const c = Colours.colours;
        if (!c || !c.primary || w < 2 || h < 2)
            return;
        const colour = kind === "down" ? c.primary : c.tertiary;
        const fs = Math.max(1, Tokens.font.label.small.pointSize) * 1.25;
        const radius = Math.min(Tokens.rounding.medium, w / 2, h / 2);
        root.roundedRect(ctx, 0, 0, w, h, radius);
        ctx.fillStyle = css(c.surfaceContainerHighest, 0.5);
        ctx.fill();

        const gx = Math.round(fs * 3.4);
        const gy = Math.round(fs * 1.2);
        const gw = Math.max(1, w - gx - Math.round(fs * 0.8));
        const gh = Math.max(1, h - gy - Math.round(fs * 1.1));

        const now = Date.now();
        const all = (root.history || []).filter(h => h.kind === kind
            && (root.targetId === "" || h.target === root.targetId));
        let endT = now;
        if (!isActive && all.length > 0) {
            const last = all[all.length - 1];
            if (last && last.t !== undefined)
                endT = Number(last.t);
        }
        const startT = endT - 20000;
        const pts = all.filter(p => p.t === undefined || Number(p.t) >= startT);
        let maxVal = 0;
        for (const p of pts)
            maxVal = Math.max(maxVal, Number(p.mbps || 0));
        const cap = root.ladderCeiling(maxVal, root.ladder);

        // Grid: four even rows and four even columns over the plot area.
        const grid = [];
        ctx.lineWidth = Math.max(1, fs * 0.09);
        for (let i = 0; i <= 4; ++i) {
            const v = cap * i / 4;
            const y = gy + gh * (1 - i / 4);
            ctx.beginPath();
            ctx.strokeStyle = css(c.onSurfaceVariant, i === 0 ? 0.30 : 0.16);
            ctx.moveTo(gx, y);
            ctx.lineTo(gx + gw, y);
            ctx.stroke();
            ctx.fillStyle = css(c.onSurfaceVariant, 0.72);
            ctx.font = `${Math.round(fs)}px sans-serif`;
            ctx.textAlign = "right";
            ctx.textBaseline = "middle";
            ctx.fillText(root.tickText(v), gx - fs * 0.45, y);
        }
        for (let i = 0; i <= 4; ++i) {
            const x = gx + gw * i / 4;
            ctx.beginPath();
            ctx.strokeStyle = css(c.onSurfaceVariant, i === 0 ? 0.30 : 0.12);
            ctx.moveTo(x, gy);
            ctx.lineTo(x, gy + gh);
            ctx.stroke();
        }

        const coords = [];
        for (let i = 0; i < pts.length; ++i) {
            const p = pts[i];
            const xf = p.t !== undefined
                ? (Number(p.t) - startT) / 20000
                : (pts.length > 1 ? i / (pts.length - 1) : 1);
            const x = gx + gw * Math.max(0, Math.min(1, xf));
            const y = gy + gh * (1 - Math.max(0, Math.min(1, Number(p.mbps || 0) / cap)));
            coords.push([x, y]);
        }

        if (coords.length > 0) {
            if (coords.length > 1) {
                ctx.beginPath();
                ctx.moveTo(coords[0][0], gy + gh);
                for (const p of coords)
                    ctx.lineTo(p[0], p[1]);
                ctx.lineTo(coords[coords.length - 1][0], gy + gh);
                ctx.closePath();
                ctx.fillStyle = root.css(colour, 0.10);
                ctx.fill();
            }
            ctx.beginPath();
            for (let i = 0; i < coords.length; ++i) {
                if (i === 0)
                    ctx.moveTo(coords[i][0], coords[i][1]);
                else
                    ctx.lineTo(coords[i][0], coords[i][1]);
            }
            ctx.strokeStyle = root.css(colour, 0.95);
            ctx.lineWidth = Math.max(1, fs * 0.22);
            ctx.lineJoin = "round";
            ctx.lineCap = "round";
            ctx.stroke();
            const last = coords[coords.length - 1];
            ctx.beginPath();
            ctx.arc(last[0], last[1], fs * 0.65, 0, Math.PI * 2);
            ctx.fillStyle = root.css(colour, 0.18);
            ctx.fill();
            ctx.beginPath();
            ctx.arc(last[0], last[1], fs * 0.32, 0, Math.PI * 2);
            ctx.fillStyle = root.css(colour, 1);
            ctx.fill();
        } else {
            ctx.fillStyle = root.css(c.onSurfaceVariant, 0.7);
            ctx.font = `${Math.round(fs * 1.1)}px sans-serif`;
            ctx.textAlign = "center";
            ctx.textBaseline = "middle";
            ctx.fillText(I18n.t(isActive ? "Ожидание" : "Нет данных"), gx + gw / 2, gy + gh / 2);
        }
    }

    ColumnLayout {
        id: content

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: Tokens.spacing.medium

        GridLayout {
            Layout.fillWidth: true
            columns: root.narrow ? 1 : 2
            columnSpacing: Tokens.spacing.large
            rowSpacing: Tokens.spacing.small

            RowLayout {
                Layout.alignment: root.narrow ? Qt.AlignLeft : Qt.AlignVCenter
                spacing: Tokens.spacing.medium

                ColumnLayout {
                    spacing: Tokens.spacing.extraSmall

                    Item {
                        Layout.alignment: Qt.AlignHCenter
                        implicitWidth: root.ringSize
                        implicitHeight: root.ringSize

                        Canvas {
                            id: pingRing

                            anchors.fill: parent
                            antialiasing: true
                            onPaint: root.paintRing(pingRing, root.ladderFraction(root.pingMs, root.pingLadder), "primary")
                        }

                        Column {
                            anchors.centerIn: parent
                            spacing: 0

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: root.pingMs > 0 ? Math.round(root.pingMs).toString() : "—"
                                color: Colours.colours.onSurface
                                font: Tokens.font.title.medium
                            }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: I18n.t("мс")
                                color: Colours.colours.onSurfaceVariant
                                font: Tokens.font.label.small
                            }
                        }
                    }

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: I18n.t("Пинг")
                        color: Colours.colours.onSurfaceVariant
                        font: Tokens.font.label.medium
                    }
                }

                ColumnLayout {
                    spacing: Tokens.spacing.extraSmall

                    Item {
                        Layout.alignment: Qt.AlignHCenter
                        implicitWidth: root.ringSize
                        implicitHeight: root.ringSize

                        Canvas {
                            id: jitterRing

                            anchors.fill: parent
                            antialiasing: true
                            onPaint: root.paintRing(jitterRing, root.ladderFraction(root.jitterMs, root.jitterLadder), "tertiary")
                        }

                        Column {
                            anchors.centerIn: parent
                            spacing: 0

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: root.jitterMs > 0 ? (Math.round(root.jitterMs * 10) / 10).toString() : "—"
                                color: Colours.colours.onSurface
                                font: Tokens.font.title.medium
                            }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: I18n.t("мс")
                                color: Colours.colours.onSurfaceVariant
                                font: Tokens.font.label.small
                            }
                        }
                    }

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: I18n.t("Джиттер")
                        color: Colours.colours.onSurfaceVariant
                        font: Tokens.font.label.medium
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: Tokens.spacing.large

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing.extraSmall

                    Text {
                        text: I18n.t("Загрузка")
                        color: Colours.colours.onSurfaceVariant
                        font: Tokens.font.label.medium
                    }

                    RowLayout {
                        spacing: Tokens.spacing.extraSmall

                        Text {
                            text: root.downloadMbps > 0 ? root.downloadMbps.toFixed(1) : "—"
                            color: Colours.colours.primary
                            font: Tokens.font.title.large
                        }

                        Text {
                            Layout.alignment: Qt.AlignBaseline
                            text: I18n.t("Мбит/с")
                            color: Colours.colours.primary
                            font: Tokens.font.label.medium
                        }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing.extraSmall

                    Text {
                        text: I18n.t("Отдача")
                        color: Colours.colours.onSurfaceVariant
                        font: Tokens.font.label.medium
                    }

                    RowLayout {
                        spacing: Tokens.spacing.extraSmall

                        Text {
                            text: root.uploadMbps > 0 ? root.uploadMbps.toFixed(1) : "—"
                            color: Colours.colours.tertiary
                            font: Tokens.font.title.large
                        }

                        Text {
                            Layout.alignment: Qt.AlignBaseline
                            text: I18n.t("Мбит/с")
                            color: Colours.colours.tertiary
                            font: Tokens.font.label.medium
                        }
                    }
                }
            }
        }

        GridLayout {
            Layout.fillWidth: true
            columns: root.narrow ? 1 : 2
            columnSpacing: Tokens.spacing.medium
            rowSpacing: Tokens.spacing.medium

            ColumnLayout {
                Layout.fillWidth: true
                spacing: Tokens.spacing.extraSmall

                RowLayout {
                    spacing: Tokens.spacing.small

                    Rectangle {
                        Layout.alignment: Qt.AlignVCenter
                        implicitWidth: Math.max(1, Math.round(Tokens.font.label.small.pointSize * 0.8))
                        implicitHeight: implicitWidth
                        radius: Tokens.rounding.full
                        color: Colours.colours.primary
                    }

                    Text {
                        text: I18n.t("Загрузка")
                        color: Colours.colours.onSurface
                        font: Tokens.font.label.medium
                    }
                }

                Canvas {
                    id: downChart

                    Layout.fillWidth: true
                    Layout.preferredHeight: root.chartHeight
                    antialiasing: true
                    onPaint: root.paintChart(downChart, "down", root.active)
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: Tokens.spacing.extraSmall

                RowLayout {
                    spacing: Tokens.spacing.small

                    Rectangle {
                        Layout.alignment: Qt.AlignVCenter
                        implicitWidth: Math.max(1, Math.round(Tokens.font.label.small.pointSize * 0.8))
                        implicitHeight: implicitWidth
                        radius: Tokens.rounding.full
                        color: Colours.colours.tertiary
                    }

                    Text {
                        text: I18n.t("Отдача")
                        color: Colours.colours.onSurface
                        font: Tokens.font.label.medium
                    }
                }

                Canvas {
                    id: upChart

                    Layout.fillWidth: true
                    Layout.preferredHeight: root.chartHeight
                    antialiasing: true
                    onPaint: root.paintChart(upChart, "up", root.active)
                }
            }
        }

        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: Math.max(1, Math.round(Tokens.spacing.extraSmall))

            Rectangle {
                anchors.fill: parent
                radius: Tokens.rounding.full
                color: Colours.colours.surfaceContainerHighest
            }

            Rectangle {
                visible: root.progress > 0
                width: parent.width * Math.max(0, Math.min(1, root.progress))
                height: parent.height
                radius: Tokens.rounding.full
                color: root.finished ? Colours.colours.tertiary : Colours.colours.primary
            }
        }
    }
}
