// SPDX-License-Identifier: GPL-3.0-or-later
//
// Benchmark results: one table with status badges and row actions; collapses
// to a narrow two-line list when the content area is too small.

import QtQuick
import QtQuick.Layouts
import Caelestia.Config

ColumnLayout {
    id: root

    property var results: []
    property bool busy: false
    property int openMenuIndex: -1

    Layout.fillWidth: true
    spacing: 0

    readonly property bool wide: root.width >= Tokens.font.body.medium.pointSize * 58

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

    function totalCount() {
        return (root.results || []).length;
    }

    // Header (wide only).
    Rectangle {
        visible: root.wide && root.totalCount() > 0
        Layout.fillWidth: true
        implicitHeight: Tokens.font.label.small.pointSize * 2.6
        radius: Tokens.rounding.small
        color: Colours.layer(Colours.colours.surfaceContainerHigh, 1)

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: Tokens.padding.medium
            anchors.rightMargin: Tokens.padding.small
            spacing: Tokens.spacing.small

            Text { Layout.fillWidth: true; Layout.preferredWidth: Tokens.font.label.small.pointSize * 16; text: I18n.t("Канал"); color: Colours.colours.onSurfaceVariant; font: Tokens.font.label.small; elide: Text.ElideRight }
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
    }

    Repeater {
        model: root.results

        delegate: ColumnLayout {
            id: rowRoot

            required property var modelData
            required property int index

            readonly property var r: rowRoot.modelData
            readonly property bool menuOpen: root.openMenuIndex === rowRoot.index

            Layout.fillWidth: true
            spacing: 0

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: (root.wide ? wideRow.implicitHeight : narrowRow.implicitHeight) + Tokens.padding.medium * 2
                radius: Tokens.rounding.medium
                color: rowMouse.containsMouse || rowRoot.menuOpen
                    ? Colours.layer(Colours.colours.surfaceContainerHigh, 2)
                    : "transparent"

                MouseArea {
                    id: rowMouse

                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onClicked: mouse => {
                        if (mouse.button === Qt.RightButton) {
                            root.openMenuIndex = rowRoot.menuOpen ? -1 : rowRoot.index;
                        } else {
                            root.openMenuIndex = -1;
                        }
                    }
                }

                RowLayout {
                    id: wideRow

                    visible: root.wide
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: Tokens.padding.medium
                    anchors.rightMargin: Tokens.padding.small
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
                                text: rowRoot.r.isDirect ? "lan" : "vpn_lock"
                                color: rowRoot.r.isDirect ? Colours.colours.tertiary : Colours.colours.primary
                                fontStyle: Tokens.font.icon.small
                            }

                            Text {
                                Layout.fillWidth: true
                                Layout.alignment: Qt.AlignVCenter
                                text: rowRoot.r.name || rowRoot.r.targetId
                                color: Colours.colours.onSurface
                                font: Tokens.font.body.medium
                                elide: Text.ElideRight
                            }
                        }

                        Text {
                            visible: rowRoot.r.error !== ""
                            Layout.fillWidth: true
                            text: rowRoot.r.error
                            color: Colours.colours.error
                            font: Tokens.font.label.small
                            elide: Text.ElideRight
                        }
                    }

                    Rectangle {
                        Layout.preferredWidth: Tokens.font.label.small.pointSize * 4.2
                        Layout.preferredHeight: badgeText.implicitHeight + Tokens.padding.extraSmall * 2
                        radius: Tokens.rounding.full
                        color: root.statusBg(rowRoot.r.status)

                        Text {
                            id: badgeText
                            anchors.centerIn: parent
                            text: root.statusLabel(rowRoot.r.status)
                            color: root.statusFg(rowRoot.r.status)
                            font: Tokens.font.label.small
                        }
                    }

                    Text { Layout.preferredWidth: Tokens.font.label.small.pointSize * 3.4; horizontalAlignment: Text.AlignRight; text: root.fmt(rowRoot.r.score); color: Colours.colours.onSurface; font: Tokens.font.label.medium }
                    Text { Layout.preferredWidth: Tokens.font.label.small.pointSize * 4.6; horizontalAlignment: Text.AlignRight; text: root.fmt(rowRoot.r.down); color: Colours.colours.onSurface; font: Tokens.font.label.medium }
                    Text { Layout.preferredWidth: Tokens.font.label.small.pointSize * 4.6; horizontalAlignment: Text.AlignRight; text: root.fmt(rowRoot.r.up); color: Colours.colours.onSurface; font: Tokens.font.label.medium }
                    Text { Layout.preferredWidth: Tokens.font.label.small.pointSize * 3.6; horizontalAlignment: Text.AlignRight; text: root.fmt(rowRoot.r.ping, 0); color: Colours.colours.onSurface; font: Tokens.font.label.medium }
                    Text { Layout.preferredWidth: Tokens.font.label.small.pointSize * 3.8; horizontalAlignment: Text.AlignRight; text: root.fmt(rowRoot.r.jitter, 1); color: Colours.colours.onSurface; font: Tokens.font.label.medium }
                    Text { Layout.preferredWidth: Tokens.font.label.small.pointSize * 3.0; horizontalAlignment: Text.AlignRight; text: root.fmt(rowRoot.r.loss, 1); color: Colours.colours.onSurface; font: Tokens.font.label.medium }
                    Text { Layout.preferredWidth: Tokens.font.label.small.pointSize * 3.0; horizontalAlignment: Text.AlignRight; text: root.fmt(rowRoot.r.ttfb, 0); color: Colours.colours.onSurface; font: Tokens.font.label.medium }

                    RowLayout {
                        Layout.preferredWidth: Tokens.font.label.small.pointSize * 5.5
                        spacing: 0

                        CsButton {
                            icon: "play_arrow"
                            flat: true
                            enabled: !root.busy
                            onClicked: App.runSingle(rowRoot.r.targetId)
                        }

                        CsButton {
                            icon: "more_vert"
                            flat: true
                            onClicked: root.openMenuIndex = rowRoot.menuOpen ? -1 : rowRoot.index
                        }
                    }
                }

                ColumnLayout {
                    id: narrowRow

                    visible: !root.wide
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: Tokens.padding.medium
                    anchors.rightMargin: Tokens.padding.medium
                    spacing: Tokens.spacing.extraSmall

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Tokens.spacing.small

                        CsIcon {
                            text: rowRoot.r.isDirect ? "lan" : "vpn_lock"
                            color: rowRoot.r.isDirect ? Colours.colours.tertiary : Colours.colours.primary
                            fontStyle: Tokens.font.icon.small
                        }

                        Text {
                            Layout.fillWidth: true
                            text: rowRoot.r.name || rowRoot.r.targetId
                            color: Colours.colours.onSurface
                            font: Tokens.font.body.medium
                            elide: Text.ElideRight
                        }

                        Rectangle {
                            Layout.preferredWidth: badgeText2.implicitWidth + Tokens.padding.small * 2
                            Layout.preferredHeight: badgeText2.implicitHeight + Tokens.padding.extraSmall * 2
                            radius: Tokens.rounding.full
                            color: root.statusBg(rowRoot.r.status)

                            Text {
                                id: badgeText2
                                anchors.centerIn: parent
                                text: root.statusLabel(rowRoot.r.status)
                                color: root.statusFg(rowRoot.r.status)
                                font: Tokens.font.label.small
                            }
                        }

                        Text {
                            text: I18n.t("Оценка") + " " + root.fmt(rowRoot.r.score)
                            color: Colours.colours.onSurface
                            font: Tokens.font.label.medium
                        }

                        CsButton {
                            icon: "play_arrow"
                            flat: true
                            enabled: !root.busy
                            onClicked: App.runSingle(rowRoot.r.targetId)
                        }

                        CsButton {
                            icon: "more_vert"
                            flat: true
                            onClicked: root.openMenuIndex = rowRoot.menuOpen ? -1 : rowRoot.index
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        text: `${I18n.t("Загрузка")} ${root.fmt(rowRoot.r.down)} · ${I18n.t("Отдача")} ${root.fmt(rowRoot.r.up)} ${I18n.t("Мбит/с")} · ${I18n.t("Пинг")} ${root.fmt(rowRoot.r.ping, 0)} ${I18n.t("мс")} · ${I18n.t("Джиттер")} ${root.fmt(rowRoot.r.jitter, 1)} ${I18n.t("мс")}`
                        color: Colours.colours.onSurfaceVariant
                        font: Tokens.font.label.small
                        wrapMode: Text.Wrap
                    }

                    Text {
                        Layout.fillWidth: true
                        text: `${I18n.t("Потери")} ${root.fmt(rowRoot.r.loss, 1)}% · ${I18n.t("TTFB")} ${root.fmt(rowRoot.r.ttfb, 0)} ${I18n.t("мс")}`
                        color: Colours.colours.onSurfaceVariant
                        font: Tokens.font.label.small
                    }

                    Text {
                        visible: rowRoot.r.error !== ""
                        Layout.fillWidth: true
                        text: rowRoot.r.error
                        color: Colours.colours.error
                        font: Tokens.font.label.small
                        wrapMode: Text.Wrap
                    }
                }
            }

            // Inline row context menu.
            Rectangle {
                visible: rowRoot.menuOpen
                Layout.fillWidth: true
                Layout.preferredWidth: Math.min(root.width, Tokens.font.body.medium.pointSize * 30)
                Layout.alignment: Qt.AlignRight
                implicitHeight: ctxCol.implicitHeight + Tokens.padding.small * 2
                radius: Tokens.rounding.medium
                color: Colours.colours.surfaceContainerHighest
                border.width: 1
                border.color: Colours.colours.outlineVariant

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
                            App.runSingle(rowRoot.r.targetId);
                        }
                    }

                    CsButton {
                        Layout.fillWidth: true
                        text: I18n.t("Подробнее")
                        icon: "insights"
                        flat: true
                        onClicked: {
                            root.openMenuIndex = -1;
                            App.profileId = rowRoot.r.targetId;
                            App.setStatsTab("provider");
                            App.page = "stats";
                        }
                    }

                    CsButton {
                        Layout.fillWidth: true
                        text: App.selectedIds.indexOf(rowRoot.r.targetId) >= 0
                            ? I18n.t("Скрыть канал")
                            : I18n.t("Показать канал")
                        icon: App.selectedIds.indexOf(rowRoot.r.targetId) >= 0 ? "visibility_off" : "visibility"
                        flat: true
                        onClicked: {
                            root.openMenuIndex = -1;
                            App.toggleChannel(rowRoot.r.targetId);
                        }
                    }
                }
            }
        }
    }
}
