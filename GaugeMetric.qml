// SPDX-License-Identifier: GPL-3.0-or-later
//
// Readout for one metric: quality ring with the rating inside and the value
// to its right.

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import "GaugeMath.js" as GaugeMath

ColumnLayout {
    id: root

    property string label: ""
    property string valueText: "\u2014"
    property string unit: ""
    property string qualityText: ""
    property int qualityIndex: -1
    property color accentColor: Colours.colours.primary

    readonly property real ringSize: Tokens.font.title.large.pointSize * 5
    spacing: Tokens.spacing.small

    Text {
        Layout.fillWidth: true
        text: root.label
        color: Colours.colours.onSurfaceVariant
        font: Tokens.font.label.medium
        elide: Text.ElideRight
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Tokens.spacing.medium

        Item {
            Layout.preferredWidth: root.ringSize
            Layout.preferredHeight: root.ringSize
            Layout.alignment: Qt.AlignVCenter

            GaugeRing {
                anchors.fill: parent
                fraction: GaugeMath.qualityFraction(root.qualityIndex)
                color: root.accentColor
            }

            Text {
                anchors.centerIn: parent
                width: root.ringSize * 0.58
                visible: root.qualityIndex >= 0 && root.qualityText !== ""
                text: root.qualityText
                color: root.accentColor
                font: Tokens.font.label.small
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: Tokens.spacing.extraSmall

            Text {
                text: root.valueText
                color: Colours.colours.onSurface
                font.family: Tokens.font.headline.small.family
                font.pointSize: Tokens.font.headline.small.pointSize
                font.weight: Tokens.font.headline.small.weight
                font.features: ({ "tnum": 1 })
            }

            Text {
                text: root.unit
                color: Colours.colours.onSurfaceVariant
                font: Tokens.font.label.large
                Layout.alignment: Qt.AlignBottom
                Layout.bottomMargin: Tokens.spacing.extraSmall
            }
        }
    }
}
