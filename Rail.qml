// SPDX-License-Identifier: GPL-3.0-or-later
//
// Navigation rail, matching Caelestia Nexus NavPane + NavLocations: search
// field on top, fading Flickable with category-grouped rectangle rows below.

import QtQuick
import QtQuick.Layouts
import Caelestia.Config

Item {
    id: root

    property string current: "bench"
    property string query: ""
    signal selected(string id)

    readonly property var allItems: [
        { id: "bench", icon: "speed", category: "bench", label: I18n.t("Замер"), description: I18n.t("Скорость, пинг и качество VPN") },
        { id: "stats", icon: "bar_chart", category: "stats", label: I18n.t("Статистика"), description: I18n.t("Рейтинг, история и сравнение") },
        { id: "settings", icon: "settings", category: "settings", label: I18n.t("Настройки"), description: I18n.t("Параметры замера и приложения") }
    ]
    readonly property var items: {
        const q = root.query.trim().toLowerCase();
        if (q === "")
            return root.allItems;
        return root.allItems.filter(item =>
            item.label.toLowerCase().indexOf(q) >= 0 ||
            item.description.toLowerCase().indexOf(q) >= 0 ||
            item.id.indexOf(q) >= 0);
    }
    readonly property int currentPageIdx: Math.max(0, root.items.findIndex(item => item.id === root.current))

    ColumnLayout {
        anchors.fill: parent
        spacing: Tokens.spacing.large

        Rectangle {
            id: searchField

            Layout.fillWidth: true
            implicitHeight: Math.max(Tokens.font.body.large.pointSize * 1.5, Tokens.font.body.large.pointSize) + Tokens.padding.large * 2
            radius: Tokens.rounding.full
            color: Colours.colours.surfaceContainerLowest
            border.width: 1
            border.color: input.activeFocus ? Colours.colours.primary : Colours.colours.outlineVariant

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: Tokens.padding.large
                anchors.rightMargin: Tokens.padding.medium
                spacing: Tokens.spacing.medium

                CsIcon {
                    text: "search"
                    color: Colours.colours.onSurfaceVariant
                    fontStyle: Tokens.font.icon.medium
                }

                TextInput {
                    id: input

                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    color: Colours.colours.onSurface
                    font: Tokens.font.body.large
                    selectionColor: Colours.colours.primary
                    selectedTextColor: Colours.colours.onPrimary
                    clip: true
                    onTextChanged: root.query = text

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: input.text === ""
                        text: I18n.t("Поиск")
                        color: Colours.colours.onSurfaceVariant
                        font: Tokens.font.body.large
                    }
                }

                CsButton {
                    visible: input.text !== ""
                    icon: "close"
                    flat: true
                    onClicked: {
                        input.text = "";
                        input.forceActiveFocus();
                    }
                }
            }
        }

        Flickable {
            id: flick

            Layout.fillWidth: true
            Layout.fillHeight: true

            property bool doneFakeFlick: false

            function fadeShouldBeActive(isStart: bool): bool {
                if (contentHeight + bottomMargin < height && rebound.running && ((isStart ? verticalOvershoot > 0 : verticalOvershoot < 0)))
                    return false;
                if (isStart)
                    return visibleArea.yPosition > 0;
                return visibleArea.yPosition + visibleArea.heightRatio < 1;
            }

            clip: true
            contentWidth: width
            contentHeight: content.implicitHeight
            bottomMargin: Tokens.padding.large
            maximumFlickVelocity: 3000
            flickableDirection: Flickable.VerticalFlick
            boundsBehavior: Flickable.DragAndOvershootBounds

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

            TapHandler {
                onTapped: flick.focus = true
            }

            Timer {
                running: flick.doneFakeFlick
                interval: 10
                onTriggered: flick.doneFakeFlick = false
            }

            layer.enabled: true
            layer.effect: CsFadeMask {
                topOpacity: flick.fadeShouldBeActive(true) ? 0 : 1
                bottomOpacity: flick.fadeShouldBeActive(false) ? 0 : 1
            }

            ColumnLayout {
                id: content

                anchors.left: parent.left
                anchors.right: parent.right
                spacing: Tokens.spacing.extraSmall

                Text {
                    visible: root.items.length === 0
                    Layout.fillWidth: true
                    Layout.topMargin: Tokens.padding.medium
                    text: I18n.t("Ничего не найдено")
                    color: Colours.colours.onSurfaceVariant
                    font: Tokens.font.body.medium
                    wrapMode: Text.Wrap
                }

                Repeater {
                    model: root.items

                    delegate: Rectangle {
                        id: item

                        required property var modelData
                        required property int index

                        readonly property bool isCurrentPage: item.modelData.id === root.current
                        readonly property bool isCategoryStart: item.index === 0 || root.items[item.index - 1].category !== item.modelData.category
                        readonly property bool isCategoryEnd: item.index === root.items.length - 1 || root.items[item.index + 1].category !== item.modelData.category
                        readonly property int evenHeight: layout.implicitHeight + layout.anchors.margins * 2

                        Layout.fillWidth: true
                        Layout.topMargin: item.index !== 0 && item.isCategoryStart ? Tokens.spacing.medium : 0
                        implicitHeight: item.evenHeight % 2 === 0 ? item.evenHeight : item.evenHeight + 1
                        color: item.isCurrentPage ? Colours.colours.secondaryContainer : Colours.layer(Colours.colours.surfaceContainerHigh, 2)
                        topLeftRadius: item.isCurrentPage ? Tokens.rounding.extraLargeIncreased : item.isCategoryStart ? Tokens.rounding.extraLarge : Tokens.rounding.extraSmall
                        topRightRadius: item.isCurrentPage ? Tokens.rounding.extraLargeIncreased : item.isCategoryEnd ? Tokens.rounding.extraLarge : Tokens.rounding.extraSmall
                        bottomLeftRadius: item.isCurrentPage ? Tokens.rounding.extraLargeIncreased : item.isCategoryStart ? Tokens.rounding.extraLarge : Tokens.rounding.extraSmall
                        bottomRightRadius: item.isCurrentPage ? Tokens.rounding.extraLargeIncreased : item.isCategoryEnd ? Tokens.rounding.extraLarge : Tokens.rounding.extraSmall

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

                        Behavior on color {
                            ColorAnimation {
                                duration: Tokens.anim.durations.expressiveSlowEffects
                                easing: Tokens.anim.expressiveSlowEffects
                            }
                        }

                        CsStateLayer {
                            id: stateLayer

                            anchors.fill: parent
                            topLeftRadius: item.topLeftRadius
                            topRightRadius: item.topRightRadius
                            bottomLeftRadius: item.bottomLeftRadius
                            bottomRightRadius: item.bottomRightRadius
                            onClicked: root.selected(item.modelData.id)
                        }

                        RowLayout {
                            id: layout

                            anchors.fill: parent
                            anchors.margins: Tokens.padding.large
                            spacing: Tokens.spacing.medium

                            Rectangle {
                                Layout.fillHeight: true
                                Layout.topMargin: -1
                                Layout.bottomMargin: -1
                                implicitWidth: height
                                radius: Tokens.rounding.full
                                color: item.isCurrentPage ? Colours.colours.primary : Colours.colours.secondaryContainer

                                CsIcon {
                                    anchors.centerIn: parent
                                    anchors.verticalCenterOffset: 1
                                    text: item.modelData.icon
                                    color: item.isCurrentPage ? Colours.colours.onPrimary : Colours.colours.onSecondaryContainer
                                    fill: 1
                                    grade: 25
                                    fontStyle: Tokens.font.icon.medium
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 0

                                Text {
                                    Layout.fillWidth: true
                                    text: item.modelData.label
                                    color: Colours.colours.onSurface
                                    font: Tokens.font.body.medium
                                    wrapMode: Text.Wrap
                                    renderType: Text.NativeRendering
                                    textFormat: Text.PlainText

                                    Behavior on color {
                                        ColorAnimation {
                                            duration: Tokens.anim.durations.expressiveSlowEffects
                                            easing: Tokens.anim.expressiveSlowEffects
                                        }
                                    }
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: item.modelData.description
                                    color: Colours.colours.onSurfaceVariant
                                    font: Tokens.font.label.small
                                    wrapMode: Text.Wrap
                                    renderType: Text.NativeRendering
                                    textFormat: Text.PlainText

                                    Behavior on color {
                                        ColorAnimation {
                                            duration: Tokens.anim.durations.expressiveSlowEffects
                                            easing: Tokens.anim.expressiveSlowEffects
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
