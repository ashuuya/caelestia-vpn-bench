// SPDX-License-Identifier: GPL-3.0-or-later
//
// Segmented list row following Caelestia Nexus ToggleRow/SelectRow:
// ConnectedRect geometry, row padding, wrapped label/subtext, optional whole-row
// StateLayer clipped exactly to the connected shape.

import QtQuick
import QtQuick.Layouts
import Caelestia.Config

ConnectedRect {
    id: root

    property string label: ""
    property string description: ""
    property bool interactive: false
    default property alias control: slot.data

    signal clicked()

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
                wrapMode: Text.Wrap
                renderType: Text.NativeRendering
                textFormat: Text.PlainText
            }

            Text {
                Layout.fillWidth: true
                visible: root.description !== ""
                text: root.description
                color: Colours.colours.outline
                font: Tokens.font.label.small
                wrapMode: Text.Wrap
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
