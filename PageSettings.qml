// SPDX-License-Identifier: GPL-3.0-or-later
//
// Settings: preferences are saved to the daemon immediately.

import QtQuick
import QtQuick.Layouts
import Caelestia.Config

PageScroll {
    id: root

    property bool confirmClear: false

    readonly property var presetOptions: [
        { value: "balanced", text: I18n.t("Сбалансированный") },
        { value: "latency", text: I18n.t("Задержка") },
        { value: "throughput", text: I18n.t("Пропускная способность") }
    ]
    readonly property var modeOptions: [
        { value: "selective", text: I18n.t("Выборочный") },
        { value: "full", text: I18n.t("Полный") }
    ]
    readonly property var durationOptions: [
        { value: "standard", text: I18n.t("Стандартный") },
        { value: "fast", text: I18n.t("Быстрый") }
    ]
    readonly property var directOptions: [
        { value: "yandex_ru", text: I18n.t("Яндекс (Россия)") },
        { value: "eu_unified", text: I18n.t("Единый ЕС") }
    ]
    readonly property var langOptions: [
        { value: "ru", text: "Русский" },
        { value: "en", text: "English" }
    ]

    // --- Benchmark preferences ----------------------------------------------
    Card {
        title: I18n.t("Настройки")
        subtitle: I18n.t("Параметры сохраняются автоматически.")

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.medium

            RowLayout {
                Layout.fillWidth: true
                spacing: Tokens.spacing.large

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: Tokens.spacing.extraSmall

                    Text {
                        Layout.fillWidth: true
                        text: I18n.t("Автолучший")
                        color: Colours.colours.onSurface
                        font: Tokens.font.body.medium
                    }

                    Text {
                        Layout.fillWidth: true
                        text: I18n.t("Включить лучший после замера")
                        color: Colours.colours.onSurfaceVariant
                        font: Tokens.font.body.small
                        wrapMode: Text.Wrap
                    }
                }

                CsSwitch {
                    checked: !!App.settings.auto_apply_best
                    enabled: !App.running
                    onToggled: value => App.updateSetting("auto_apply_best", value)
                }
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 1
                color: Colours.colours.outlineVariant
                opacity: 0.5
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: Tokens.spacing.small

                Text {
                    text: I18n.t("Тип маршрутизации")
                    color: Colours.colours.onSurface
                    font: Tokens.font.body.medium
                }

                CsSegmentedButtons {
                    options: root.modeOptions
                    value: App.settings.target_mode
                    enabled: !App.running
                    onSelected: value => App.updateSetting("target_mode", value)
                }
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 1
                color: Colours.colours.outlineVariant
                opacity: 0.5
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: Tokens.spacing.small

                Text {
                    text: I18n.t("Пресет оценки")
                    color: Colours.colours.onSurface
                    font: Tokens.font.body.medium
                }

                CsSegmentedButtons {
                    options: root.presetOptions
                    value: App.settings.score_preset
                    enabled: !App.running
                    onSelected: value => App.updateSetting("score_preset", value)
                }
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 1
                color: Colours.colours.outlineVariant
                opacity: 0.5
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: Tokens.spacing.small

                Text {
                    text: I18n.t("Длительность замера")
                    color: Colours.colours.onSurface
                    font: Tokens.font.body.medium
                }

                Text {
                    Layout.fillWidth: true
                    text: I18n.t("Быстрый режим сокращает прогрев и окно измерения.")
                    color: Colours.colours.onSurfaceVariant
                    font: Tokens.font.body.small
                    wrapMode: Text.Wrap
                }

                CsSegmentedButtons {
                    options: root.durationOptions
                    value: App.settings.duration_mode
                    enabled: !App.running
                    onSelected: value => App.updateSetting("duration_mode", value)
                }
            }

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 1
                color: Colours.colours.outlineVariant
                opacity: 0.5
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: Tokens.spacing.small

                Text {
                    text: I18n.t("Прямой узел")
                    color: Colours.colours.onSurface
                    font: Tokens.font.body.medium
                }

                CsSegmentedButtons {
                    options: root.directOptions
                    value: App.settings.direct_mode
                    enabled: !App.running
                    onSelected: value => App.updateSetting("direct_mode", value)
                }
            }
        }
    }

    // --- Channels ------------------------------------------------------------
    Card {
        title: I18n.t("Каналы")
        subtitle: I18n.t("Скрытые каналы не участвуют")

        Flow {
            Layout.fillWidth: true
            spacing: Tokens.spacing.small

            CsButton {
                text: I18n.t("Показать все")
                flat: true
                enabled: !App.running && App.targets.length > 0
                onClicked: App.setAllChannels(true)
            }

            CsButton {
                text: I18n.t("Скрыть все")
                flat: true
                enabled: !App.running && App.targets.length > 0
                onClicked: App.setAllChannels(false)
            }
        }

        Repeater {
            model: App.targets

            delegate: Rectangle {
                id: settingsChannel

                required property var modelData

                Layout.fillWidth: true
                implicitHeight: settingsChRow.implicitHeight + Tokens.padding.small * 2
                radius: Tokens.rounding.medium
                color: settingsChMouse.containsMouse ? Colours.layer(Colours.colours.surfaceContainerHigh, 2) : "transparent"

                MouseArea {
                    id: settingsChMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: App.toggleChannel(settingsChannel.modelData.id)
                }

                RowLayout {
                    id: settingsChRow
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: Tokens.padding.small
                    anchors.rightMargin: Tokens.padding.small
                    spacing: Tokens.spacing.small

                    CsIcon {
                        text: settingsChannel.modelData.isDirect ? "lan" : "vpn_lock"
                        color: settingsChannel.modelData.isDirect ? Colours.colours.tertiary : Colours.colours.primary
                        fontStyle: Tokens.font.icon.small
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0

                        Text {
                            Layout.fillWidth: true
                            text: settingsChannel.modelData.name || settingsChannel.modelData.id
                            color: Colours.colours.onSurface
                            font: Tokens.font.body.medium
                            elide: Text.ElideRight
                        }

                        Text {
                            visible: settingsChannel.modelData.protocol !== ""
                            Layout.fillWidth: true
                            text: settingsChannel.modelData.protocol
                            color: Colours.colours.onSurfaceVariant
                            font: Tokens.font.label.small
                        }
                    }

                    CsSwitch {
                        checked: App.selectedIds.indexOf(settingsChannel.modelData.id) >= 0
                        enabled: !App.running
                        onToggled: value => {
                            if ((App.selectedIds.indexOf(settingsChannel.modelData.id) >= 0) !== value)
                                App.toggleChannel(settingsChannel.modelData.id);
                        }
                    }
                }
            }
        }
    }

    // --- Language ------------------------------------------------------------
    Card {
        title: I18n.t("Язык")

        CsSegmentedButtons {
            options: root.langOptions
            value: App.settings.lang
            onSelected: value => App.updateSetting("lang", value)
        }
    }

    // --- Data ----------------------------------------------------------------
    Card {
        title: I18n.t("Очистить последний отчёт")
        subtitle: I18n.t("Удалить сохранённый последний отчёт?")

        ColumnLayout {
            visible: !root.confirmClear
            Layout.fillWidth: true
            spacing: Tokens.spacing.small

            CsButton {
                text: I18n.t("Очистить последний отчёт")
                icon: "delete"
                danger: true
                enabled: !App.running && (App.lastResults || []).length > 0
                onClicked: root.confirmClear = true
            }
        }

        Flow {
            visible: root.confirmClear
            Layout.fillWidth: true
            spacing: Tokens.spacing.small

            CsButton {
                text: I18n.t("Очистить")
                icon: "delete"
                danger: true
                onClicked: {
                    root.confirmClear = false;
                    App.clearReport();
                }
            }

            CsButton {
                text: I18n.t("Отмена")
                flat: true
                onClicked: root.confirmClear = false
            }
        }
    }

    // --- About ---------------------------------------------------------------
    Card {
        title: I18n.t("О приложении")

        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.medium

            Rectangle {
                implicitWidth: Tokens.font.icon.large.pointSize * 2.2
                implicitHeight: implicitWidth
                radius: Tokens.rounding.large
                color: Colours.colours.primaryContainer

                CsIcon {
                    anchors.centerIn: parent
                    text: "speed"
                    fill: 1
                    color: Colours.colours.onPrimaryContainer
                    fontStyle: Tokens.font.icon.large
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: Tokens.spacing.extraSmall

                Text {
                    Layout.fillWidth: true
                    text: "Caelestia VPN Bench"
                    color: Colours.colours.onSurface
                    font: Tokens.font.title.small
                }

                Text {
                    Layout.fillWidth: true
                    text: I18n.t("Проверка скорости и качества VPN-подключений")
                    color: Colours.colours.onSurfaceVariant
                    font: Tokens.font.body.small
                    wrapMode: Text.Wrap
                }

                Text {
                    Layout.fillWidth: true
                    text: I18n.t("Версия") + " " + (App.version || I18n.appVersion)
                    color: Colours.colours.onSurfaceVariant
                    font: Tokens.font.label.medium
                }

                Text {
                    Layout.fillWidth: true
                    text: "GPL-3.0-or-later"
                    color: Colours.colours.onSurfaceVariant
                    font: Tokens.font.label.small
                }
            }
        }
    }
}
