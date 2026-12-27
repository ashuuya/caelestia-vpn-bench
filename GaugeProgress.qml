// SPDX-License-Identifier: GPL-3.0-or-later
//
// MD3 Expressive wavy progress line for the whole benchmark run.

import QtQuick
import Caelestia.Config
import Caelestia.Components

Item {
    id: root

    property real progress: 0
    property bool active: false

    readonly property real barHeight: Math.max(2, Math.round(Tokens.spacing.small * 0.75))
    readonly property real clamped: Math.min(Math.max(isFinite(progress) ? progress : 0, 0), 1)

    implicitHeight: barHeight

    Rectangle {
        anchors.fill: parent
        radius: Tokens.rounding.full
        color: Colours.alpha(Colours.colours.onSurface, 0.10)
    }

    Item {
        width: root.width * root.clamped
        height: root.height
        clip: true

        Rectangle {
            width: root.width
            height: root.height
            radius: Tokens.rounding.full
            color: Colours.colours.primary
        }

        WavyLine {
            visible: root.active
            anchors.verticalCenter: parent.verticalCenter
            width: root.width
            height: Math.round(Tokens.spacing.large)
            lineWidth: root.barHeight
            amplitudeMultiplier: root.active ? 0.5 : 0
            frequency: 6
            startX: 0
            fullLength: root.width
            color: Colours.colours.primary
            opacity: root.width > 0 ? 0.35 : 0
            waveProgress: 0

            NumberAnimation on waveProgress {
                from: 0
                to: 1
                duration: Tokens.anim.durations.extraLarge
                loops: Animation.Infinite
                running: root.active
            }
        }
    }
}
