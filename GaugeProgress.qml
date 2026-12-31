// SPDX-License-Identifier: GPL-3.0-or-later
//
// MD3 Expressive progress line: one WavyLine draws both the straight fill and
// the travelling wave. Wave height follows speed (log scale), while the
// optional rise/settle envelope controls only the morph timing.

import QtQuick
import Caelestia.Config
import Caelestia.Components
import "GaugeMath.js" as GaugeMath

Item {
    id: root

    property real progress: 0
    property bool active: false
    property real speedMbps: 0
    property bool hasSpeed: false
    property bool fastMode: false
    property real _envelope: 0
    property real _speedShown: 0
    property real _lastSpeedT: 0
    property real shownWidth: width

    readonly property real speedAmount: GaugeMath.speedAmplitude(root._speedShown)
    readonly property real speedRate: GaugeMath.speedFrequency(root._speedShown)

    readonly property real barHeight: Math.max(2, Math.round(Tokens.spacing.small * 0.75))
    readonly property real clamped: Math.min(Math.max(isFinite(progress) ? progress : 0, 0), 1)
    readonly property real maxAmplitude: 0.5
    readonly property real waveExtent: root.barHeight * (1 + 2 * root.maxAmplitude)
    readonly property real waveAmount: (root.fastMode ? 1 : root._envelope) * root.speedAmount
    // Behavioural timing specified for the gauge, not a design token.
    readonly property int morphDuration: 5000

    property real _rate: 0
    property real _lastP: 0
    property real _lastAt: 0
    property bool _settling: false

    implicitHeight: Math.ceil(root.waveExtent)

    Behavior on shownWidth {
        NumberAnimation {
            duration: Tokens.anim.durations.expressiveDefaultEffects
            easing: Tokens.anim.expressiveDefaultEffects
        }
    }

    function beginRun() {
        riseAnim.stop();
        settleAnim.stop();
        root._settling = false;
        root._envelope = 0;
        root._speedShown = 0;
        root._lastSpeedT = 0;
        root._rate = 0;
        root._lastP = root.clamped;
        root._lastAt = Date.now();
        if (root.fastMode)
            root._envelope = 1;
        else
            riseAnim.restart();
    }

    function tickSpeed() {
        const now = Date.now() / 1000;
        const dt = root._lastSpeedT > 0 ? GaugeMath.clamp(now - root._lastSpeedT, 0, 0.1) : 0;
        root._lastSpeedT = now;
        if (dt <= 0)
            return;
        const target = root.hasSpeed && GaugeMath.valid(root.speedMbps) && root.speedMbps > 0
            ? root.speedMbps : 0;
        const k = 1 - Math.exp(-dt / 0.55);
        root._speedShown += (target - root._speedShown) * k;
        if (Math.abs(target - root._speedShown) < 0.02)
            root._speedShown = target;
    }

    function settle() {
        if (root.fastMode || root._settling)
            return;
        root._settling = true;
        riseAnim.stop();
        settleAnim.restart();
    }

    function checkEnd() {
        const now = Date.now();
        const dt = (now - root._lastAt) / 1000;
        if (dt < 0.25)
            return;
        const p = root.clamped;
        const rate = (p - root._lastP) / dt;
        if (rate > 0)
            root._rate = root._rate > 0 ? root._rate * 0.6 + rate * 0.4 : rate;
        root._lastP = p;
        root._lastAt = now;
        if (!root.active || root._settling || root.fastMode)
            return;
        const eta = root._rate > 0 ? (1 - p) / root._rate : Infinity;
        if (p >= 0.92 || (p > 0.5 && eta <= root.morphDuration / 1000))
            root.settle();
    }

    onActiveChanged: {
        if (active)
            root.beginRun();
        else
            root.settle();
    }

    onFastModeChanged: {
        riseAnim.stop();
        settleAnim.stop();
        root._settling = false;
        if (root.fastMode) {
            root._envelope = 1;
        } else if (root.active) {
            root.beginRun();
        } else {
            root._envelope = 0;
        }
    }

    Component.onCompleted: {
        if (root.active)
            root.beginRun();
    }

    WavyLine {
        id: wave

        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        width: root.shownWidth
        height: root.waveExtent
        lineWidth: root.barHeight
        amplitudeMultiplier: root.waveAmount
        frequency: root.speedRate
        startX: 0
        fullLength: root.shownWidth
        value: root.clamped
        color: Colours.colours.primary
        opacity: root.shownWidth > 0 ? 1 : 0
        waveProgress: 0

        NumberAnimation on waveProgress {
            from: 0
            to: 1
            duration: Tokens.anim.durations.extraLarge
            loops: Animation.Infinite
            running: root.waveAmount > 0.001
        }
    }

    NumberAnimation {
        id: riseAnim
        target: root
        property: "_envelope"
        to: 1
        duration: root.morphDuration
        easing: Tokens.anim.standardDecel
    }

    NumberAnimation {
        id: settleAnim
        target: root
        property: "_envelope"
        to: 0
        duration: root.morphDuration
        easing: Tokens.anim.standardAccel
    }

    Timer {
        interval: 16
        repeat: true
        running: root.visible
        onTriggered: root.tickSpeed()
    }

    Timer {
        interval: 250
        repeat: true
        running: root.active && !root.fastMode
        onTriggered: root.checkEnd()
    }
}
