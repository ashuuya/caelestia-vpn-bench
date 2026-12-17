// SPDX-License-Identifier: GPL-3.0-or-later
//
// Segmented settings/list row, following Caelestia Nexus ToggleRow/SelectRow:
// own connected surface, outer corners extraLarge and inner corners extraSmall,
// optional whole-row state layer clipped to the exact shape.

import QtQuick
import QtQuick.Layouts
import Caelestia.Config

ConnectedRect {
    id: root

    property string label: ""
    property string description: ""
    property bool interactive: false
    property bool divided: false
    default property alias control: slot.data

    signal clicked()

    color: Colours.layer(Colours.colours.surfaceContainerLow, 1)
    topLeftRadius: root.first ? Tokens.rounding.extraLarge : Tokens.rounding.extraSmall
    topRightRadius: root.first ? Tokens.rounding.extraLarge : Tokens.rounding.extraSmall
    bottomLeftRadius: root.last ? Tokens.rounding.extraLarge : Tokens.rounding.extraSmall
    bottomRightRadius: root.last ? Tokens.rounding.extraLarge : Tokens.rounding.extraSmall
    implicitHeight: Math.max(textColumn.implicitHeight, slot.implicitHeight) + Tokens.padding.medium * 2

    CsStateLayer {
        anchors.fill: parent
        topLeftRadius: root.topLeftRadius
        topRightRadius: root.topRightRadius
        bottomLeftRadius: root.bottomLeftRadius
        bottomRightRadius: root.bottomRightRadius
        enabled: root.interactive && root.enabled
        visible: enabled
        onClicked: root.clicked()
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Tokens.padding.largeIncreased
        anchors.rightMargin: Tokens.padding.largeIncreased
        anchors.topMargin: Tokens.padding.medium
        anchors.bottomMargin: Tokens.padding.medium
        spacing: Tokens.spacing.medium

        ColumnLayout {
            id: textColumn

            Layout.fillWidth: true
            spacing: 0

            Text {
                Layout.fillWidth: true
                visible: root.label !== ""
                text: root.label
                color: Colours.colours.onSurface
                font: Tokens.font.body.small
                elide: Text.ElideRight
                renderType: Text.NativeRendering
                textFormat: Text.PlainText
            }

            Text {
                Layout.fillWidth: true
                visible: root.description !== ""
                text: root.description
                color: Colours.colours.outline
                font: Tokens.font.label.small
                elide: Text.ElideRight
                renderType: Text.NativeRendering
                textFormat: Text.PlainText
            }
        }

        Item {
            id: slot

            Layout.alignment: Qt.AlignVCenter
            implicitWidth: childrenRect.width
            implicitHeight: childrenRect.height
        }
    }
}
