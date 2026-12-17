// SPDX-License-Identifier: GPL-3.0-or-later
//
// Benchmark results as a Nexus segmented list: connected rows, 2 px gaps,
// hover/clip per row, wide table or narrow stacked content.

import QtQuick
import QtQuick.Layouts
import Caelestia.Config

ColumnLayout {
    id: root

    property var results: []
    property bool busy: false
    property int openMenuIndex: -1

    Layout.fillWidth: true
    spacing: Tokens.spacing.extraSmall

    readonly property bool wide: root.width >= Tokens.font.label.small.pointSize * 56

    function fmt(value, digits) {
        if (value === null || value === undefined)
            return "—";
        const n = Number(value);
        if (!isFinite(n) || n === 0)
            return "—";
        return n.toFixed(digits === undefined ? 1 : digits);
    }

    function statusLabel(status) {
        if (status === "ok")
            return I18n.t("Успешно");
        if (status === "skipped")
            return I18n.t("Пропущено");
        if (status === "timeout")
            return I18n.t("Таймаут");
        return I18n.t("Отказ");
    }

    function statusBg(status) {
        if (status === "ok")
            return Colours.colours.tertiaryContainer;
        if (status === "skipped")
            return Colours.colours.secondaryContainer;
        return Colours.colours.errorContainer;
    }

    function statusFg(status) {
        if (status === "ok")
            return Colours.colours.onTertiaryContainer;
        if (status === "skipped")
            return Colours.colours.onSecondaryContainer;
        return Colours.colours.onErrorContainer;
    }

    // Header labels (not a list row).
    RowLayout {
        visible: root.wide && (root.results || []).length > 0
        Layout.fillWidth: true
        Layout.leftMargin: Tokens.padding.largeIncreased
        Layout.rightMargin: Tokens.padding.largeIncreased
        spacing: Tokens.spacing.small

        Text { Layout.fillWidth: true; Layout.preferredWidth: Tokens.font.label.small.pointSize * 16; text: I18n.t("Канал"); color: Colours.colours.onSurfaceVariant; font: Tokens.font.label.small; wrapMode: Text.Wrap }
        Text { Layout.preferredWidth: Tokens.font.label.small.pointSize * 4.2; text: I18n.t("Статус"); color: Colours.colours.onSurfaceVariant; font: Tokens.font.label.small }
        Text { Layout.preferredWidth: Tokens.font.label.small.pointSize * 3.4; horizontalAlignment: Text.AlignRight; text: I18n.t("Оценка"); color: Colours.colours.onSurfaceVariant; font: Tokens.font.label.small }
        Text { Layout.preferredWidth: Tokens.font.label.small.pointSize * 4.6; horizontalAlignment: Text.AlignRight; text: I18n.t("Загрузка"); color: Colours.colours.onSurfaceVariant; font: Tokens.font.label.small }
        Text { Layout.preferredWidth: Tokens.font.label.small.pointSize * 4.6; horizontalAlignment: Text.AlignRight; text: I18n.t("Отдача"); color: Colours.colours.onSurfaceVariant; font: Tokens.font.label.small }
        Text { Layout.preferredWidth: Tokens.font.label.small.pointSize * 3.6; horizontalAlignment: Text.AlignRight; text: I18n.t("Пинг"); color: Colours.colours.onSurfaceVariant; font: Tokens.font.label.small }
        Text { Layout.preferredWidth: Tokens.font.label.small.pointSize * 3.8; horizontalAlignment: Text.AlignRight; text: I18n.t("Джиттер"); color: Colours.colours.onSurfaceVariant; font: Tokens.font.label.small }
        Text { Layout.preferredWidth: Tokens.font.label.small.pointSize * 3.0; horizontalAlignment: Text.AlignRight; text: I18n.t("Потери"); color: Colours.colours.onSurfaceVariant; font: Tokens.font.label.small }
        Text { Layout.preferredWidth: Tokens.font.label.small.pointSize * 3.0; horizontalAlignment: Text.AlignRight; text: I18n.t("TTFB"); color: Colours.colours.onSurfaceVariant; font: Tokens.font.label.small }
        Item { Layout.preferredWidth: Tokens.font.label.small.pointSize * 5.5 }
    }

    SegmentedList {
        Repeater {
            model: root.results || []

            delegate: ColumnLayout {
                id: rowWrap

                required property var modelData
                required property int index

                readonly property var r: rowWrap.modelData
                readonly property bool menuOpen: root.openMenuIndex === rowWrap.index

                Layout.fillWidth: true
                spacing: Tokens.spacing.extraSmall / 2

                ConnectedRect {
                    id: rowRect

                    Layout.fillWidth: true
                    first: rowWrap.index === 0
                    last: rowWrap.index === (root.results || []).length - 1
                    implicitHeight: (root.wide ? wideRow.implicitHeight : narrowRow.implicitHeight) + Tokens.padding.medium * 2

                    CsStateLayer {
                        anchors.fill: parent
                        topLeftRadius: rowRect.topLeftRadius
                        topRightRadius: rowRect.topRightRadius
                        bottomLeftRadius: rowRect.bottomLeftRadius
                        bottomRightRadius: rowRect.bottomRightRadius
                        onClicked: root.openMenuIndex = -1
                    }

                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.RightButton
                        onClicked: root.openMenuIndex = rowWrap.menuOpen ? -1 : rowWrap.index
                    }

                    RowLayout {
                        id: wideRow

                        visible: root.wide
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: Tokens.padding.largeIncreased
                        anchors.rightMargin: Tokens.padding.medium
                        spacing: Tokens.spacing.small

                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.preferredWidth: Tokens.font.label.small.pointSize * 16
                            spacing: 0

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: Tokens.spacing.extraSmall

                                CsIcon {
                                    Layout.alignment: Qt.AlignVCenter
                                    text: rowWrap.r.isDirect ? "lan" : "vpn_lock"
                                    color: rowWrap.r.isDirect ? Colours.colours.tertiary : Colours.colours.primary
                                    fontStyle: Tokens.font.icon.small
                                }

                                Text {
                                    Layout.fillWidth: true
                                    Layout.alignment: Qt.AlignVCenter
                                    text: rowWrap.r.name || rowWrap.r.targetId
                                    color: Colours.colours.onSurface
                                    font: Tokens.font.body.medium
                                    wrapMode: Text.Wrap
                                }
                            }

                            Text {
                                visible: rowWrap.r.error !== ""
                                Layout.fillWidth: true
                                text: rowWrap.r.error
                                color: Colours.colours.error
                                font: Tokens.font.label.small
                                wrapMode: Text.Wrap
                            }
                        }

                        Rectangle {
                            Layout.preferredWidth: Tokens.font.label.small.pointSize * 4.2
                            Layout.preferredHeight: badgeText.implicitHeight + Tokens.padding.extraSmall * 2
                            radius: Tokens.rounding.full
                            color: root.statusBg(rowWrap.r.status)

                            Text {
                                id: badgeText
                                anchors.centerIn: parent
                                text: root.statusLabel(rowWrap.r.status)
                                color: root.statusFg(rowWrap.r.status)
                                font: Tokens.font.label.small
                            }
                        }

                        Text { Layout.preferredWidth: Tokens.font.label.small.pointSize * 3.4; horizontalAlignment: Text.AlignRight; text: root.fmt(rowWrap.r.score); color: Colours.colours.onSurface; font: Tokens.font.label.medium }
                        Text { Layout.preferredWidth: Tokens.font.label.small.pointSize * 4.6; horizontalAlignment: Text.AlignRight; text: root.fmt(rowWrap.r.down); color: Colours.colours.onSurface; font: Tokens.font.label.medium }
                        Text { Layout.preferredWidth: Tokens.font.label.small.pointSize * 4.6; horizontalAlignment: Text.AlignRight; text: root.fmt(rowWrap.r.up); color: Colours.colours.onSurface; font: Tokens.font.label.medium }
                        Text { Layout.preferredWidth: Tokens.font.label.small.pointSize * 3.6; horizontalAlignment: Text.AlignRight; text: root.fmt(rowWrap.r.ping, 0); color: Colours.colours.onSurface; font: Tokens.font.label.medium }
                        Text { Layout.preferredWidth: Tokens.font.label.small.pointSize * 3.8; horizontalAlignment: Text.AlignRight; text: root.fmt(rowWrap.r.jitter, 1); color: Colours.colours.onSurface; font: Tokens.font.label.medium }
                        Text { Layout.preferredWidth: Tokens.font.label.small.pointSize * 3.0; horizontalAlignment: Text.AlignRight; text: root.fmt(rowWrap.r.loss, 1); color: Colours.colours.onSurface; font: Tokens.font.label.medium }
                        Text { Layout.preferredWidth: Tokens.font.label.small.pointSize * 3.0; horizontalAlignment: Text.AlignRight; text: root.fmt(rowWrap.r.ttfb, 0); color: Colours.colours.onSurface; font: Tokens.font.label.medium }

                        RowLayout {
                            Layout.preferredWidth: Tokens.font.label.small.pointSize * 5.5
                            spacing: 0

                            CsButton {
                                icon: "play_arrow"
                                flat: true
                                enabled: !root.busy
                                onClicked: App.runSingle(rowWrap.r.targetId)
                            }

                            CsButton {
                                icon: "more_vert"
                                flat: true
                                onClicked: root.openMenuIndex = rowWrap.menuOpen ? -1 : rowWrap.index
                            }
                        }
                    }

                    ColumnLayout {
                        id: narrowRow

                        visible: !root.wide
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: Tokens.padding.largeIncreased
                        anchors.rightMargin: Tokens.padding.largeIncreased
                        spacing: Tokens.spacing.extraSmall

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: Tokens.spacing.small

                            CsIcon {
                                text: rowWrap.r.isDirect ? "lan" : "vpn_lock"
                                color: rowWrap.r.isDirect ? Colours.colours.tertiary : Colours.colours.primary
                                fontStyle: Tokens.font.icon.small
                            }

                            Text {
                                Layout.fillWidth: true
                                text: rowWrap.r.name || rowWrap.r.targetId
                                color: Colours.colours.onSurface
                                font: Tokens.font.body.medium
                                wrapMode: Text.Wrap
                            }

                            Rectangle {
                                Layout.preferredWidth: badgeText2.implicitWidth + Tokens.padding.small * 2
                                Layout.preferredHeight: badgeText2.implicitHeight + Tokens.padding.extraSmall * 2
                                radius: Tokens.rounding.full
                                color: root.statusBg(rowWrap.r.status)

                                Text {
                                    id: badgeText2
                                    anchors.centerIn: parent
                                    text: root.statusLabel(rowWrap.r.status)
                                    color: root.statusFg(rowWrap.r.status)
                                    font: Tokens.font.label.small
                                }
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: Tokens.spacing.small

                            Text {
                                Layout.fillWidth: true
                                text: I18n.t("Оценка") + " " + root.fmt(rowWrap.r.score)
                                color: Colours.colours.onSurface
                                font: Tokens.font.label.medium
                                wrapMode: Text.Wrap
                            }

                            CsButton {
                                icon: "play_arrow"
                                flat: true
                                enabled: !root.busy
                                onClicked: App.runSingle(rowWrap.r.targetId)
                            }

                            CsButton {
                                icon: "more_vert"
                                flat: true
                                onClicked: root.openMenuIndex = rowWrap.menuOpen ? -1 : rowWrap.index
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: `${I18n.t("Загрузка")} ${root.fmt(rowWrap.r.down)} · ${I18n.t("Отдача")} ${root.fmt(rowWrap.r.up)} ${I18n.t("Мбит/с")} · ${I18n.t("Пинг")} ${root.fmt(rowWrap.r.ping, 0)} ${I18n.t("мс")} · ${I18n.t("Джиттер")} ${root.fmt(rowWrap.r.jitter, 1)} ${I18n.t("мс")}`
                            color: Colours.colours.onSurfaceVariant
                            font: Tokens.font.label.small
                            wrapMode: Text.Wrap
                        }

                        Text {
                            Layout.fillWidth: true
                            text: `${I18n.t("Потери")} ${root.fmt(rowWrap.r.loss, 1)}% · ${I18n.t("TTFB")} ${root.fmt(rowWrap.r.ttfb, 0)} ${I18n.t("мс")}`
                            color: Colours.colours.onSurfaceVariant
                            font: Tokens.font.label.small
                            wrapMode: Text.Wrap
                        }

                        Text {
                            visible: rowWrap.r.error !== ""
                            Layout.fillWidth: true
                            text: rowWrap.r.error
                            color: Colours.colours.error
                            font: Tokens.font.label.small
                            wrapMode: Text.Wrap
                        }
                    }
                }

                // Inline row context menu.
                ConnectedRect {
                    visible: rowWrap.menuOpen
                    Layout.fillWidth: true
                    Layout.preferredWidth: Math.min(root.width, Tokens.font.body.medium.pointSize * 30)
                    Layout.alignment: Qt.AlignRight
                    implicitHeight: ctxCol.implicitHeight + Tokens.padding.small * 2

                    ColumnLayout {
                        id: ctxCol

                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: Tokens.padding.small
                        spacing: Tokens.spacing.extraSmall

                        CsButton {
                            Layout.fillWidth: true
                            text: I18n.t("Только этот")
                            icon: "play_arrow"
                            flat: true
                            enabled: !root.busy
                            onClicked: {
                                root.openMenuIndex = -1;
                                App.runSingle(rowWrap.r.targetId);
                            }
                        }

                        CsButton {
                            Layout.fillWidth: true
                            text: I18n.t("Подробнее")
                            icon: "insights"
                            flat: true
                            onClicked: {
                                root.openMenuIndex = -1;
                                App.profileId = rowWrap.r.targetId;
                                App.setStatsTab("provider");
                                App.page = "stats";
                            }
                        }

                        CsButton {
                            Layout.fillWidth: true
                            text: App.selectedIds.indexOf(rowWrap.r.targetId) >= 0
                                ? I18n.t("Скрыть канал")
                                : I18n.t("Показать канал")
                            icon: App.selectedIds.indexOf(rowWrap.r.targetId) >= 0 ? "visibility_off" : "visibility"
                            flat: true
                            onClicked: {
                                root.openMenuIndex = -1;
                                App.toggleChannel(rowWrap.r.targetId);
                            }
                        }
                    }
                }
            }
        }
    }
}
