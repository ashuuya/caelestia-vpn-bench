// SPDX-License-Identifier: GPL-3.0-or-later
//
// Detail of one selected day: summary, median per provider, and every run.
// Rows stack on narrow widths so no text is clipped.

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
        visible: root.day !== "" && root.detail && Object.keys(root.detail).length > 0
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

        Flow {
            Layout.fillWidth: true
            spacing: Tokens.spacing.small

            Repeater {
                model: [
                    { label: I18n.t("Оценка"), value: root.fmt(root.detail.score) },
                    { label: I18n.t("Загрузка"), value: root.fmt(root.detail.down) + " " + I18n.t("Мбит/с") },
                    { label: I18n.t("Отдача"), value: root.fmt(root.detail.up) + " " + I18n.t("Мбит/с") },
                    { label: I18n.t("Пинг"), value: root.fmt(root.detail.ping) + " " + I18n.t("мс") }
                ]

                delegate: Rectangle {
                    required property var modelData
                    implicitWidth: metricText.implicitWidth + Tokens.padding.medium * 2
                    implicitHeight: metricText.implicitHeight + Tokens.padding.small * 2
                    radius: Tokens.rounding.medium
                    color: Colours.layer(Colours.colours.surfaceContainerHigh, 1)

                    Text {
                        id: metricText
                        anchors.centerIn: parent
                        text: modelData.label + ": " + modelData.value
                        color: Colours.colours.onSurface
                        font: Tokens.font.label.medium
                    }
                }
            }
        }

        Text {
            Layout.fillWidth: true
            text: I18n.t("Провайдер")
            color: Colours.colours.onSurface
            font: Tokens.font.body.medium
        }

        Repeater {
            model: root.detail.providers || []

            delegate: Rectangle {
                required property var modelData

                Layout.fillWidth: true
                implicitHeight: provCol.implicitHeight + Tokens.padding.medium * 2
                radius: Tokens.rounding.medium
                color: Colours.layer(Colours.colours.surfaceContainerLow, 2)

                ColumnLayout {
                    id: provCol

                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: Tokens.padding.medium
                    spacing: Tokens.spacing.extraSmall

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Tokens.spacing.small

                        Text {
                            Layout.fillWidth: true
                            text: modelData.name || modelData.target_id
                            color: Colours.colours.onSurface
                            font: Tokens.font.body.medium
                            wrapMode: Text.Wrap
                        }

                        Text {
                            text: I18n.t("Замеров") + " " + root.fmt(modelData.runs, 0)
                            color: Colours.colours.onSurfaceVariant
                            font: Tokens.font.label.small
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        text: `${root.fmt(modelData.score)} · ${root.fmt(modelData.down)} / ${root.fmt(modelData.up)} ${I18n.t("Мбит/с")} · ${root.fmt(modelData.ping)} ${I18n.t("мс")}`
                        color: Colours.colours.onSurfaceVariant
                        font: Tokens.font.label.small
                        wrapMode: Text.Wrap
                    }
                }
            }
        }

        Text {
            visible: (root.runs || []).length > 0
            Layout.fillWidth: true
            text: I18n.t("Замеры за день")
            color: Colours.colours.onSurface
            font: Tokens.font.body.medium
        }

        Repeater {
            model: root.runs || []

            delegate: ColumnLayout {
                required property var modelData

                Layout.fillWidth: true
                spacing: Tokens.spacing.extraSmall

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing.small

                    Text {
                        text: modelData.ts ? String(modelData.ts).slice(11, 19) : "—"
                        color: Colours.colours.onSurfaceVariant
                        font: Tokens.font.label.small
                    }

                    Text {
                        Layout.fillWidth: true
                        text: modelData.name || modelData.target_id
                        color: Colours.colours.onSurface
                        font: Tokens.font.label.medium
                        wrapMode: Text.Wrap
                    }

                    Rectangle {
                        implicitWidth: runBadge.implicitWidth + Tokens.padding.small * 2
                        implicitHeight: runBadge.implicitHeight + Tokens.padding.extraSmall * 2
                        radius: Tokens.rounding.full
                        color: modelData.status === "ok" ? Colours.colours.tertiaryContainer : Colours.colours.errorContainer

                        Text {
                            id: runBadge
                            anchors.centerIn: parent
                            text: root.statusLabel(modelData.status)
                            color: modelData.status === "ok" ? Colours.colours.onTertiaryContainer : Colours.colours.onErrorContainer
                            font: Tokens.font.label.small
                        }
                    }
                }

                Text {
                    Layout.fillWidth: true
                    text: `${root.fmt(modelData.score)} · ${root.fmt(modelData.down)} / ${root.fmt(modelData.up)} · ${root.fmt(modelData.ping, 0)} ${I18n.t("мс")}`
                    color: Colours.colours.onSurfaceVariant
                    font: Tokens.font.label.small
                    wrapMode: Text.Wrap
                }
            }
        }
    }
}
