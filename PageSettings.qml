// SPDX-License-Identifier: GPL-3.0-or-later
//
// Settings page: Caelestia Nexus segmented lists (2 px apart connected rows),
// grouped and worded like the original preferences page.

import QtQuick
import QtQuick.Layouts
import Caelestia.Config

PageScroll {
    id: root

    property bool confirmClear: false

    readonly property bool busy: App.running || App.switching
    readonly property string ver: App.version !== "" ? App.version : I18n.appVersion
    readonly property string presetHint: {
        if (App.settings.score_preset === "latency")
            return I18n.t("50% Пинг · 15% TTFB · 20% Стабильность · 15% Download");
        if (App.settings.score_preset === "throughput")
            return I18n.t("70% Download · 15% Upload · 15% Пинг");
        return I18n.t("45% Download · 25% Пинг · 10% TTFB · 10% Upload · 10% Стабильность");
    }
    readonly property var presetOptions: [
        { value: "balanced", text: I18n.t("Баланс (рекомендуется)") },
        { value: "latency", text: I18n.t("Минимум пинга и отклик") },
        { value: "throughput", text: I18n.t("Максимум скорости") }
    ]
    readonly property var modeOptions: [
        { value: "selective", text: I18n.t("Selective (повседневный)") },
        { value: "full", text: I18n.t("Full (весь трафик)") }
    ]
    readonly property var durationOptions: [
        { value: "standard", text: I18n.t("Стандартный (прогрев + 5 с замера)") },
        { value: "fast", text: I18n.t("Быстрый (прогрев + 3.2 с замера)") }
    ]
    readonly property var directOptions: [
        { value: "yandex_ru", text: I18n.t("Тариф РФ (Яндекс CDN — ближайший региональный узел)") },
        { value: "eu_unified", text: I18n.t("Зарубежный узел (Clouvider EU — прямое сравнение с Европой)") }
    ]
    readonly property var langOptions: [
        { value: "ru", text: I18n.t("Русский") },
        { value: "en", text: I18n.t("English") }
    ]

    // --- Auto-select and VPN switching --------------------------------------
    ColumnLayout {
        Layout.fillWidth: true
        spacing: Tokens.spacing.extraSmall

        SectionHeader { text: I18n.t("Автовыбор и переключение VPN") }

        Text {
            Layout.fillWidth: true
            Layout.leftMargin: Tokens.padding.small
            Layout.bottomMargin: Tokens.spacing.extraSmall
            text: I18n.t("Управление тем, как утилита выбирает и включает лучший туннель.")
            color: Colours.colours.onSurfaceVariant
            font: Tokens.font.body.small
            wrapMode: Text.Wrap
        }

        SegmentedList {
            SettingRow {
                label: I18n.t("Сразу включать лучший VPN после замера")
                description: I18n.t("Если выключено — утилита возвращает ровно то подключение (или режим Без VPN), что было активно до старта")
                interactive: !root.busy
                first: true
                onClicked: {
                    if (!root.busy)
                        App.updateSetting("auto_apply_best", !App.settings.auto_apply_best);
                }

                CsSwitch {
                    checked: App.settings.auto_apply_best
                    enabled: !root.busy
                    onToggled: value => {
                        if (!root.busy && App.settings.auto_apply_best !== value)
                            App.updateSetting("auto_apply_best", value);
                    }
                }
            }

            SettingRow {
                label: I18n.t("Целевой режим при включении VPN")
                description: I18n.t("Синхронизирует и живой системный туннель, и выбранную карточку в меню Caelestia Shell")

                CsComboBox {
                    options: root.modeOptions
                    value: App.settings.target_mode
                    enabled: !root.busy
                    onSelected: value => App.updateSetting("target_mode", value)
                }
            }

            SettingRow {
                label: I18n.t("Критерий определения лучшего VPN")
                description: root.presetHint

                CsComboBox {
                    options: root.presetOptions
                    value: App.settings.score_preset
                    enabled: !root.busy
                    onSelected: value => App.updateSetting("score_preset", value)
                }
            }

            SettingRow {
                label: I18n.t("Сохранить параметры переключения")
                description: I18n.t("Записывает эту группу в settings.json сразу, не дожидаясь выхода")
                last: true

                CsButton {
                    text: I18n.t("Сохранить")
                    icon: "save"
                    tonal: true
                    enabled: !root.busy && !App.settingsBusy
                    onClicked: App.saveSettingsGroup("switch")
                }
            }
        }
    }

    // --- Measurement parameters ---------------------------------------------
    ColumnLayout {
        Layout.fillWidth: true
        spacing: Tokens.spacing.extraSmall

        SectionHeader { text: I18n.t("Параметры измерения скорости и пинга") }

        Text {
            Layout.fillWidth: true
            Layout.leftMargin: Tokens.padding.small
            Layout.bottomMargin: Tokens.spacing.extraSmall
            text: I18n.t("На время замера выбранные VPN-туннели поочерёдно поднимаются в режиме Full (по 1 разу на сервер без дублирования пар Selective/Full), после чего исходное состояние сети восстанавливается автоматически.")
            color: Colours.colours.onSurfaceVariant
            font: Tokens.font.body.small
            wrapMode: Text.Wrap
        }

        SegmentedList {
            SettingRow {
                label: I18n.t("Длительность фаз Download и Upload")
                description: I18n.t("12 потоков DL и 10 потоков UL с отсечкой прогрева TCP Slow-Start после TLS-рукопожатия")
                first: true

                CsComboBox {
                    options: root.durationOptions
                    value: App.settings.duration_mode
                    enabled: !root.busy
                    onSelected: value => App.updateSetting("duration_mode", value)
                }
            }

            SettingRow {
                label: I18n.t("Узел замера прямого канала (Без VPN · enp34s0)")
                description: I18n.t("По умолчанию берёт ближайший региональный узел Яндекс CDN для честной проверки тарифа провайдера")

                CsComboBox {
                    options: root.directOptions
                    value: App.settings.direct_mode
                    enabled: !root.busy
                    onSelected: value => App.updateSetting("direct_mode", value)
                }
            }

            SettingRow {
                label: I18n.t("Сохранить параметры замера")
                description: I18n.t("Записывает длительность фаз и узел прямого канала в settings.json")
                last: true

                CsButton {
                    text: I18n.t("Сохранить")
                    icon: "save"
                    tonal: true
                    enabled: !root.busy && !App.settingsBusy
                    onClicked: App.saveSettingsGroup("engine")
                }
            }
        }
    }

    // --- Channels ------------------------------------------------------------
    ColumnLayout {
        Layout.fillWidth: true
        spacing: Tokens.spacing.extraSmall

        SectionHeader { text: I18n.t("Каналы") }

        Flow {
            Layout.fillWidth: true
            Layout.leftMargin: Tokens.padding.small
            spacing: Tokens.spacing.extraSmall

            CsButton {
                text: I18n.t("Все")
                flat: true
                enabled: !root.busy && App.targets.length > 0
                onClicked: App.selectChannelGroup("all")
            }

            CsButton {
                text: I18n.t("Только VPN")
                flat: true
                enabled: !root.busy && App.targets.length > 0
                onClicked: App.selectChannelGroup("vpn")
            }

            CsButton {
                text: I18n.t("Снять")
                flat: true
                enabled: !root.busy && App.targets.length > 0
                onClicked: App.selectChannelGroup("none")
            }
        }

        SegmentedList {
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
                    interactive: !root.busy
                    onClicked: {
                        if (!root.busy)
                            App.toggleChannel(channelRow.modelData.id);
                    }

                    CsSwitch {
                        checked: channelRow.selected
                        enabled: !root.busy
                        onToggled: value => {
                            if (!root.busy && channelRow.selected !== value)
                                App.toggleChannel(channelRow.modelData.id);
                        }
                    }
                }
            }
        }

        Text {
            Layout.fillWidth: true
            Layout.leftMargin: Tokens.padding.small
            text: I18n.t("Скрытые каналы не участвуют")
            color: Colours.colours.onSurfaceVariant
            font: Tokens.font.label.small
            wrapMode: Text.Wrap
        }
    }

    // --- Saved data ----------------------------------------------------------
    ColumnLayout {
        Layout.fillWidth: true
        spacing: Tokens.spacing.extraSmall

        SectionHeader { text: I18n.t("Сохранённые данные") }

        SegmentedList {
            SettingRow {
                visible: !root.confirmClear
                label: I18n.t("Очистить сохранённые результаты замеров")
                description: I18n.t("Удаляет локальный кэш таблицы (~/.local/state/caelestia-vpn-bench-2/last-results.json)")
                first: true
                last: true

                CsButton {
                    text: I18n.t("Очистить")
                    icon: "delete"
                    danger: true
                    enabled: !root.busy && (App.lastResults || []).length > 0
                    onClicked: root.confirmClear = true
                }
            }

            SettingRow {
                visible: root.confirmClear
                label: I18n.t("Удалить сохранённый последний отчёт?")
                first: true
                last: true

                RowLayout {
                    spacing: Tokens.spacing.small

                    CsButton {
                        text: I18n.t("Очистить")
                        icon: "delete"
                        danger: true
                        enabled: !root.busy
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

    // --- About ---------------------------------------------------------------
    ColumnLayout {
        Layout.fillWidth: true
        spacing: Tokens.spacing.extraSmall

        SectionHeader { text: I18n.t("О программе") }

        SegmentedList {
            SettingRow {
                label: "Caelestia VPN Bench"
                description: I18n.t("Версия") + " " + root.ver + " · C++/Qt 6 · QML/Quickshell · GPL-3.0-or-later"
                first: true
                last: true

                CsIcon {
                    text: "speed"
                    color: Colours.colours.primary
                    fontStyle: Tokens.font.icon.large
                }
            }
        }
    }

    // --- Interface (last, like the other Caelestia settings windows) ----------
    ColumnLayout {
        Layout.fillWidth: true
        spacing: Tokens.spacing.extraSmall

        SectionHeader { text: I18n.t("Интерфейс") }

        SegmentedList {
            SettingRow {
                label: I18n.t("Язык интерфейса")
                description: I18n.t("Интерфейс и подписи переключаются сразу, без перезапуска приложения.")
                first: true
                last: true

                CsComboBox {
                    options: root.langOptions
                    value: App.settings.lang
                    onSelected: value => App.updateSetting("lang", value)
                }
            }
        }
    }
}
