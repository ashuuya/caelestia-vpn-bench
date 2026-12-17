// SPDX-License-Identifier: GPL-3.0-or-later
//
// MD3 state layer: hover tint and a press ripple clipped to the parent's exact
// rounded shape (per-corner radii), ported from Caelestia StateLayer.qml.

import QtQuick
import QtQuick.Shapes
import Caelestia.Config
import "extern/caelestia-palette"

MouseArea {
    id: root

    readonly property var palette: CaelestiaPalette

    property color color: root.palette.colours.onSurface
    property real radius: parent && parent.radius !== undefined ? parent.radius : 0
    property real topLeftRadius: parent && parent.topLeftRadius !== undefined ? parent.topLeftRadius : root.radius
    property real topRightRadius: parent && parent.topRightRadius !== undefined ? parent.topRightRadius : root.radius
    property real bottomLeftRadius: parent && parent.bottomLeftRadius !== undefined ? parent.bottomLeftRadius : root.radius
    property real bottomRightRadius: parent && parent.bottomRightRadius !== undefined ? parent.bottomRightRadius : root.radius
    property bool shapeMorph: false
    property real stateOpacity: containsMouse && enabled ? 0.08 : 0

    property real pressX: width / 2
    property real pressY: height / 2
    property real circleRadius
    readonly property real endRadius: {
        const d1 = distSq(0, 0);
        const d2 = distSq(width, 0);
        const d3 = distSq(0, height);
        const d4 = distSq(width, height);
        return (Math.sqrt(Math.max(d1, d2, d3, d4)) + (root.shapeMorph ? Tokens.padding.large : 0)) * 1.3;
    }
    property real endRadiusAtPress

    function distSq(x: real, y: real): real {
        return (root.pressX - x) ** 2 + (root.pressY - y) ** 2;
    }

    function clamp(r: real): real {
        return Math.max(0, Math.min(r, width / 2, height / 2));
    }

    function press(x: real, y: real): void {
        root.pressX = x;
        root.pressY = y;
        fadeAnim.complete();
        root.circleRadius = 0;
        circle.opacity = 0.1;
        rippleAnim.restart();
        root.endRadiusAtPress = root.endRadius;
    }

    anchors.fill: parent
    hoverEnabled: true
    cursorShape: enabled ? Qt.PointingHandCursor : undefined
    onPressed: e => root.press(e.x, e.y)

    onPressedChanged: {
        if (!pressed && !rippleAnim.running && circle.opacity > 0)
            fadeAnim.start();
    }

    onCircleRadiusChanged: {
        if (!pressed && root.circleRadius > root.endRadiusAtPress * 0.99 && !fadeAnim.running)
            fadeAnim.start();
    }

    NumberAnimation {
        id: rippleAnim

        alwaysRunToEnd: true
        target: root
        property: "circleRadius"
        to: root.endRadius
        easing: Tokens.anim.standard
        duration: Tokens.anim.durations.expressiveSlowEffects * 2
    }

    NumberAnimation {
        id: fadeAnim

        target: circle
        property: "opacity"
        to: 0
        duration: Tokens.anim.durations.normal
        easing: Tokens.anim.standard
    }

    Rectangle {
        id: base

        anchors.fill: parent
        radius: root.radius
        topLeftRadius: root.topLeftRadius
        topRightRadius: root.topRightRadius
        bottomLeftRadius: root.bottomLeftRadius
        bottomRightRadius: root.bottomRightRadius
        color: root.color
        opacity: root.stateOpacity

        Behavior on opacity {
            NumberAnimation {
                duration: Tokens.anim.durations.expressiveDefaultEffects
                easing: Tokens.anim.expressiveDefaultEffects
            }
        }
    }

    Shape {
        id: circle

        anchors.fill: parent
        opacity: 0
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeWidth: 0
            strokeColor: "transparent"
            fillColor: root.color
            fillGradient: RadialGradient {
                centerX: root.pressX
                centerY: root.pressY
                centerRadius: root.circleRadius
                focalX: centerX
                focalY: centerY

                GradientStop {
                    position: 0
                    color: Qt.alpha(root.color, 1)
                }
                GradientStop {
                    position: Math.max(0.01, Math.min(0.99, 1 - 0.2 * root.endRadius / Math.max(root.circleRadius, 1)))
                    color: Qt.alpha(root.color, 1)
                }
                GradientStop {
                    position: 1
                    color: Qt.alpha(root.color, Math.max(0, Math.min(1, (root.circleRadius / Math.max(root.endRadius, 1) - 0.9) / 0.1)))
                }
            }

            startX: root.clamp(base.topLeftRadius)
            startY: 0

            PathLine {
                x: root.width - root.clamp(base.topRightRadius)
                y: 0
            }
            PathArc {
                relativeX: root.clamp(base.topRightRadius)
                relativeY: root.clamp(base.topRightRadius)
                radiusX: root.clamp(base.topRightRadius)
                radiusY: root.clamp(base.topRightRadius)
            }
            PathLine {
                x: root.width
                y: root.height - root.clamp(base.bottomRightRadius)
            }
            PathArc {
                relativeX: -root.clamp(base.bottomRightRadius)
                relativeY: root.clamp(base.bottomRightRadius)
                radiusX: root.clamp(base.bottomRightRadius)
                radiusY: root.clamp(base.bottomRightRadius)
            }
            PathLine {
                x: root.clamp(base.bottomLeftRadius)
                y: root.height
            }
            PathArc {
                relativeX: -root.clamp(base.bottomLeftRadius)
                relativeY: -root.clamp(base.bottomLeftRadius)
                radiusX: root.clamp(base.bottomLeftRadius)
                radiusY: root.clamp(base.bottomLeftRadius)
            }
            PathLine {
                x: 0
                y: root.clamp(base.topLeftRadius)
            }
            PathArc {
                x: root.clamp(base.topLeftRadius)
                y: 0
                radiusX: root.clamp(base.topLeftRadius)
                radiusY: root.clamp(base.topLeftRadius)
            }
        }
    }
}
