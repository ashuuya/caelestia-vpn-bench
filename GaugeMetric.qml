// SPDX-License-Identifier: GPL-3.0-or-later
//
// Readout for one metric: quality ring with the rating inside and the value
// to its right.

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import M3Shapes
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
    readonly property int badgeShape: {
        if (qualityIndex === 0) return MaterialShape.Cookie4Sided;
        if (qualityIndex === 1) return MaterialShape.Cookie6Sided;
        if (qualityIndex === 2) return MaterialShape.Cookie9Sided;
        return MaterialShape.Cookie12Sided;
    }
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

            MaterialShape {
                anchors.centerIn: parent
                width: root.ringSize * 0.60
                height: root.ringSize * 0.44
                visible: root.qualityIndex >= 0 && root.qualityText !== ""
                shape: root.badgeShape
                color: Colours.alpha(root.accentColor, 0.20)
                animationDuration: Tokens.anim.durations.expressiveDefaultSpatial
                animationEasing: Tokens.anim.expressiveDefaultSpatial
            }

            Text {
                anchors.centerIn: parent
                width: root.ringSize * 0.52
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
