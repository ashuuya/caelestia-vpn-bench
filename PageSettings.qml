// SPDX-License-Identifier: GPL-3.0-or-later
//
// Settings page: segmented Nexus-style groups with connected rows.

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
        { value: "ru", text: I18n.t("Русский") },
        { value: "en", text: I18n.t("English") }
    ]

    ColumnLayout {
        Layout.fillWidth: true
        spacing: Tokens.spacing.small

        Text {
            Layout.fillWidth: true
            Layout.leftMargin: Tokens.padding.largeIncreased
            text: I18n.t("Замер")
            color: Colours.colours.onSurfaceVariant
            font: Tokens.font.label.medium
        }

        SettingGroup {
            SettingRow {
                label: I18n.t("Включить лучший после замера")
                description: I18n.t("Автолучший")
                interactive: !App.running
                first: true
                onClicked: {
                    if (!App.running)
                        App.updateSetting("auto_apply_best", !App.settings.auto_apply_best);
                }

                CsSwitch {
                    checked: App.settings.auto_apply_best
                    enabled: !App.running
                    onToggled: value => App.updateSetting("auto_apply_best", value)
                }
            }

            SettingRow {
                label: I18n.t("Тип маршрутизации")
                divided: true

                CsSegmentedButtons {
                    options: root.modeOptions
                    value: App.settings.target_mode
                    enabled: !App.running
                    onSelected: value => App.updateSetting("target_mode", value)
                }
            }

            SettingRow {
                label: I18n.t("Пресет оценки")
                divided: true

                CsSegmentedButtons {
                    options: root.presetOptions
                    value: App.settings.score_preset
                    enabled: !App.running
                    onSelected: value => App.updateSetting("score_preset", value)
                }
            }

            SettingRow {
                label: I18n.t("Длительность замера")
                description: I18n.t("Быстрый режим сокращает прогрев и окно измерения.")
                divided: true

                CsSegmentedButtons {
                    options: root.durationOptions
                    value: App.settings.duration_mode
                    enabled: !App.running
                    onSelected: value => App.updateSetting("duration_mode", value)
                }
            }

            SettingRow {
                label: I18n.t("Прямой узел")
                last: true

                CsSegmentedButtons {
                    options: root.directOptions
                    value: App.settings.direct_mode
                    enabled: !App.running
                    onSelected: value => App.updateSetting("direct_mode", value)
                }
            }
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: Tokens.spacing.small

        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: Tokens.padding.largeIncreased
            Layout.rightMargin: Tokens.padding.small
            spacing: Tokens.spacing.small

            Text {
                Layout.fillWidth: true
                text: I18n.t("Каналы")
                color: Colours.colours.onSurfaceVariant
                font: Tokens.font.label.medium
            }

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

        SettingGroup {
            Repeater {
                model: App.targets

                delegate: SettingRow {
                    id: channelRow

                    required property var modelData
                    required property int index

                    readonly property bool selected: App.selectedIds.indexOf(channelRow.modelData.id) >= 0

                    label: channelRow.modelData.name || channelRow.modelData.id
                    description: {
                        const parts = [];
                        if (channelRow.modelData.protocol !== "")
                            parts.push(channelRow.modelData.protocol);
                        if (channelRow.modelData.isDirect)
                            parts.push(I18n.t("Прямой канал"));
                        return parts.join(" · ");
                    }
                    first: channelRow.index === 0
                    last: channelRow.index === App.targets.length - 1
                    divided: channelRow.index < App.targets.length - 1
                    interactive: !App.running
                    onClicked: {
                        if (!App.running)
                            App.toggleChannel(channelRow.modelData.id);
                    }

                    CsSwitch {
                        checked: channelRow.selected
                        enabled: !App.running
                        onToggled: value => {
                            if (channelRow.selected !== value)
                                App.toggleChannel(channelRow.modelData.id);
                        }
                    }
                }
            }
        }

        Text {
            Layout.fillWidth: true
            Layout.leftMargin: Tokens.padding.largeIncreased
            text: I18n.t("Скрытые каналы не участвуют")
            color: Colours.colours.onSurfaceVariant
            font: Tokens.font.label.small
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: Tokens.spacing.small

        Text {
            Layout.fillWidth: true
            Layout.leftMargin: Tokens.padding.largeIncreased
            text: I18n.t("Язык")
            color: Colours.colours.onSurfaceVariant
            font: Tokens.font.label.medium
        }

        SettingGroup {
            SettingRow {
                label: I18n.t("Язык")
                first: true
                last: true

                CsSegmentedButtons {
                    options: root.langOptions
                    value: App.settings.lang
                    onSelected: value => App.updateSetting("lang", value)
                }
            }
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: Tokens.spacing.small

        Text {
            Layout.fillWidth: true
            Layout.leftMargin: Tokens.padding.largeIncreased
            text: I18n.t("Очистить последний отчёт")
            color: Colours.colours.onSurfaceVariant
            font: Tokens.font.label.medium
        }

        SettingGroup {
            SettingRow {
                label: I18n.t("Очистить последний отчёт")
                description: I18n.t("Удалить сохранённый последний отчёт?")
                first: true
                last: !root.confirmClear
                divided: root.confirmClear

                CsButton {
                    text: I18n.t("Очистить")
                    icon: "delete"
                    danger: true
                    enabled: !App.running && (App.lastResults || []).length > 0
                    onClicked: root.confirmClear = true
                }
            }

            SettingRow {
                visible: root.confirmClear
                label: I18n.t("Удалить сохранённый последний отчёт?")
                first: false
                last: true
                divided: false

                RowLayout {
                    spacing: Tokens.spacing.small

                    CsButton {
                        text: I18n.t("Очистить")
                        icon: "delete"
                        danger: true
                        enabled: !App.running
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
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: Tokens.spacing.small

        Text {
            Layout.fillWidth: true
            Layout.leftMargin: Tokens.padding.largeIncreased
            text: I18n.t("О приложении")
            color: Colours.colours.onSurfaceVariant
            font: Tokens.font.label.medium
        }

        SettingGroup {
            SettingRow {
                label: "Caelestia VPN Bench"
                description: I18n.t("Проверка скорости и качества VPN-подключений")
                first: true
                divided: true

                CsIcon {
                    text: "speed"
                    color: Colours.colours.primary
                    fontStyle: Tokens.font.icon.large
                }
            }

            SettingRow {
                label: I18n.t("Версия")
                description: "GPL-3.0-or-later"
                last: true

                Text {
                    text: App.version !== "" ? App.version : I18n.appVersion
                    color: Colours.colours.onSurface
                    font: Tokens.font.body.medium
                }
            }
        }
    }
}
