// SPDX-License-Identifier: GPL-3.0-or-later
//
// Elevated content card on the Caelestia palette.

import QtQuick
import QtQuick.Layouts
import Caelestia.Config

Rectangle {
    id: root

    default property alias content: body.data
    property string title: ""
    property string subtitle: ""

    Layout.fillWidth: true
    implicitHeight: outer.implicitHeight + Tokens.padding.large * 2
    radius: Tokens.rounding.large
    color: Colours.layer(Colours.colours.surfaceContainerLow, 1)

    ColumnLayout {
        id: outer

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Tokens.padding.large
        spacing: Tokens.spacing.medium

        ColumnLayout {
            visible: root.title !== "" || root.subtitle !== ""
            Layout.fillWidth: true
            spacing: Tokens.spacing.extraSmall

            Text {
                visible: root.title !== ""
                Layout.fillWidth: true
                text: root.title
                color: Colours.colours.onSurface
                font: Tokens.font.title.small
                wrapMode: Text.Wrap
            }

            Text {
                visible: root.subtitle !== ""
                Layout.fillWidth: true
                text: root.subtitle
                color: Colours.colours.onSurfaceVariant
                font: Tokens.font.body.small
                wrapMode: Text.Wrap
            }
        }

        ColumnLayout {
            id: body

            Layout.fillWidth: true
            spacing: Tokens.spacing.medium
        }
    }
}
