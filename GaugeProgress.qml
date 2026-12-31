// SPDX-License-Identifier: GPL-3.0-or-later
//
// MD3 Expressive progress line: linear bar that morphs into a travelling
// wave while a benchmark phase is active and settles back to linear.

import QtQuick
import Caelestia.Config
import Caelestia.Components

Item {
    id: root

    property real progress: 0
    property bool active: false

    readonly property real barHeight: Math.max(2, Math.round(Tokens.spacing.small * 0.75))
    readonly property real clamped: Math.min(Math.max(isFinite(progress) ? progress : 0, 0), 1)

    implicitHeight: Math.round(Tokens.spacing.large)

    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        height: root.barHeight
        radius: Tokens.rounding.full
        color: Colours.alpha(Colours.colours.onSurface, 0.10)
    }

    Item {
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        width: root.width * root.clamped
        height: root.height
        clip: true

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: root.width
            height: root.barHeight
            radius: Tokens.rounding.full
            color: Colours.colours.primary
        }

        WavyLine {
            id: wave

            anchors.verticalCenter: parent.verticalCenter
            width: root.width
            height: root.height
            lineWidth: root.barHeight
            amplitudeMultiplier: root.active ? 0.5 : 0
            frequency: 6
            startX: 0
            fullLength: root.width
            color: Colours.colours.primary
            opacity: root.width > 0 ? 1 : 0
            waveProgress: 0

            Behavior on amplitudeMultiplier {
                NumberAnimation {
                    duration: Tokens.anim.durations.expressiveDefaultEffects
                    easing: Tokens.anim.expressiveDefaultEffects
                }
            }

            NumberAnimation on waveProgress {
                from: 0
                to: 1
                duration: Tokens.anim.durations.extraLarge
                loops: Animation.Infinite
                running: root.active || wave.amplitudeMultiplier > 0.01
            }
        }
    }
}
