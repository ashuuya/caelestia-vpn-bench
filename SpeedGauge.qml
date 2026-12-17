// SPDX-License-Identifier: GPL-3.0-or-later
//
// Live gauge: ping/jitter arcs (300°) and a speed chart with the ladder
// 100 → 250 → 500 → 800 → 1000 → 1600 → 2000 → 2500 Mbps. Palette-driven.

import QtQuick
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
    property bool _dirty: false
    property int _hudFrames: 0
    property real _lastFrameAt: 0
    property real _worstFrameMs: 0

    implicitHeight: Math.round(Tokens.font.body.medium.pointSize * 15.5)
    implicitWidth: Tokens.font.body.medium.pointSize * 30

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
            canvas.requestPaint();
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
    onProgressChanged: root.schedulePaint()
    onPhaseChanged: root.schedulePaint()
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

    function ring(ctx, cx, cy, r, fraction, color, valueText, label) {
        const c = Colours.colours;
        const start = Math.PI * 5 / 6;
        const sweep = Math.PI * 5 / 3;
        const f = Math.max(0, Math.min(1, fraction));
        ctx.lineCap = "round";
        // Track.
        ctx.beginPath();
        ctx.arc(cx, cy, r, start, start + sweep, false);
        ctx.strokeStyle = css(c.surfaceContainerHighest, 1);
        ctx.lineWidth = Math.max(4, r * 0.12);
        ctx.stroke();
        // Glow layers.
        const end = start + sweep * f;
        if (f > 0.001) {
            for (const layer of [[0.16, 0.28], [0.25, 0.17], [1.0, 0.09]]) {
                ctx.beginPath();
                ctx.arc(cx, cy, r, start, end, false);
                ctx.strokeStyle = css(color, layer[0]);
                ctx.lineWidth = Math.max(5, r * layer[1]);
                ctx.stroke();
            }
            ctx.beginPath();
            ctx.arc(cx, cy, r, start, end, false);
            ctx.strokeStyle = css(color, 1);
            ctx.lineWidth = Math.max(2, r * 0.09);
            ctx.stroke();
        }
        // Knob.
        const kx = cx + Math.cos(end) * r;
        const ky = cy + Math.sin(end) * r;
        ctx.beginPath();
        ctx.arc(kx, ky, Math.max(2, r * 0.09), 0, Math.PI * 2);
        ctx.fillStyle = css(color, 1);
        ctx.fill();

        ctx.textAlign = "center";
        ctx.textBaseline = "middle";
        ctx.fillStyle = css(c.onSurface, 1);
        ctx.font = `600 ${Math.round(r * 0.42)}px sans-serif`;
        ctx.fillText(valueText, cx, cy - r * 0.05);
        ctx.fillStyle = css(c.onSurfaceVariant, 0.85);
        ctx.font = `${Math.round(r * 0.2)}px sans-serif`;
        ctx.fillText(I18n.t("мс"), cx, cy + r * 0.22);
        ctx.fillText(label, cx, cy + r + Math.max(10, r * 0.34));
    }

    function mapY(value, top, chartH, maxV) {
        const v = Math.max(1, Number(value || 0));
        const n = Math.min(1, Math.log(v) / Math.log(maxV));
        return top + chartH * (1 - n);
    }

    Canvas {
        id: canvas

        anchors.fill: parent
        antialiasing: true

        onPaint: {
            const ctx = canvas.getContext("2d");
            ctx.clearRect(0, 0, canvas.width, canvas.height);
            const c = Colours.colours;
            if (!c || !c.primary || canvas.width < 50 || canvas.height < 50)
                return;
            const W = canvas.width;
            const H = canvas.height;
            const pad = Math.max(8, Math.min(Tokens.padding.medium, W * 0.025));
            const narrow = W < Tokens.font.body.medium.pointSize * 42;
            const ringR = Math.max(24, Math.min(H * 0.2, W * 0.075));
            const cx1 = pad + ringR + ringR * 0.25;
            const cx2 = cx1 + ringR * 2 + Math.max(10, pad * 2);
            const cy = pad + ringR * 1.05;

            root.ring(ctx, cx1, cy, ringR, root.ladderFraction(root.pingMs, root.pingLadder),
                      c.primary, root.pingMs > 0 ? Math.round(root.pingMs).toString() : "—", I18n.t("Пинг"));
            root.ring(ctx, cx2, cy, ringR, root.ladderFraction(root.jitterMs, root.jitterLadder),
                      c.tertiary, root.jitterMs > 0 ? Math.round(root.jitterMs * 10) / 10 + "" : "—", I18n.t("Джиттер"));

            const chartX = narrow ? pad : cx2 + ringR + pad * 2;
            const chartTop = narrow ? cy + ringR * 2.2 + pad * 2 : pad;
            const chartW = Math.max(80, W - chartX - pad);
            const chartH = narrow ? Math.max(70, H - chartTop - pad * 1.3) : Math.max(70, H - pad * 2.6);

            // Speed readout.
            ctx.textBaseline = "middle";
            ctx.textAlign = "left";
            ctx.fillStyle = css(c.onSurfaceVariant, 0.9);
            ctx.font = `${Math.max(9, Math.round(Math.min(W, H) * 0.032))}px sans-serif`;
            ctx.fillText(I18n.t("Загрузка") + " / " + I18n.t("Отдача"), chartX, chartTop + 2);

            ctx.fillStyle = css(c.primary, 1);
            ctx.font = `600 ${Math.max(16, Math.round(H * 0.12))}px sans-serif`;
            const dlText = root.downloadMbps > 0 ? root.downloadMbps.toFixed(1) : "—";
            ctx.fillText(dlText, chartX, chartTop + Math.max(18, H * 0.13));
            const dlW = ctx.measureText(dlText).width;
            ctx.fillStyle = css(c.primary, 0.85);
            ctx.font = `${Math.max(10, Math.round(H * 0.055))}px sans-serif`;
            ctx.fillText(I18n.t("Мбит/с"), chartX + dlW + pad * 0.45, chartTop + Math.max(18, H * 0.13) + H * 0.025);

            const upX = chartX + Math.min(chartW * 0.52, Math.max(110, W * 0.18));
            ctx.fillStyle = css(c.tertiary, 1);
            ctx.font = `600 ${Math.max(16, Math.round(H * 0.12))}px sans-serif`;
            const ulText = root.uploadMbps > 0 ? root.uploadMbps.toFixed(1) : "—";
            ctx.fillText(ulText, upX, chartTop + Math.max(18, H * 0.13));
            const ulW = ctx.measureText(ulText).width;
            ctx.fillStyle = css(c.tertiary, 0.85);
            ctx.font = `${Math.max(10, Math.round(H * 0.055))}px sans-serif`;
            ctx.fillText(I18n.t("Мбит/с"), upX + ulW + pad * 0.45, chartTop + Math.max(18, H * 0.13) + H * 0.025);

            // Chart area with star grid.
            const gTop = chartTop + Math.max(40, H * 0.22);
            const gBottom = Math.max(gTop + 40, H - pad * 1.4);
            const gH = gBottom - gTop;
            const maxV = 2600;
            ctx.font = `${Math.max(8, Math.round(H * 0.036))}px sans-serif`;
            ctx.textAlign = "right";

            // Horizontal ladder lines.
            for (const val of root.ladder) {
                const y = root.mapY(val, gTop, gH, maxV);
                ctx.beginPath();
                ctx.setLineDash([2, 4]);
                ctx.lineWidth = 1;
                ctx.strokeStyle = css(c.onSurfaceVariant, 0.20);
                ctx.moveTo(chartX, y);
                ctx.lineTo(chartX + chartW, y);
                ctx.stroke();
                ctx.setLineDash([]);
                ctx.fillStyle = css(c.onSurfaceVariant, 0.62);
                ctx.fillText(String(val), chartX - pad * 0.4, y);
                // Small star marker on the left edge of the chart.
                const sx = chartX - pad * 0.12;
                ctx.beginPath();
                ctx.arc(sx, y, 1.6, 0, Math.PI * 2);
                ctx.fillStyle = css(c.outline, 0.65);
                ctx.fill();
            }
            // Vertical grid lines.
            for (let i = 0; i <= 4; ++i) {
                const x = chartX + chartW * i / 4;
                ctx.beginPath();
                ctx.setLineDash([2, 5]);
                ctx.strokeStyle = css(c.onSurfaceVariant, 0.12);
                ctx.moveTo(x, gTop);
                ctx.lineTo(x, gBottom);
                ctx.stroke();
                ctx.setLineDash([]);
            }

            const allHist = root.history || [];
            const nowMs = Date.now();
            const hist = root.active
                ? allHist.filter(h => h.t === undefined || nowMs - h.t <= 20000)
                : allHist;
            const down = hist.filter(h => h.kind === "down").map(h => Number(h.mbps || 0));
            const up = hist.filter(h => h.kind === "up").map(h => Number(h.mbps || 0));

            function plot(points, color, kind) {
                if (!points || points.length === 0)
                    return;
                const maxPts = Math.max(2, points.length);
                const coords = [];
                for (let i = 0; i < points.length; ++i) {
                    const x = chartX + chartW * (i / Math.max(1, maxPts - 1));
                    const y = root.mapY(points[i], gTop, gH, maxV);
                    coords.push([x, y]);
                }
                // Soft area under the line.
                ctx.beginPath();
                ctx.moveTo(coords[0][0], gBottom);
                for (const p of coords)
                    ctx.lineTo(p[0], p[1]);
                ctx.lineTo(coords[coords.length - 1][0], gBottom);
                ctx.closePath();
                ctx.fillStyle = root.css(color, 0.10);
                ctx.fill();

                ctx.beginPath();
                for (let i = 0; i < coords.length; ++i) {
                    if (i === 0)
                        ctx.moveTo(coords[i][0], coords[i][1]);
                    else
                        ctx.lineTo(coords[i][0], coords[i][1]);
                }
                ctx.strokeStyle = root.css(color, 0.95);
                ctx.lineWidth = 2;
                ctx.lineJoin = "round";
                ctx.stroke();

                // Current point with glow.
                const last = coords[coords.length - 1];
                ctx.beginPath();
                ctx.arc(last[0], last[1], 6, 0, Math.PI * 2);
                ctx.fillStyle = root.css(color, 0.18);
                ctx.fill();
                ctx.beginPath();
                ctx.arc(last[0], last[1], 2.8, 0, Math.PI * 2);
                ctx.fillStyle = root.css(color, 1);
                ctx.fill();
            }

            plot(down, c.primary, "down");
            plot(up, c.tertiary, "up");

            if (down.length === 0 && up.length === 0) {
                ctx.textAlign = "center";
                ctx.fillStyle = css(c.onSurfaceVariant, 0.7);
                ctx.font = `${Math.max(10, Math.round(H * 0.052))}px sans-serif`;
                ctx.fillText(I18n.t(root.active ? "Ожидание" : "Нет данных"), chartX + chartW / 2, gTop + gH / 2);
            }

            // Progress line.
            ctx.beginPath();
            ctx.strokeStyle = css(c.primary, 0.35);
            ctx.lineWidth = 3;
            ctx.lineCap = "round";
            ctx.moveTo(pad, H - pad * 0.45);
            ctx.lineTo(W - pad, H - pad * 0.45);
            ctx.stroke();
            if (root.progress > 0) {
                ctx.beginPath();
                ctx.strokeStyle = css(root.finished ? c.tertiary : c.primary, 1);
                ctx.lineWidth = 3;
                ctx.lineCap = "round";
                ctx.moveTo(pad, H - pad * 0.45);
                ctx.lineTo(pad + (W - pad * 2) * Math.max(0, Math.min(1, root.progress)), H - pad * 0.45);
                ctx.stroke();
            }
        }
    }
}
