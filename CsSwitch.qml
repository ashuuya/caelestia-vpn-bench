// SPDX-License-Identifier: GPL-3.0-or-later
//
// MD3 switch with the Caelestia motion; accepts its current value with an
// animation every time a page is created.

import QtQuick
import Caelestia.Config

Item {
    id: root

    property bool checked: false
    property bool shown: false
    property bool animate: false
    readonly property bool pressed: area.pressed
    readonly property bool hovered: area.containsMouse
    property string accessibleName: ""

    signal toggled(bool value)

    implicitWidth: track.implicitWidth
    implicitHeight: track.implicitHeight
    width: implicitWidth
    height: implicitHeight
    opacity: root.enabled ? 1 : 0.38
    activeFocusOnTab: true

    onCheckedChanged: {
        if (root.animate)
            root.shown = root.checked;
    }

    Component.onCompleted: {
        root.shown = false;
        root.animate = true;
        Qt.callLater(() => {
            if (root.animate)
                root.shown = root.checked;
        });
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
        readonly property color onColor: Colours.colours.primary
        readonly property color offColor: Colours.layer(Colours.colours.surfaceContainerHighest, 1)

        implicitWidth: implicitHeight * 1.7
        implicitHeight: Tokens.font.body.medium.pointSize + Tokens.padding.small * 2
        radius: Tokens.rounding.full
        color: root.enabled ? (root.shown ? track.onColor : track.offColor)
                            : (root.shown ? Qt.alpha(track.onColor, 0.5) : Colours.layer(Colours.colours.surfaceContainerHighest, 1))

        Behavior on color {
            ColorAnimation {
                duration: Tokens.anim.durations.expressiveFastEffects
                easing: Tokens.anim.expressiveFastEffects
            }
        }

        Rectangle {
            id: knob

            readonly property real baseWidth: track.knobSize * (root.pressed ? 1.2 : 1)

            x: root.shown ? track.width - width - Tokens.padding.extraSmall / 2
                          : Tokens.padding.extraSmall / 2
            width: root.pressed ? baseWidth : track.knobSize
            height: track.knobSize
            anchors.verticalCenter: parent.verticalCenter
            radius: Tokens.rounding.full
            color: root.enabled ? (root.shown ? Colours.colours.onPrimary : Colours.layer(Colours.colours.outline, 2))
                                : (root.shown ? Colours.colours.onPrimary : Qt.alpha(Colours.colours.onSurface, 0.38))

            Behavior on x {
                NumberAnimation {
                    duration: Tokens.anim.durations.expressiveFastSpatial
                    easing: Tokens.anim.expressiveFastSpatial
                }
            }

            Behavior on width {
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

            Rectangle {
                anchors.fill: parent
                radius: Tokens.rounding.full
                color: Colours.colours.onSurface
                opacity: root.enabled ? (root.pressed ? 0.1 : root.hovered ? 0.08 : 0) : 0

                Behavior on opacity {
                    NumberAnimation {
                        duration: Tokens.anim.durations.expressiveDefaultEffects
                        easing: Tokens.anim.expressiveDefaultEffects
                    }
                }
            }

            CsIcon {
                anchors.centerIn: parent
                text: "check"
                color: root.shown ? Colours.colours.primary : Colours.colours.onSurfaceVariant
                fontStyle: Tokens.font.icon.small
                opacity: root.shown ? 1 : 0
                scale: root.shown ? 1 : 0.5

                Behavior on opacity {
                    NumberAnimation {
                        duration: Tokens.anim.durations.expressiveFastEffects
                        easing: Tokens.anim.expressiveFastEffects
                    }
                }

                Behavior on scale {
                    NumberAnimation {
                        duration: Tokens.anim.durations.expressiveFastSpatial
                        easing: Tokens.anim.expressiveFastSpatial
                    }
                }
            }
        }
    }

    MouseArea {
        id: area

        anchors.fill: parent
        enabled: root.enabled
        cursorShape: Qt.PointingHandCursor
        hoverEnabled: true
        onClicked: root.toggle()
    }

    Keys.onPressed: event => {
        if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            root.toggle();
            event.accepted = true;
        }
    }
}
