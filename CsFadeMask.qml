// SPDX-License-Identifier: GPL-3.0-or-later
//
// Soft edge fade copied from Caelestia's VerticalFadeFlickable: content
// dissolves at an edge only while something is still hidden behind it.

import QtQuick
import QtQuick.Effects
import Caelestia.Config

MultiEffect {
    id: root

    property real topOpacity: 1
    property real bottomOpacity: 1
    property real fadeAmount: 0.2

    maskEnabled: true
    maskSpreadAtMin: 1
    maskThresholdMin: 0.5
    maskSource: mask

    Behavior on topOpacity {
        NumberAnimation {
            duration: Tokens.anim.durations.expressiveSlowEffects
            easing: Tokens.anim.expressiveSlowEffects
        }
    }

    Behavior on bottomOpacity {
        NumberAnimation {
            duration: Tokens.anim.durations.expressiveSlowEffects
            easing: Tokens.anim.expressiveSlowEffects
        }
    }

    Rectangle {
        id: mask

        anchors.fill: parent
        visible: false
        layer.enabled: true

        gradient: Gradient {
            orientation: Gradient.Vertical

            GradientStop {
                position: 0
                color: Qt.rgba(0, 0, 0, root.topOpacity)
            }
            GradientStop {
                position: root.fadeAmount
                color: Qt.rgba(0, 0, 0, 1)
            }
            GradientStop {
                position: 1 - root.fadeAmount
                color: Qt.rgba(0, 0, 0, 1)
            }
            GradientStop {
                position: 1
                color: Qt.rgba(0, 0, 0, root.bottomOpacity)
            }
        }
    }
}
