// SPDX-License-Identifier: GPL-3.0-or-later
//
// MD3 switch on the Caelestia palette. `checked` is the model owned by the
// page; the thumb follows `shown` so a click never breaks the model binding.

import QtQuick
import QtQuick.Shapes
pragma ComponentBehavior: Bound
import Caelestia.Config

Item {
    id: root

    property bool checked: false
    property bool shown: false
    property bool animate: false
    signal toggled(bool value)

    readonly property bool pressed: area.pressed

    implicitWidth: track.implicitWidth
    implicitHeight: track.implicitHeight
    width: implicitWidth
    height: implicitHeight
    opacity: root.enabled ? 1 : 0.38
    activeFocusOnTab: root.visible && root.enabled
    Accessible.role: Accessible.CheckBox
    Accessible.checked: root.checked
    Accessible.onPressAction: root.toggle()

    onCheckedChanged: {
        if (root.animate)
            root.shown = root.checked;
    }

    Component.onCompleted: {
        root.shown = false;
        root.animate = true;
        Qt.callLater(() => root.shown = root.checked);
    }

    function toggle(): void {
        if (!root.enabled)
            return;
        root.shown = !root.shown;
        root.toggled(root.shown);
    }

    Rectangle {
        id: track

        anchors.fill: parent
        readonly property real knobSize: root.height - Tokens.padding.extraSmall

        implicitWidth: implicitHeight * 1.7
        implicitHeight: Tokens.font.body.medium.pointSize + Tokens.padding.small * 2

        radius: Tokens.rounding.full
        color: root.shown ? Colours.colours.primary : Colours.layer(Colours.colours.surfaceContainerHighest, 1)

        Behavior on color {
            ColorAnimation {
                duration: Tokens.anim.durations.expressiveFastEffects
                easing: Tokens.anim.expressiveFastEffects
            }
        }

        Rectangle {
            id: knob

            x: root.shown ? track.width - width - Tokens.padding.extraSmall / 2 : Tokens.padding.extraSmall / 2
            width: track.knobSize
            height: track.knobSize
            anchors.verticalCenter: parent.verticalCenter
            radius: Tokens.rounding.full
            color: root.shown ? Colours.colours.onPrimary : Colours.layer(Colours.colours.outline, 2)

            Behavior on x {
                NumberAnimation {
                    duration: Tokens.anim.durations.expressiveFastSpatial
                    easing: Tokens.anim.expressiveFastSpatial
                }
            }

            Behavior on color {
                ColorAnimation {
                    duration: Tokens.anim.durations.expressiveFastEffects
                    easing: Tokens.anim.expressiveFastEffects
                }
            }
        }

        // Morphing check/X glyph, same geometry as Caelestia's StyledSwitch.
        Shape {
            id: icon

            property point start1: {
                if (root.pressed)
                    return Qt.point(width * 0.2, height / 2);
                if (root.shown)
                    return Qt.point(width * 0.15, height / 2);
                return Qt.point(width * 0.15, height * 0.15);
            }
            property point end1: {
                if (root.pressed) {
                    if (root.shown)
                        return Qt.point(width * 0.4, height / 2);
                    return Qt.point(width * 0.8, height / 2);
                }
                if (root.shown)
                    return Qt.point(width * 0.4, height * 0.7);
                return Qt.point(width * 0.85, height * 0.85);
            }
            property point start2: {
                if (root.pressed) {
                    if (root.shown)
                        return Qt.point(width * 0.4, height / 2);
                    return Qt.point(width * 0.2, height / 2);
                }
                if (root.shown)
                    return Qt.point(width * 0.4, height * 0.7);
                return Qt.point(width * 0.15, height * 0.85);
            }
            property point end2: {
                if (root.pressed)
                    return Qt.point(width * 0.8, height / 2);
                if (root.shown)
                    return Qt.point(width * 0.85, height * 0.2);
                return Qt.point(width * 0.85, height * 0.15);
            }

            anchors.centerIn: knob
            width: height
            height: knob.height - Tokens.padding.medium
            preferredRendererType: Shape.CurveRenderer
            asynchronous: true

            ShapePath {
                strokeWidth: Tokens.font.body.large.pointSize * 0.15
                strokeColor: root.shown ? Colours.colours.primary : Colours.colours.surfaceContainerHighest
                fillColor: "transparent"
                capStyle: Tokens.rounding.scale === 0 ? ShapePath.SquareCap : ShapePath.RoundCap

                startX: icon.start1.x
                startY: icon.start1.y

                PathLine {
                    x: icon.end1.x
                    y: icon.end1.y
                }
                PathMove {
                    x: icon.start2.x
                    y: icon.start2.y
                }
                PathLine {
                    x: icon.end2.x
                    y: icon.end2.y
                }

                Behavior on strokeColor {
                    ColorAnimation {
                        duration: Tokens.anim.durations.expressiveFastEffects
                        easing: Tokens.anim.expressiveFastEffects
                    }
                }
            }

            Behavior on start1 {
                PropertyAnimation {
                    duration: Tokens.anim.durations.expressiveFastSpatial
                    easing: Tokens.anim.expressiveFastSpatial
                }
            }
            Behavior on end1 {
                PropertyAnimation {
                    duration: Tokens.anim.durations.expressiveFastSpatial
                    easing: Tokens.anim.expressiveFastSpatial
                }
            }
            Behavior on start2 {
                PropertyAnimation {
                    duration: Tokens.anim.durations.expressiveFastSpatial
                    easing: Tokens.anim.expressiveFastSpatial
                }
            }
            Behavior on end2 {
                PropertyAnimation {
                    duration: Tokens.anim.durations.expressiveFastSpatial
                    easing: Tokens.anim.expressiveFastSpatial
                }
            }
        }
    }

    MouseArea {
        id: area

        anchors.fill: parent
        enabled: root.enabled
        cursorShape: Qt.PointingHandCursor
        onClicked: root.toggle()
    }

    Keys.onPressed: event => {
        if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            root.toggle();
            event.accepted = true;
        }
    }
}
