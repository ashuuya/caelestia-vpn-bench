// SPDX-License-Identifier: GPL-3.0-or-later
//
// MD3 checkbox with the Caelestia state layer; the checked value is driven by
// its parent binding and toggling emits the requested new value.

import QtQuick
import Caelestia.Config

Item {
    id: root

    property bool checked: false
    property string accessibleName: ""
    readonly property bool pressed: area.pressed
    readonly property bool hovered: area.containsMouse

    signal toggled(bool value)

    implicitWidth: Tokens.font.body.medium.pointSize + Tokens.padding.medium * 2
    implicitHeight: implicitWidth
    width: implicitWidth
    height: implicitHeight
    opacity: root.enabled ? 1 : 0.38
    activeFocusOnTab: true

    function toggle(): void {
        if (!root.enabled)
            return;
        root.toggled(!root.checked);
    }

    Rectangle {
        id: box

        anchors.centerIn: parent
        width: Tokens.font.body.medium.pointSize + Tokens.padding.small
        height: width
        radius: Tokens.rounding.extraSmall
        color: root.checked ? Colours.colours.primary
            : Colours.alpha(Colours.colours.surface, 0)
        border.width: Tokens.spacing.extraSmall / 2
        border.color: root.checked ? Colours.colours.primary : Colours.colours.outline

        Behavior on color {
            ColorAnimation {
                duration: Tokens.anim.durations.expressiveFastEffects
                easing: Tokens.anim.expressiveFastEffects
            }
        }

        Behavior on border.color {
            ColorAnimation {
                duration: Tokens.anim.durations.expressiveFastEffects
                easing: Tokens.anim.expressiveFastEffects
            }
        }

        CsIcon {
            anchors.centerIn: parent
            text: "check"
            color: Colours.colours.onPrimary
            fontStyle: Tokens.font.icon.small
            fill: 1
            opacity: root.checked ? 1 : 0
            scale: root.checked ? 1 : 0.6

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

    CsStateLayer {
        id: area

        anchors.fill: parent
        radius: Tokens.rounding.full
        color: root.checked ? Colours.colours.primary : Colours.colours.onSurface
        onClicked: {
            root.forceActiveFocus();
            root.toggle();
        }
    }

    Keys.onPressed: event => {
        if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            root.toggle();
            event.accepted = true;
        }
    }
}
