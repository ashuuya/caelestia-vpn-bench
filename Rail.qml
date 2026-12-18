// SPDX-License-Identifier: GPL-3.0-or-later
//
// Left navigation: a Nexus SearchBar above one segmented list of connected
// rows (ConnectedRect, 2 px gaps), with no card wrappers or icon tiles.

import QtQuick
import QtQuick.Layouts
import Caelestia.Config

Item {
    id: root

    property string current: "bench"
    property string query: ""

    signal selected(string id)

    readonly property var allItems: [
        { id: "bench", icon: "speed", label: I18n.t("Замер"), description: I18n.t("Скорость, пинг и качество VPN") },
        { id: "stats", icon: "bar_chart", label: I18n.t("Статистика"), description: I18n.t("Рейтинг, история и сравнение") },
        { id: "settings", icon: "settings", label: I18n.t("Настройки"), description: I18n.t("Параметры замера и приложения") }
    ]
    readonly property var items: {
        const q = root.query.trim().toLowerCase();
        if (q === "")
            return root.allItems;
        return root.allItems.filter(item => {
            const haystack = (item.label + " " + item.description + " " + item.id).toLowerCase();
            return haystack.indexOf(q) >= 0;
        });
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: Tokens.spacing.large

        // SearchBar, same layout as Caelestia Nexus NavPane: separate control
        // above the list, pill-shaped, with clear IconButton.Text (clear icon).
        Rectangle {
            id: searchBar

            Layout.fillWidth: true
            implicitHeight: Math.max(Tokens.font.body.large.pointSize * 1.5, Tokens.font.body.large.pointSize) + Tokens.padding.large * 2
            radius: Tokens.rounding.full
            color: Colours.colours.surfaceContainerLowest
            border.width: Tokens.spacing.extraSmall / 2
            border.color: searchInput.activeFocus ? Colours.colours.primary : Colours.colours.outlineVariant

            RowLayout {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: Tokens.padding.largeIncreased
                anchors.rightMargin: Tokens.padding.medium
                spacing: Tokens.spacing.medium

                CsIcon {
                    Layout.alignment: Qt.AlignVCenter
                    text: "search"
                    fill: 1
                    color: searchInput.activeFocus ? Colours.colours.primary : Colours.colours.onSurfaceVariant
                    fontStyle: Tokens.font.icon.medium
                }

                Item {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    implicitHeight: searchInput.implicitHeight

                    TextInput {
                        id: searchInput

                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.query
                        color: Colours.colours.onSurface
                        selectionColor: Colours.colours.primary
                        selectedTextColor: Colours.colours.onPrimary
                        font: Tokens.font.body.large
                        clip: true
                        onTextChanged: {
                            if (root.query !== text)
                                root.query = text;
                        }
                        Keys.onEscapePressed: {
                            text = "";
                            root.query = "";
                            focus = false;
                        }
                    }

                    Text {
                        anchors.left: searchInput.left
                        anchors.verticalCenter: searchInput.verticalCenter
                        visible: searchInput.text === ""
                        text: I18n.t("Поиск")
                        color: Colours.colours.onSurfaceVariant
                        font: Tokens.font.body.large
                    }
                }

                CsButton {
                    id: clearButton

                    visible: searchInput.text !== ""
                    Layout.alignment: Qt.AlignVCenter
                    icon: "clear"
                    flat: true
                    foreground: Colours.colours.onSurfaceVariant
                    onClicked: {
                        searchInput.text = "";
                        root.query = "";
                        searchInput.forceActiveFocus();
                    }
                }
            }
        }

        // One segmented list under the SearchBar, matching Nexus settings rows.
        Flickable {
            id: flick

            readonly property bool fadeTop: contentY > 0
            readonly property bool fadeBottom: contentHeight > height && contentY + height < contentHeight

            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: width
            contentHeight: content.implicitHeight
            bottomMargin: Tokens.padding.large
            clip: true
            flickableDirection: Flickable.VerticalFlick
            boundsBehavior: Flickable.DragAndOvershootBounds
            maximumFlickVelocity: 3000

            layer.enabled: true
            layer.effect: CsFadeMask {
                topOpacity: flick.fadeTop ? 0 : 1
                bottomOpacity: flick.fadeBottom ? 0 : 1
            }

            TapHandler {
                onTapped: flick.forceActiveFocus()
            }

            ColumnLayout {
                id: content

                x: 0
                width: flick.width
                spacing: Tokens.spacing.extraSmall / 2

                Text {
                    visible: root.items.length === 0
                    Layout.fillWidth: true
                    Layout.topMargin: Tokens.spacing.medium
                    Layout.leftMargin: Tokens.padding.small
                    text: I18n.t("Ничего не найдено")
                    color: Colours.colours.onSurfaceVariant
                    font: Tokens.font.body.medium
                    wrapMode: Text.Wrap
                }

                Repeater {
                    model: root.items

                    delegate: ConnectedRect {
                        id: navRow

                        required property var modelData
                        required property int index
                        readonly property bool currentPage: root.current === navRow.modelData.id

                        Layout.fillWidth: true
                        first: navRow.index === 0
                        last: navRow.index === root.items.length - 1
                        color: navRow.currentPage
                            ? Colours.colours.secondaryContainer
                            : Colours.layer(Colours.colours.surfaceContainer, 1)
                        implicitHeight: rowLayout.implicitHeight + Tokens.padding.medium * 2

                        CsStateLayer {
                            anchors.fill: parent
                            topLeftRadius: navRow.topLeftRadius
                            topRightRadius: navRow.topRightRadius
                            bottomLeftRadius: navRow.bottomLeftRadius
                            bottomRightRadius: navRow.bottomRightRadius
                            color: navRow.currentPage ? Colours.colours.onSecondaryContainer : Colours.colours.onSurface
                            onClicked: root.selected(navRow.modelData.id)
                        }

                        RowLayout {
                            id: rowLayout

                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.leftMargin: Tokens.padding.largeIncreased
                            anchors.rightMargin: Tokens.padding.medium
                            spacing: Tokens.spacing.medium

                            CsIcon {
                                Layout.alignment: Qt.AlignVCenter
                                text: navRow.modelData.icon
                                fill: 1
                                color: navRow.currentPage ? Colours.colours.onSecondaryContainer : Colours.colours.onSurfaceVariant
                                fontStyle: Tokens.font.icon.medium
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 0

                                Text {
                                    Layout.fillWidth: true
                                    text: navRow.modelData.label
                                    color: navRow.currentPage ? Colours.colours.onSecondaryContainer : Colours.colours.onSurface
                                    font: Tokens.font.body.small
                                    wrapMode: Text.Wrap
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: navRow.modelData.description
                                    color: navRow.currentPage ? Colours.colours.onSecondaryContainer : Colours.colours.outline
                                    font: Tokens.font.label.small
                                    wrapMode: Text.Wrap
                                }
                            }

                            CsIcon {
                                Layout.alignment: Qt.AlignVCenter
                                text: "chevron_right"
                                fill: 1
                                color: navRow.currentPage ? Colours.colours.onSecondaryContainer : Colours.colours.onSurfaceVariant
                                fontStyle: Tokens.font.icon.medium
                            }
                        }
                    }
                }
            }
        }
    }
}
