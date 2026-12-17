// SPDX-License-Identifier: GPL-3.0-or-later
//
// Statistics KPI card: grows with wrapped text, never clips.

import QtQuick
import QtQuick.Layouts
import Caelestia.Config

Rectangle {
    id: root

    property string label: ""
    property string value: "—"
    property string hint: ""
    property bool accent: false

    Layout.fillWidth: true
    Layout.fillHeight: true
    Layout.minimumWidth: Tokens.font.body.medium.pointSize * 12
    implicitHeight: col.implicitHeight + Tokens.padding.large * 2
    radius: Tokens.rounding.large
    color: root.accent
        ? Colours.colours.secondaryContainer
        : Colours.layer(Colours.colours.surfaceContainerLow, 1)

    ColumnLayout {
        id: col

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Tokens.padding.large
        spacing: Tokens.spacing.extraSmall

        Text {
            Layout.fillWidth: true
            text: root.label
            color: root.accent ? Colours.colours.onSecondaryContainer : Colours.colours.onSurfaceVariant
            font: Tokens.font.label.medium
            wrapMode: Text.Wrap
            renderType: Text.NativeRendering
        }

        Text {
            Layout.fillWidth: true
            text: root.value
            color: root.accent ? Colours.colours.onSecondaryContainer : Colours.colours.onSurface
            font: Tokens.font.title.medium
            wrapMode: Text.Wrap
            renderType: Text.NativeRendering
        }

        Text {
            Layout.fillWidth: true
            visible: root.hint !== ""
            text: root.hint
            color: root.accent ? Colours.colours.onSecondaryContainer : Colours.colours.onSurfaceVariant
            font: Tokens.font.body.small
            wrapMode: Text.Wrap
            renderType: Text.NativeRendering
        }
    }
}
