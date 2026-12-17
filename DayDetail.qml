// SPDX-License-Identifier: GPL-3.0-or-later
//
// Detail of one selected day: summary, providers and runs as Nexus segmented
// lists with wrapped content.

import QtQuick
import QtQuick.Layouts
import Caelestia.Config

ColumnLayout {
    id: root

    property string day: ""
    property var detail: ({})
    property var runs: []

    Layout.fillWidth: true
    spacing: Tokens.spacing.medium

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

    function statusLabel(status) {
        if (status === "ok")
            return I18n.t("Успешно");
        if (status === "skipped")
            return I18n.t("Пропущено");
        return I18n.t("Отказ");
    }

    Text {
        visible: root.day === "" || !root.detail || Object.keys(root.detail).length === 0
        Layout.fillWidth: true
        text: I18n.t("Выберите день на карте")
        color: Colours.colours.onSurfaceVariant
        font: Tokens.font.body.medium
        wrapMode: Text.Wrap
    }

    ColumnLayout {
        visible: root.day !== "" && !!root.detail && Object.keys(root.detail).length > 0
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
                text: I18n.t("Замеров") + ": " + root.fmt(root.detail.runs, 0)
                color: Colours.colours.onSurfaceVariant
                font: Tokens.font.label.medium
            }
        }

        SegmentedList {
            Repeater {
                model: [
                    { label: I18n.t("Оценка"), value: root.fmt(root.detail.score) },
                    { label: I18n.t("Загрузка"), value: root.fmt(root.detail.down) + " " + I18n.t("Мбит/с") },
                    { label: I18n.t("Отдача"), value: root.fmt(root.detail.up) + " " + I18n.t("Мбит/с") },
                    { label: I18n.t("Пинг"), value: root.fmt(root.detail.ping) + " " + I18n.t("мс") }
                ]

                delegate: ConnectedRect {
                    id: metricRow

                    required property var modelData
                    required property int index
                    readonly property int count: 4

                    first: metricRow.index === 0
                    last: metricRow.index === metricRow.count - 1
                    implicitHeight: metricLayout.implicitHeight + Tokens.padding.medium * 2

                    RowLayout {
                        id: metricLayout
                        anchors.fill: parent
                        anchors.leftMargin: Tokens.padding.largeIncreased
                        anchors.rightMargin: Tokens.padding.largeIncreased
                        anchors.topMargin: Tokens.padding.medium
                        anchors.bottomMargin: Tokens.padding.medium
                        spacing: Tokens.spacing.medium

                        Text {
                            Layout.fillWidth: true
                            text: metricRow.modelData.label
                            color: Colours.colours.onSurfaceVariant
                            font: Tokens.font.body.small
                            wrapMode: Text.Wrap
                        }

                        Text {
                            text: metricRow.modelData.value
                            color: Colours.colours.onSurface
                            font: Tokens.font.body.small
                            wrapMode: Text.Wrap
                        }
                    }
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.extraSmall

            SectionHeader { text: I18n.t("Провайдер") }

            SegmentedList {
                Repeater {
                    model: root.detail.providers || []

                    delegate: ConnectedRect {
                        id: provRow

                        required property var modelData
                        required property int index
                        readonly property int count: (root.detail.providers || []).length

                        first: provRow.index === 0
                        last: provRow.index === provRow.count - 1
                        implicitHeight: provCol.implicitHeight + Tokens.padding.medium * 2

                        ColumnLayout {
                            id: provCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: Tokens.padding.medium
                            anchors.leftMargin: Tokens.padding.largeIncreased
                            anchors.rightMargin: Tokens.padding.largeIncreased
                            spacing: Tokens.spacing.extraSmall

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: Tokens.spacing.small

                                Text {
                                    Layout.fillWidth: true
                                    text: provRow.modelData.name || provRow.modelData.target_id
                                    color: Colours.colours.onSurface
                                    font: Tokens.font.body.small
                                    wrapMode: Text.Wrap
                                }

                                Text {
                                    text: I18n.t("Замеров") + " " + root.fmt(provRow.modelData.runs, 0)
                                    color: Colours.colours.onSurfaceVariant
                                    font: Tokens.font.label.small
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                text: `${root.fmt(provRow.modelData.score)} · ${root.fmt(provRow.modelData.down)} / ${root.fmt(provRow.modelData.up)} ${I18n.t("Мбит/с")} · ${root.fmt(provRow.modelData.ping)} ${I18n.t("мс")}`
                                color: Colours.colours.onSurfaceVariant
                                font: Tokens.font.label.small
                                wrapMode: Text.Wrap
                            }
                        }
                    }
                }
            }
        }

        ColumnLayout {
            visible: (root.runs || []).length > 0
            Layout.fillWidth: true
            spacing: Tokens.spacing.extraSmall

            SectionHeader { text: I18n.t("Замеры за день") }

            SegmentedList {
                Repeater {
                    model: root.runs || []

                    delegate: ConnectedRect {
                        id: runRect

                        required property var modelData
                        required property int index
                        readonly property int count: (root.runs || []).length

                        first: runRect.index === 0
                        last: runRect.index === runRect.count - 1
                        implicitHeight: runCol.implicitHeight + Tokens.padding.medium * 2

                        ColumnLayout {
                            id: runCol
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: Tokens.padding.medium
                            anchors.leftMargin: Tokens.padding.largeIncreased
                            anchors.rightMargin: Tokens.padding.largeIncreased
                            spacing: Tokens.spacing.extraSmall

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: Tokens.spacing.small

                                Text {
                                    text: runRect.modelData.ts ? String(runRect.modelData.ts).slice(11, 19) : "—"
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

                                Rectangle {
                                    implicitWidth: runBadge.implicitWidth + Tokens.padding.small * 2
                                    implicitHeight: runBadge.implicitHeight + Tokens.padding.extraSmall * 2
                                    radius: Tokens.rounding.full
                                    color: runRect.modelData.status === "ok" ? Colours.colours.tertiaryContainer : Colours.colours.errorContainer

                                    Text {
                                        id: runBadge
                                        anchors.centerIn: parent
                                        text: root.statusLabel(runRect.modelData.status)
                                        color: runRect.modelData.status === "ok" ? Colours.colours.onTertiaryContainer : Colours.colours.onErrorContainer
                                        font: Tokens.font.label.small
                                    }
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                text: `${root.fmt(runRect.modelData.score)} · ${root.fmt(runRect.modelData.down)} / ${root.fmt(runRect.modelData.up)} · ${root.fmt(runRect.modelData.ping, 0)} ${I18n.t("мс")}`
                                color: Colours.colours.onSurfaceVariant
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
