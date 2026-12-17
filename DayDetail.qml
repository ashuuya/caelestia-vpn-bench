// SPDX-License-Identifier: GPL-3.0-or-later
//
// Detail of one selected day: totals, median-by-provider or all-runs table as
// Nexus segmented lists, with wrapped content for narrow widths.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Caelestia.Config

Card {
    id: root

    property string day: ""
    property var detail: ({})
    property var runs: []
    property string mode: "median"

    signal closed()

    readonly property var providers: root.detail.providers || []
    readonly property bool hasData: root.providers.length > 0 || (root.runs || []).length > 0
    readonly property bool wide: root.width >= Tokens.font.label.small.pointSize * 46
    readonly property bool hasDetail: root.day !== "" && !!root.detail && Object.keys(root.detail).length > 0

    function fmt(value, digits) {
        if (value === null || value === undefined)
            return "—";
        const n = Number(value);
        if (!isFinite(n))
            return "—";
        return n.toFixed(digits === undefined ? 1 : digits);
    }

    function fmtDay(day) {
        if (!day)
            return "—";
        const s = String(day);
        if (/^\d{4}-\d{2}-\d{2}/.test(s))
            return `${s.slice(8, 10)}.${s.slice(5, 7)}.${s.slice(0, 4)}`;
        return s;
    }

    function runTime(ts) {
        if (!ts)
            return "—";
        const s = String(ts);
        return s.length >= 19 ? s.slice(11, 19) : s;
    }

    function runError(status) {
        return I18n.t("Ошибка: {e}").replace("{e}", String(status || "—"));
    }

    ColumnLayout {
        visible: !root.hasDetail
        Layout.fillWidth: true
        spacing: Tokens.spacing.extraSmall

        Text {
            Layout.fillWidth: true
            text: I18n.t("Выберите день на карте")
            color: Colours.colours.onSurfaceVariant
            font: Tokens.font.body.medium
            wrapMode: Text.Wrap
        }
    }

    ColumnLayout {
        visible: root.hasDetail
        Layout.fillWidth: true
        spacing: Tokens.spacing.medium

        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.small

            Text {
                Layout.fillWidth: true
                text: root.fmtDay(root.day)
                color: Colours.colours.onSurface
                font: Tokens.font.title.small
                wrapMode: Text.Wrap
            }

            Text {
                Layout.alignment: Qt.AlignVCenter
                text: "· " + I18n.t("{n} зам.").replace("{n}", root.fmt(root.detail.runs, 0))
                color: Colours.colours.onSurfaceVariant
                font: Tokens.font.label.medium
                wrapMode: Text.Wrap
            }

            CsSegmentedButtons {
                Layout.alignment: Qt.AlignVCenter
                options: [
                    { value: "median", text: I18n.t("Медиана") },
                    { value: "runs", text: I18n.t("Все замеры") }
                ]
                value: root.mode
                onSelected: value => root.mode = value
            }

            CsButton {
                id: closeButton

                Layout.alignment: Qt.AlignVCenter
                icon: "close"
                flat: true
                onClicked: root.closed()

                ToolTip {
                    id: closeTip
                    visible: closeButton.hovered
                    delay: 450
                    text: I18n.t("Закрыть")
                    background: Rectangle {
                        color: Colours.colours.inverseSurface
                        radius: Tokens.rounding.medium
                    }
                    contentItem: Text {
                        text: closeTip.text
                        color: Colours.colours.inverseOnSurface
                        font: Tokens.font.label.small
                        wrapMode: Text.Wrap
                    }
                }
            }
        }

        GridLayout {
            Layout.fillWidth: true
            columns: root.width >= Tokens.font.body.medium.pointSize * 36 ? 4 : 2
            columnSpacing: Tokens.spacing.medium
            rowSpacing: Tokens.spacing.small

            Repeater {
                model: [
                    { label: I18n.t("↓ медиана"), value: root.detail.down !== null && root.detail.down !== undefined ? root.fmt(root.detail.down) + " " + I18n.t("Мбит/с") : "—" },
                    { label: I18n.t("↑ медиана"), value: root.detail.up !== null && root.detail.up !== undefined ? root.fmt(root.detail.up) + " " + I18n.t("Мбит/с") : "—" },
                    { label: I18n.t("пинг"), value: root.detail.ping !== null && root.detail.ping !== undefined ? root.fmt(root.detail.ping) + " " + I18n.t("мс") : "—" },
                    { label: I18n.t("балл"), value: root.fmt(root.detail.score) }
                ]

                delegate: ColumnLayout {
                    id: totalCell

                    required property var modelData

                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignTop
                    spacing: 0

                    Text {
                        Layout.fillWidth: true
                        text: totalCell.modelData.label
                        color: Colours.colours.onSurfaceVariant
                        font: Tokens.font.label.small
                        wrapMode: Text.Wrap
                    }

                    Text {
                        Layout.fillWidth: true
                        text: totalCell.modelData.value
                        color: Colours.colours.onSurface
                        font: Tokens.font.title.small
                        wrapMode: Text.Wrap
                    }
                }
            }
        }

        Text {
            visible: !root.hasData
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            Layout.topMargin: Tokens.spacing.small
            Layout.bottomMargin: Tokens.spacing.small
            text: I18n.t("Данных за этот день нет")
            color: Colours.colours.onSurfaceVariant
            font: Tokens.font.body.medium
            wrapMode: Text.Wrap
        }

        // --- Median by provider ------------------------------------------------
        ColumnLayout {
            visible: root.mode === "median" && root.providers.length > 0
            Layout.fillWidth: true
            spacing: Tokens.spacing.extraSmall

            RowLayout {
                visible: root.wide
                Layout.fillWidth: true
                Layout.leftMargin: Tokens.padding.largeIncreased
                Layout.rightMargin: Tokens.padding.largeIncreased
                spacing: Tokens.spacing.small

                Text { Layout.fillWidth: true; text: I18n.t("Провайдер"); color: Colours.colours.onSurfaceVariant; font: Tokens.font.label.small; wrapMode: Text.Wrap }
                Text { Layout.preferredWidth: Tokens.font.label.small.pointSize * 4.4; horizontalAlignment: Text.AlignRight; text: "↓"; color: Colours.colours.onSurfaceVariant; font: Tokens.font.label.small }
                Text { Layout.preferredWidth: Tokens.font.label.small.pointSize * 4.4; horizontalAlignment: Text.AlignRight; text: "↑"; color: Colours.colours.onSurfaceVariant; font: Tokens.font.label.small }
                Text { Layout.preferredWidth: Tokens.font.label.small.pointSize * 4.4; horizontalAlignment: Text.AlignRight; text: I18n.t("пинг"); color: Colours.colours.onSurfaceVariant; font: Tokens.font.label.small; wrapMode: Text.Wrap }
                Text { Layout.preferredWidth: Tokens.font.label.small.pointSize * 4.0; horizontalAlignment: Text.AlignRight; text: I18n.t("балл"); color: Colours.colours.onSurfaceVariant; font: Tokens.font.label.small; wrapMode: Text.Wrap }
            }

            SegmentedList {
                Repeater {
                    model: root.providers

                    delegate: ConnectedRect {
                        id: provRow

                        required property var modelData
                        required property int index
                        readonly property int count: root.providers.length

                        first: provRow.index === 0
                        last: provRow.index === provRow.count - 1
                        implicitHeight: (root.wide ? provWide.implicitHeight : provNarrow.implicitHeight) + Tokens.padding.medium * 2

                        HoverHandler { id: provHover }

                        ToolTip {
                            id: provTip
                            visible: provHover.hovered
                            delay: 450
                            text: I18n.t("{n} зам. · медиана за день").replace("{n}", root.fmt(provRow.modelData.runs, 0))
                            background: Rectangle {
                                color: Colours.colours.inverseSurface
                                radius: Tokens.rounding.medium
                            }
                            contentItem: Text {
                                text: provTip.text
                                color: Colours.colours.inverseOnSurface
                                font: Tokens.font.label.small
                                wrapMode: Text.Wrap
                            }
                        }

                        RowLayout {
                            id: provWide

                            visible: root.wide
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.leftMargin: Tokens.padding.largeIncreased
                            anchors.rightMargin: Tokens.padding.largeIncreased
                            spacing: Tokens.spacing.small

                            Text {
                                Layout.fillWidth: true
                                text: provRow.modelData.name || provRow.modelData.target_id
                                color: Colours.colours.onSurface
                                font: Tokens.font.body.small
                                wrapMode: Text.Wrap
                            }

                            Text { Layout.preferredWidth: Tokens.font.label.small.pointSize * 4.4; horizontalAlignment: Text.AlignRight; text: root.fmt(provRow.modelData.down); color: Colours.colours.onSurface; font: Tokens.font.label.medium }
                            Text { Layout.preferredWidth: Tokens.font.label.small.pointSize * 4.4; horizontalAlignment: Text.AlignRight; text: root.fmt(provRow.modelData.up); color: Colours.colours.onSurface; font: Tokens.font.label.medium }
                            Text { Layout.preferredWidth: Tokens.font.label.small.pointSize * 4.4; horizontalAlignment: Text.AlignRight; text: root.fmt(provRow.modelData.ping); color: Colours.colours.onSurface; font: Tokens.font.label.medium }
                            Text { Layout.preferredWidth: Tokens.font.label.small.pointSize * 4.0; horizontalAlignment: Text.AlignRight; text: root.fmt(provRow.modelData.score); color: Colours.colours.onSurface; font: Tokens.font.label.medium }
                        }

                        ColumnLayout {
                            id: provNarrow

                            visible: !root.wide
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.leftMargin: Tokens.padding.largeIncreased
                            anchors.rightMargin: Tokens.padding.largeIncreased
                            spacing: Tokens.spacing.extraSmall

                            Text {
                                Layout.fillWidth: true
                                text: provRow.modelData.name || provRow.modelData.target_id
                                color: Colours.colours.onSurface
                                font: Tokens.font.body.small
                                wrapMode: Text.Wrap
                            }

                            Text {
                                Layout.fillWidth: true
                                text: `${I18n.t("{n} зам.").replace("{n}", root.fmt(provRow.modelData.runs, 0))} · ↓ ${root.fmt(provRow.modelData.down)} · ↑ ${root.fmt(provRow.modelData.up)} ${I18n.t("Мбит/с")} · ${I18n.t("пинг")} ${root.fmt(provRow.modelData.ping)} ${I18n.t("мс")} · ${I18n.t("балл")} ${root.fmt(provRow.modelData.score)}`
                                color: Colours.colours.onSurfaceVariant
                                font: Tokens.font.label.small
                                wrapMode: Text.Wrap
                            }
                        }
                    }
                }
            }
        }

        // --- All runs of the day ----------------------------------------------
        ColumnLayout {
            visible: root.mode === "runs" && (root.runs || []).length > 0
            Layout.fillWidth: true
            spacing: Tokens.spacing.extraSmall

            RowLayout {
                visible: root.wide
                Layout.fillWidth: true
                Layout.leftMargin: Tokens.padding.largeIncreased
                Layout.rightMargin: Tokens.padding.largeIncreased
                spacing: Tokens.spacing.small

                Text { Layout.preferredWidth: Tokens.font.label.small.pointSize * 5.6; text: I18n.t("время"); color: Colours.colours.onSurfaceVariant; font: Tokens.font.label.small; wrapMode: Text.Wrap }
                Text { Layout.fillWidth: true; text: I18n.t("Провайдер"); color: Colours.colours.onSurfaceVariant; font: Tokens.font.label.small; wrapMode: Text.Wrap }
                Text { Layout.preferredWidth: Tokens.font.label.small.pointSize * 3.8; horizontalAlignment: Text.AlignRight; text: "↓"; color: Colours.colours.onSurfaceVariant; font: Tokens.font.label.small }
                Text { Layout.preferredWidth: Tokens.font.label.small.pointSize * 3.8; horizontalAlignment: Text.AlignRight; text: "↑"; color: Colours.colours.onSurfaceVariant; font: Tokens.font.label.small }
                Text { Layout.preferredWidth: Tokens.font.label.small.pointSize * 3.8; horizontalAlignment: Text.AlignRight; text: I18n.t("пинг"); color: Colours.colours.onSurfaceVariant; font: Tokens.font.label.small; wrapMode: Text.Wrap }
                Text { Layout.preferredWidth: Tokens.font.label.small.pointSize * 3.8; horizontalAlignment: Text.AlignRight; text: I18n.t("балл"); color: Colours.colours.onSurfaceVariant; font: Tokens.font.label.small; wrapMode: Text.Wrap }
            }

            SegmentedList {
                Repeater {
                    model: root.runs || []

                    delegate: ConnectedRect {
                        id: runRect

                        required property var modelData
                        required property int index
                        readonly property int count: (root.runs || []).length
                        readonly property bool ok: runRect.modelData.status === "ok"

                        first: runRect.index === 0
                        last: runRect.index === runRect.count - 1
                        implicitHeight: (root.wide ? runWide.implicitHeight : runNarrow.implicitHeight) + Tokens.padding.medium * 2

                        RowLayout {
                            id: runWide

                            visible: root.wide
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.leftMargin: Tokens.padding.largeIncreased
                            anchors.rightMargin: Tokens.padding.largeIncreased
                            spacing: Tokens.spacing.small

                            Text {
                                Layout.preferredWidth: Tokens.font.label.small.pointSize * 5.6
                                Layout.alignment: Qt.AlignVCenter
                                text: root.runTime(runRect.modelData.ts)
                                color: Colours.colours.onSurfaceVariant
                                font: Tokens.font.label.small
                                wrapMode: Text.Wrap
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 0

                                Text {
                                    Layout.fillWidth: true
                                    text: runRect.modelData.name || runRect.modelData.target_id
                                    color: Colours.colours.onSurface
                                    font: Tokens.font.label.medium
                                    wrapMode: Text.Wrap
                                }

                                Text {
                                    Layout.fillWidth: true
                                    visible: !runRect.ok
                                    text: !runRect.ok ? root.runError(runRect.modelData.status) : ""
                                    color: Colours.colours.error
                                    font: Tokens.font.label.small
                                    wrapMode: Text.Wrap
                                }
                            }

                            Text { Layout.preferredWidth: Tokens.font.label.small.pointSize * 3.8; horizontalAlignment: Text.AlignRight; text: runRect.ok ? root.fmt(runRect.modelData.down) : "—"; color: Colours.colours.onSurface; font: Tokens.font.label.medium }
                            Text { Layout.preferredWidth: Tokens.font.label.small.pointSize * 3.8; horizontalAlignment: Text.AlignRight; text: runRect.ok ? root.fmt(runRect.modelData.up) : "—"; color: Colours.colours.onSurface; font: Tokens.font.label.medium }
                            Text { Layout.preferredWidth: Tokens.font.label.small.pointSize * 3.8; horizontalAlignment: Text.AlignRight; text: runRect.ok ? root.fmt(runRect.modelData.ping) : "—"; color: Colours.colours.onSurface; font: Tokens.font.label.medium }
                            Text { Layout.preferredWidth: Tokens.font.label.small.pointSize * 3.8; horizontalAlignment: Text.AlignRight; text: (runRect.ok && runRect.modelData.score) ? root.fmt(runRect.modelData.score) : "—"; color: Colours.colours.onSurface; font: Tokens.font.label.medium }
                        }

                        ColumnLayout {
                            id: runNarrow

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

                                Text {
                                    text: root.runTime(runRect.modelData.ts)
                                    color: Colours.colours.onSurfaceVariant
                                    font: Tokens.font.label.small
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: runRect.modelData.name || runRect.modelData.target_id
                                    color: Colours.colours.onSurface
                                    font: Tokens.font.label.medium
                                    wrapMode: Text.Wrap
                                }
                            }

                            Text {
                                visible: runRect.ok
                                Layout.fillWidth: true
                                text: `${I18n.t("Провайдер")}: ↓ ${root.fmt(runRect.modelData.down)} · ↑ ${root.fmt(runRect.modelData.up)} ${I18n.t("Мбит/с")} · ${I18n.t("пинг")} ${root.fmt(runRect.modelData.ping)} ${I18n.t("мс")} · ${I18n.t("балл")} ${(runRect.ok && runRect.modelData.score) ? root.fmt(runRect.modelData.score) : "—"}`
                                color: Colours.colours.onSurfaceVariant
                                font: Tokens.font.label.small
                                wrapMode: Text.Wrap
                            }

                            Text {
                                visible: !runRect.ok
                                Layout.fillWidth: true
                                text: !runRect.ok ? root.runError(runRect.modelData.status) : ""
                                color: Colours.colours.error
                                font: Tokens.font.label.small
                                wrapMode: Text.Wrap
                            }
                        }
                    }
                }
            }
        }
    }
}
