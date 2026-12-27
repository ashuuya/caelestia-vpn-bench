// SPDX-License-Identifier: GPL-3.0-or-later
//
// Single live speed chart with a 60 fps refresh, adaptive ladder ceiling,
// double EMA smoothing and an MD3 Expressive dot grid.

import QtQuick
import Caelestia.Config
import "GaugeMath.js" as GaugeMath

Item {
    id: root

    property real speedMbps: 0
    property bool hasSpeed: false
    property string resetKey: ""
    property bool active: false
    property bool frozen: false
    property int cap: 100
    property bool hasData: false

    property var _hist: []
    property real _speedTarget: 0
    property real _speedDisp: 0
    property real _speedShown: 0
    property real _capDisp: 100
    property real _lastChange: -9
    property real _lastT: 0
    property real _headEndK: 0

    readonly property int pad: Tokens.spacing.large
    readonly property int rightPad: Tokens.spacing.extraLarge
    readonly property real lineWidth: Math.max(2, Tokens.spacing.extraSmall * 0.5)
    readonly property real headRadius: Tokens.spacing.extraSmall * 0.75
    readonly property real haloRadius: Tokens.spacing.extraLarge + Tokens.spacing.small

    implicitHeight: Math.max(Tokens.spacing.extraLarge * 6, Tokens.font.title.large.pointSize * 9)

    function reset() {
        root.cap = 100;
        root.hasData = false;
        root._hist = [];
        root._speedTarget = 0;
        root._speedDisp = 0;
        root._speedShown = 0;
        root._capDisp = 100;
        root._lastChange = -9;
        root._lastT = 0;
        root._headEndK = 0;
        chart.requestPaint();
    }

    function tick() {
        let now = Date.now() / 1000;
        let dt = root._lastT > 0 ? GaugeMath.clamp(now - root._lastT, 0, 0.1) : 0;
        root._lastT = now;
        if (!root.frozen) {
            if (root.hasSpeed && GaugeMath.valid(root.speedMbps)) {
                root._speedTarget = root.speedMbps;
                root.hasData = true;
                let step = GaugeMath.pickStep(root._speedTarget, root.cap, now,
                                              root._lastChange, GaugeMath.SPEED_LADDER);
                root.cap = step.cap;
                root._lastChange = step.at;
            }
            let sk = 1 - Math.exp(-dt / 0.25);
            let k = 1 - Math.exp(-8.8 * dt);
            let ck = 1 - Math.exp(-dt / 0.22);
            root._speedDisp += (root._speedTarget - root._speedDisp) * sk;
            root._speedShown += (root._speedDisp - root._speedShown) * k;
            root._capDisp += (root.cap - root._capDisp) * ck;
            if (root.hasSpeed && root._speedTarget > 0) {
                if (root._hist.length === 0)
                    root._hist.push({ t: now, v: 0 });
                root._hist.push({ t: now, v: root._speedShown });
                let cutoff = now - 22;
                let dropped = 0;
                while (dropped < root._hist.length - 2 && root._hist[dropped].t < cutoff)
                    ++dropped;
                if (dropped > 0)
                    root._hist = root._hist.slice(dropped);
            }
        }
        let ek = 1 - Math.exp(-dt / 0.18);
        root._headEndK += ((root.frozen ? 1 : 0) - root._headEndK) * ek;
        chart.requestPaint();
    }

    function traceCurve(ctx, pts, closeToBase, baseY) {
        if (pts.length === 0)
            return;
        ctx.beginPath();
        ctx.moveTo(pts[0].x, pts[0].y);
        if (pts.length === 1) {
            ctx.lineTo(pts[0].x, pts[0].y);
        } else if (pts.length === 2) {
            ctx.lineTo(pts[1].x, pts[1].y);
        } else {
            for (let i = 1; i < pts.length - 1; ++i) {
                let mx = (pts[i].x + pts[i + 1].x) / 2;
                let my = (pts[i].y + pts[i + 1].y) / 2;
                ctx.quadraticCurveTo(pts[i].x, pts[i].y, mx, my);
            }
            ctx.lineTo(pts[pts.length - 1].x, pts[pts.length - 1].y);
        }
        if (closeToBase) {
            ctx.lineTo(pts[pts.length - 1].x, baseY);
            ctx.lineTo(pts[0].x, baseY);
            ctx.closePath();
        }
    }

    function paintChart(ctx, w, h) {
        if (w <= 0 || h <= 0)
            return;
        ctx.clearRect(0, 0, w, h);

        let pad = root.pad;
        let plotRight = Math.max(pad + 1, w - pad);
        let baseY = h - pad;
        let topY = pad;
        let span = Math.max(1, baseY - topY);
        let limit = Math.max(1, root._capDisp);

        let hist = root._hist;
        let hasCurve = hist.length >= 2;
        let tEnd = hasCurve ? hist[hist.length - 1].t : 0;
        let tStart = hasCurve ? hist[0].t : 0;
        let age = hasCurve ? Math.max(0, tEnd - tStart) : 0;
        let tSpan = GaugeMath.clamp(age, 1.0, 20.0);
        let usable = Math.max(1, plotRight - pad);
        let workingHead = pad + usable * GaugeMath.clamp(age / 1.2, 0, 1);
        let headX = workingHead + (plotRight - workingHead) * root._headEndK;

        function yOf(v) {
            return baseY - span * GaugeMath.clamp(v / limit, 0, 1);
        }
        function xOf(t) {
            return headX - (headX - pad) * GaugeMath.clamp((tEnd - t) / tSpan, 0, 1);
        }

        let pts = [];
        if (hasCurve) {
            let stride = Math.max(1, Math.ceil(hist.length / 240));
            for (let i = 0; i < hist.length; i += stride)
                pts.push({ x: xOf(hist[i].t), y: yOf(hist[i].v) });
            let last = hist[hist.length - 1];
            if ((hist.length - 1) % stride !== 0)
                pts.push({ x: xOf(last.t), y: yOf(last.v) });
            if (pts.length === 1)
                pts.push({ x: xOf(last.t), y: yOf(last.v) });
        }

        // MD3 Expressive dot grid, brightness lifted near the live curve.
        let stepX = Math.max(1, Tokens.spacing.large);
        let stepY = Math.max(1, Tokens.spacing.medium);
        let dotR = Math.max(1, Tokens.spacing.extraSmall * 0.5);
        let nearD = Tokens.spacing.small;
        let midD = Tokens.spacing.large + Tokens.spacing.extraSmall;
        let colY = {};
        for (let p = 0; p < pts.length; ++p) {
            let col = Math.round((pts[p].x - pad) / stepX);
            colY[col] = pts[p].y;
        }
        for (let gy = topY; gy <= baseY + 0.5; gy += stepY) {
            for (let gx = pad; gx <= plotRight + 0.5; gx += stepX) {
                let alpha = 0.10;
                let c = Math.round((gx - pad) / stepX);
                if (colY[c] !== undefined) {
                    let d = Math.abs(gy - colY[c]);
                    if (d < nearD) alpha = 0.75;
                    else if (d < midD) alpha = 0.30;
                }
                ctx.fillStyle = Colours.css(Colours.colours.onSurface, alpha);
                ctx.beginPath();
                ctx.arc(gx, gy, dotR, 0, Math.PI * 2);
                ctx.fill();
            }
        }

        if (!hasCurve)
            return;

        // Area strictly under the curve.
        root.traceCurve(ctx, pts, true, baseY);
        ctx.fillStyle = Colours.css(Colours.colours.primary, 0.18);
        ctx.fill();

        // Curve line lightened from the accent.
        let lineColor = Qt.lighter(Colours.colours.primary, 1.35);
        root.traceCurve(ctx, pts, false, baseY);
        ctx.strokeStyle = Colours.css(lineColor, 1);
        ctx.lineWidth = root.lineWidth;
        ctx.lineJoin = "round";
        ctx.lineCap = "round";
        ctx.stroke();

        // Live head and fading halo.
        let headPt = pts[pts.length - 1];
        let haloA = 0.30 * (1 - 0.75 * root._headEndK);
        if (haloA > 0.005) {
            let grad = ctx.createRadialGradient(headPt.x, headPt.y, 0,
                                                headPt.x, headPt.y, root.haloRadius);
            grad.addColorStop(0, Colours.css(Colours.colours.primary, haloA));
            grad.addColorStop(1, Colours.css(Colours.colours.primary, 0));
            ctx.fillStyle = grad;
            ctx.beginPath();
            ctx.arc(headPt.x, headPt.y, root.haloRadius, 0, Math.PI * 2);
            ctx.fill();
        }
        ctx.fillStyle = Colours.css(lineColor, 1);
        ctx.beginPath();
        ctx.arc(headPt.x, headPt.y, root.headRadius, 0, Math.PI * 2);
        ctx.fill();
    }

    onResetKeyChanged: root.reset()
    onFrozenChanged: root._lastT = 0
    Component.onCompleted: root.reset()

    Canvas {
        id: chart
        anchors.fill: parent
        renderTarget: Canvas.Image
        onPaint: root.paintChart(getContext("2d"), width, height)
    }

    Timer {
        interval: 16
        repeat: true
        running: root.visible && root.active
                 && (!root.frozen || root._headEndK < 0.995)
        onTriggered: root.tick()
    }
}
