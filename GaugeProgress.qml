// SPDX-License-Identifier: GPL-3.0-or-later
//
// MD3 Expressive progress line: one WavyLine draws both the straight fill and
// the travelling wave; only its amplitude morphs.

import QtQuick
import Caelestia.Config
import Caelestia.Components

Item {
    id: root

    property real progress: 0
    property bool active: false
    property real waveAmount: 0

    readonly property real barHeight: Math.max(2, Math.round(Tokens.spacing.small * 0.75))
    readonly property real clamped: Math.min(Math.max(isFinite(progress) ? progress : 0, 0), 1)
    readonly property real waveAmplitude: 0.5
    // Behavioural timing specified for the gauge, not a design token.
    readonly property int morphDuration: 5000

    property real _rate: 0
    property real _lastP: 0
    property real _lastAt: 0
    property bool _settling: false

    implicitHeight: Math.round(Tokens.spacing.large)

    function beginRun() {
        riseAnim.stop();
        settleAnim.stop();
        root._settling = false;
        root.waveAmount = 0;
        root._rate = 0;
        root._lastP = root.clamped;
        root._lastAt = Date.now();
        riseAnim.restart();
    }

    function settle() {
        if (root._settling)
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
        if (!root.active || root._settling)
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

    Component.onCompleted: {
        if (root.active)
            root.beginRun();
    }

    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        height: root.barHeight
        radius: Tokens.rounding.full
        color: Colours.alpha(Colours.colours.onSurface, 0.10)
    }

    WavyLine {
        id: wave

        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        width: root.width
        height: root.height
        lineWidth: root.barHeight
        amplitudeMultiplier: root.waveAmount
        frequency: 6
        startX: 0
        fullLength: root.width
        value: root.clamped
        color: Colours.colours.primary
        opacity: root.width > 0 ? 1 : 0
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
        property: "waveAmount"
        to: root.waveAmplitude
        duration: root.morphDuration
        easing: Tokens.anim.standardDecel
    }

    NumberAnimation {
        id: settleAnim
        target: root
        property: "waveAmount"
        to: 0
        duration: root.morphDuration
        easing: Tokens.anim.standardAccel
    }

    Timer {
        interval: 250
        repeat: true
        running: root.active
        onTriggered: root.checkEnd()
    }
}
