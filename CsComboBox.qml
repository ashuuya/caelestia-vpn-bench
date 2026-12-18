// SPDX-License-Identifier: GPL-3.0-or-later
//
// Select control matching Caelestia Nexus SplitButton: a tonal value segment
// and a square chevron segment with the same height and a small gap.

import QtQuick
import QtQuick.Controls
import Caelestia.Config

Item {
    id: root

    property var options: []
    property string value: ""
    property string placeholder: ""
    property string tooltip: ""
    readonly property var current: root.options.find(o => o.value === root.value)
    readonly property string label: root.current ? root.current.text : root.placeholder
    readonly property bool hovered: hoverHandler.hovered
    signal selected(string value)

    readonly property real buttonHeight: expandIcon.implicitHeight + Tokens.padding.small * 2
    readonly property real maxLabelWidth: Tokens.font.label.medium.pointSize * 20
    readonly property real labelWidth: Math.min(naturalProbe.implicitWidth, root.maxLabelWidth)

    HoverHandler { id: hoverHandler }

    Text {
        id: naturalProbe
        visible: false
        text: root.label
        font: Tokens.font.label.medium
    }

    implicitWidth: Math.max(Tokens.font.label.medium.pointSize * 8,
        root.labelWidth + Tokens.padding.medium * 2 + root.buttonHeight
        + Math.floor(Tokens.spacing.extraSmall / 2))
    implicitHeight: root.buttonHeight
    opacity: enabled ? 1 : 0.4
    activeFocusOnTab: root.visible && root.enabled

    Keys.onPressed: event => {
        if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Down) {
            menu.expanded = true;
            event.accepted = true;
        } else if (event.key === Qt.Key_Escape) {
            menu.expanded = false;
            event.accepted = true;
        }
    }

    Row {
        id: buttons

        anchors.fill: parent
        spacing: Math.floor(Tokens.spacing.extraSmall / 2)

        Rectangle {
            id: leftButton

            width: root.width - expandBtn.width - buttons.spacing
            height: root.height
            radius: height / 2
            topRightRadius: Tokens.rounding.medium / 2
            bottomRightRadius: Tokens.rounding.medium / 2
            color: root.enabled ? Colours.colours.secondaryContainer : Qt.alpha(Colours.colours.onSurface, 0.1)

            CsStateLayer {
                anchors.fill: parent
                radius: leftButton.radius
                topRightRadius: leftButton.topRightRadius
                bottomRightRadius: leftButton.bottomRightRadius
                enabled: root.enabled
                color: Colours.colours.onSecondaryContainer
                onClicked: {
                    root.forceActiveFocus();
                    menu.expanded = !menu.expanded;
                }
            }

            Text {
                id: labelText

                anchors.centerIn: parent
                anchors.horizontalCenterOffset: Math.floor(Tokens.padding.small / 4)
                width: Math.max(0, Math.min(implicitWidth, leftButton.width - Tokens.padding.medium * 2))
                horizontalAlignment: Text.AlignHCenter
                text: root.label
                color: root.enabled ? Colours.colours.onSecondaryContainer : Qt.alpha(Colours.colours.onSurface, 0.38)
                font: Tokens.font.label.medium
                elide: Text.ElideRight
                wrapMode: Text.NoWrap
            }
        }

        Rectangle {
            id: expandBtn

            property real rad: menu.expanded ? height / 2 : Tokens.rounding.medium / 2

            width: height
            height: root.buttonHeight
            radius: height / 2
            topLeftRadius: rad
            bottomLeftRadius: rad
            color: root.enabled ? Colours.colours.secondaryContainer : Qt.alpha(Colours.colours.onSurface, 0.1)

            Behavior on rad {
                NumberAnimation {
                    duration: Tokens.anim.durations.expressiveDefaultSpatial
                    easing: Tokens.anim.expressiveDefaultSpatial
                }
            }

            CsIcon {
                id: expandIcon

                anchors.centerIn: parent
                anchors.horizontalCenterOffset: menu.expanded ? 0 : -Math.floor(Tokens.padding.small / 4)
                text: "expand_more"
                rotation: menu.expanded ? 180 : 0
                color: root.enabled ? Colours.colours.onSecondaryContainer : Qt.alpha(Colours.colours.onSurface, 0.38)

                Behavior on rotation {
                    NumberAnimation {
                        duration: Tokens.anim.durations.expressiveDefaultSpatial
                        easing: Tokens.anim.expressiveDefaultSpatial
                    }
                }

                Behavior on anchors.horizontalCenterOffset {
                    NumberAnimation {
                        duration: Tokens.anim.durations.expressiveDefaultSpatial
                        easing: Tokens.anim.expressiveDefaultSpatial
                    }
                }
            }

            CsStateLayer {
                anchors.fill: parent
                radius: expandBtn.radius
                topLeftRadius: expandBtn.topLeftRadius
                bottomLeftRadius: expandBtn.bottomLeftRadius
                enabled: root.enabled
                color: Colours.colours.onSecondaryContainer
                onClicked: {
                    root.forceActiveFocus();
                    menu.expanded = !menu.expanded;
                }
            }
        }
    }

    ToolTip {
        id: controlTip

        visible: root.hovered && root.tooltip !== ""
        delay: 450
        text: root.tooltip
        background: Rectangle {
            color: Colours.colours.inverseSurface
            radius: Tokens.rounding.medium
        }
        contentItem: Text {
            text: controlTip.text
            color: Colours.colours.inverseOnSurface
            font: Tokens.font.label.small
            wrapMode: Text.Wrap
        }
    }

    CsMenu {
        id: menu

        attachTo: expandBtn
        attachSideY: root.menuOnTop ? CsMenu.Top : CsMenu.Bottom
        thisSideY: root.menuOnTop ? CsMenu.Bottom : CsMenu.Top
        marginY: Tokens.spacing.small * (root.menuOnTop ? -1 : 1)
        options: root.options
        activeValue: root.value
        onSelected: value => root.selected(value)
    }

    readonly property bool menuOnTop: false
}
