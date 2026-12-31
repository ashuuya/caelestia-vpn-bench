// SPDX-License-Identifier: GPL-3.0-or-later
//
// 300-degree MD3 Expressive ring meter drawn with native QtQuick.Shapes.

import QtQuick
import QtQuick.Shapes
import Caelestia.Config
import "GaugeMath.js" as GaugeMath

Item {
    id: root

    property real fraction: 0
    property real radiusRatio: 0.418
    property real strokeRatio: 0.041
    property color color: Colours.colours.primary
    property color trackColor: Colours.alpha(Colours.colours.onSurface, 0.08)

    readonly property real side: Math.min(width, height)
    readonly property real ringRadius: side * root.radiusRatio
    readonly property real ringWidth: Math.max(1, side * root.strokeRatio)
    readonly property real sweep: 300 * GaugeMath.clamp(root.fraction, 0, 1)
    readonly property color glowColor: Colours.alpha(root.color, 0.18)

    Behavior on fraction {
        NumberAnimation {
            duration: Tokens.anim.durations.expressiveDefaultEffects
            easing: Tokens.anim.expressiveDefaultEffects
        }
    }

    implicitWidth: 160
    implicitHeight: 160

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        asynchronous: true

        ShapePath {
            fillColor: "transparent"
            strokeColor: root.trackColor
            strokeWidth: root.ringWidth
            capStyle: ShapePath.RoundCap
            PathAngleArc {
                centerX: root.width / 2
                centerY: root.height / 2
                radiusX: root.ringRadius
                radiusY: root.ringRadius
                startAngle: -90
                sweepAngle: 300
            }
        }

        ShapePath {
            fillColor: "transparent"
            strokeColor: Colours.alpha(root.color, root.sweep > 0.05 ? 0.18 : 0)
            strokeWidth: root.ringWidth * 2.5
            capStyle: ShapePath.RoundCap
            PathAngleArc {
                centerX: root.width / 2
                centerY: root.height / 2
                radiusX: root.ringRadius
                radiusY: root.ringRadius
                startAngle: -90
                sweepAngle: root.sweep
            }
        }

        ShapePath {
            fillColor: "transparent"
            strokeColor: root.sweep > 0.05 ? root.color : "transparent"
            strokeWidth: root.ringWidth
            capStyle: ShapePath.RoundCap
            PathAngleArc {
                centerX: root.width / 2
                centerY: root.height / 2
                radiusX: root.ringRadius
                radiusY: root.ringRadius
                startAngle: -90
                sweepAngle: root.sweep
            }

            Behavior on strokeColor {
                ColorAnimation {
                    duration: Tokens.anim.durations.expressiveFastEffects
                    easing: Tokens.anim.expressiveFastEffects
                }
            }
        }
    }
}
