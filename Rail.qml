// SPDX-License-Identifier: GPL-3.0-or-later
//
// Nexus NavLocations-style rail: morphing connected rows with category
// rounding, animated colours, edge fades and the styled flick rebound.

import QtQuick
import QtQuick.Layouts
import Caelestia.Config

Item {
    id: root

    property string current: "bench"

    signal selected(string id)

    readonly property var allItems: [
        {
            id: "bench",
            category: "main",
            icon: "speed",
            label: I18n.t("Замер"),
            description: I18n.t("Скорость, пинг и качество VPN")
        },
        {
            id: "stats",
            category: "main",
            icon: "bar_chart",
            label: I18n.t("Статистика"),
            description: I18n.t("Рейтинг, история и сравнение")
        },
        {
            id: "settings",
            category: "main",
            icon: "settings",
            label: I18n.t("Настройки"),
            description: I18n.t("Параметры замера и приложения")
        }
    ]

    Flickable {
        id: flick

        anchors.fill: parent
        contentWidth: width
        contentHeight: content.implicitHeight
        topMargin: Tokens.padding.large
        bottomMargin: Tokens.padding.large
        clip: true
        flickableDirection: Flickable.VerticalFlick
        boundsBehavior: Flickable.DragAndOvershootBounds
        maximumFlickVelocity: 3000
        property bool doneFakeFlick: false
        readonly property bool topFade: fadeShouldBeActive(true)
        readonly property bool bottomFade: fadeShouldBeActive(false)

        function fadeShouldBeActive(isStart) {
            if (contentHeight + topMargin + bottomMargin < height && rebound.running
                    && ((isStart ? verticalOvershoot > 0 : verticalOvershoot < 0)))
                return false;
            if (isStart)
                return visibleArea.yPosition > 0;
            return visibleArea.yPosition + visibleArea.heightRatio < 1;
        }

        rebound: Transition {
            NumberAnimation {
                properties: "x,y"
                duration: Tokens.anim.durations.expressiveDefaultSpatial
                easing: Tokens.anim.expressiveDefaultSpatial
            }

            onRunningChanged: {
                if (!running && !flick.doneFakeFlick) {
                    flick.doneFakeFlick = true;
                    flick.flick(1, 1);
                    flick.flick(-1, -1);
                    Qt.callLater(() => flick.cancelFlick());
                }
            }
        }

        layer.enabled: true
        layer.effect: CsFadeMask {
            topOpacity: flick.topFade ? 0 : 1
            bottomOpacity: flick.bottomFade ? 0 : 1
        }

        TapHandler {
            onTapped: flick.forceActiveFocus()
        }

        Timer {
            running: flick.doneFakeFlick
            interval: 10
            onTriggered: flick.doneFakeFlick = false
        }

        ColumnLayout {
            id: content

            anchors.left: parent.left
            anchors.right: parent.right
            spacing: Tokens.spacing.extraSmall

            Repeater {
                model: root.allItems

                delegate: Rectangle {
                    id: navRow

                    required property var modelData
                    required property int index

                    readonly property bool isCurrentPage: root.current === navRow.modelData.id
                    readonly property bool isCategoryStart: navRow.index === 0
                        || root.allItems[navRow.index - 1].category !== navRow.modelData.category
                    readonly property bool isCategoryEnd: navRow.index === root.allItems.length - 1
                        || root.allItems[navRow.index + 1].category !== navRow.modelData.category

                    Layout.fillWidth: true
                    Layout.topMargin: navRow.index !== 0 && navRow.isCategoryStart ? Tokens.spacing.medium : 0
                    implicitHeight: {
                        const h = layout.implicitHeight + layout.anchors.margins * 2;
                        return h % 2 === 0 ? h : h + 1;
                    }

                    color: navRow.isCurrentPage
                        ? Colours.colours.secondaryContainer
                        : Colours.layer(Colours.colours.surfaceContainerHigh, 2)

                    topLeftRadius: stateLayer.pressed ? Tokens.rounding.medium
                        : navRow.isCurrentPage ? Tokens.rounding.extraLargeIncreased
                        : navRow.isCategoryStart ? Tokens.rounding.extraLarge
                        : Tokens.rounding.extraSmall
                    topRightRadius: stateLayer.pressed ? Tokens.rounding.medium
                        : navRow.isCurrentPage ? Tokens.rounding.extraLargeIncreased
                        : navRow.isCategoryStart ? Tokens.rounding.extraLarge
                        : Tokens.rounding.extraSmall
                    bottomLeftRadius: stateLayer.pressed ? Tokens.rounding.medium
                        : navRow.isCurrentPage ? Tokens.rounding.extraLargeIncreased
                        : navRow.isCategoryEnd ? Tokens.rounding.extraLarge
                        : Tokens.rounding.extraSmall
                    bottomRightRadius: stateLayer.pressed ? Tokens.rounding.medium
                        : navRow.isCurrentPage ? Tokens.rounding.extraLargeIncreased
                        : navRow.isCategoryEnd ? Tokens.rounding.extraLarge
                        : Tokens.rounding.extraSmall

                    Behavior on color {
                        ColorAnimation {
                            duration: Tokens.anim.durations.expressiveSlowEffects
                            easing: Tokens.anim.expressiveSlowEffects
                        }
                    }

                    Behavior on topLeftRadius {
                        NumberAnimation {
                            duration: Tokens.anim.durations.expressiveDefaultEffects
                            easing: Tokens.anim.expressiveDefaultEffects
                        }
                    }

                    Behavior on topRightRadius {
                        NumberAnimation {
                            duration: Tokens.anim.durations.expressiveDefaultEffects
                            easing: Tokens.anim.expressiveDefaultEffects
                        }
                    }

                    Behavior on bottomLeftRadius {
                        NumberAnimation {
                            duration: Tokens.anim.durations.expressiveDefaultEffects
                            easing: Tokens.anim.expressiveDefaultEffects
                        }
                    }

                    Behavior on bottomRightRadius {
                        NumberAnimation {
                            duration: Tokens.anim.durations.expressiveDefaultEffects
                            easing: Tokens.anim.expressiveDefaultEffects
                        }
                    }

                    CsStateLayer {
                        id: stateLayer

                        anchors.fill: parent
                        topLeftRadius: navRow.topLeftRadius
                        topRightRadius: navRow.topRightRadius
                        bottomLeftRadius: navRow.bottomLeftRadius
                        bottomRightRadius: navRow.bottomRightRadius
                        onClicked: root.selected(navRow.modelData.id)
                    }

                    RowLayout {
                        id: layout

                        anchors.fill: parent
                        anchors.margins: Tokens.padding.large
                        spacing: Tokens.spacing.medium

                        Rectangle {
                            Layout.fillHeight: true
                            Layout.topMargin: -Tokens.padding.extraSmall / 4
                            Layout.bottomMargin: -Tokens.padding.extraSmall / 4
                            implicitWidth: height
                            radius: Tokens.rounding.full
                            color: navRow.isCurrentPage
                                ? Colours.colours.primary
                                : Colours.colours.secondaryContainer

                            Behavior on color {
                                ColorAnimation {
                                    duration: Tokens.anim.durations.expressiveSlowEffects
                                    easing: Tokens.anim.expressiveSlowEffects
                                }
                            }

                            CsIcon {
                                anchors.centerIn: parent
                                anchors.verticalCenterOffset: Tokens.padding.extraSmall / 4
                                text: navRow.modelData.icon
                                color: navRow.isCurrentPage
                                    ? Colours.colours.onPrimary
                                    : Colours.colours.onSecondaryContainer
                                fontStyle: Tokens.font.icon.medium
                                fill: 1
                                grade: 25
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0

                            Text {
                                Layout.fillWidth: true
                                text: navRow.modelData.label
                                color: Colours.colours.onSurface
                                font: Tokens.font.body.medium
                                elide: Text.ElideRight
                                wrapMode: Text.NoWrap
                                textFormat: Text.PlainText
                            }

                            Text {
                                Layout.fillWidth: true
                                text: navRow.modelData.description
                                color: Colours.colours.onSurfaceVariant
                                font: Tokens.font.label.small
                                elide: Text.ElideRight
                                wrapMode: Text.NoWrap
                                textFormat: Text.PlainText
                            }
                        }
                    }
                }
            }
        }
    }
}
