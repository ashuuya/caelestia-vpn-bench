// SPDX-License-Identifier: GPL-3.0-or-later
//
// Readout for one ring: value, unit, translated quality word and scale ceiling.

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import M3Shapes

ColumnLayout {
    id: root

    property string label: ""
    property string valueText: "\u2014"
    property string unit: ""
    property string qualityText: ""
    property int qualityIndex: -1
    property color accentColor: Colours.colours.primary
    property string ceilingText: ""

    readonly property int badgeShape: {
        if (qualityIndex === 0) return MaterialShape.Sunny;
        if (qualityIndex === 1) return MaterialShape.SoftBurst;
        if (qualityIndex === 2) return MaterialShape.Cookie4Sided;
        return MaterialShape.Burst;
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

    Item {
        Layout.preferredWidth: badgeBg.width
        Layout.preferredHeight: badgeBg.height
        visible: root.qualityIndex >= 0 && root.qualityText !== ""

        MaterialShape {
            id: badgeBg
            shape: root.badgeShape
            implicitSize: Math.max(root.qualityText.length > 0 ? qualityWord.implicitWidth + Tokens.spacing.medium * 2 : Tokens.spacing.large,
                                   Tokens.font.label.small.pointSize * 2.4)
            width: implicitSize
            height: implicitSize * 0.62
            color: Colours.alpha(root.accentColor, 0.18)
            animationDuration: Tokens.anim.durations.expressiveDefaultSpatial
            animationEasing: Tokens.anim.expressiveDefaultSpatial

            Text {
                id: qualityWord
                anchors.centerIn: parent
                text: root.qualityText
                color: root.accentColor
                font: Tokens.font.label.medium
            }
        }
    }

    Text {
        Layout.fillWidth: true
        visible: text !== ""
        text: root.ceilingText
        color: Colours.colours.onSurfaceVariant
        font: Tokens.font.label.small
        elide: Text.ElideRight
    }
}
