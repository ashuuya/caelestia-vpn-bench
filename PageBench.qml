// SPDX-License-Identifier: GPL-3.0-or-later
//
// Benchmark page: run controls, channel/preset/mode selectors, live gauge and
// the single results table.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Caelestia.Config

PageScroll {
    id: root

    property bool progressOpen: true

    readonly property var presetOptions: [
        { value: "balanced", text: I18n.t("Сбалансированный") },
        { value: "latency", text: I18n.t("Задержка") },
        { value: "throughput", text: I18n.t("Пропускная способность") }
    ]
    readonly property var modeOptions: [
        { value: "selective", text: I18n.t("Выборочный") },
        { value: "full", text: I18n.t("Полный") }
    ]
    readonly property var displayResults: App.running ? App.liveResults : App.lastResults
    readonly property var gaugeResult: {
        const list = App.running ? App.liveResults : App.lastResults;
        let best = null;
        for (const r of (list || [])) {
            if (r.status !== "ok")
                continue;
            if (!best)
                best = r;
            else if (!r.isDirect && (best.isDirect || (r.score || 0) > (best.score || 0)))
                best = r;
        }
        if (!best && list && list.length > 0)
            best = list[list.length - 1];
        return best;
    }
    readonly property bool canApplyBest: !App.running && (App.lastResults || []).some(r => r.status === "ok" && !r.isDirect && r.score !== null && r.score !== undefined)
    readonly property string statusLine: {
        if (App.runError !== "")
            return App.runError;
        if (App.running)
            return App.progressText !== "" ? App.progressText : I18n.t("Выполняется…");
        if (App.runCancelled)
            return I18n.t("Отменено");
        if (App.progressText !== "")
            return App.progressText;
        return I18n.t("Готово к запуску");
    }

    Connections {
        target: App
        function onRunningChanged() {
            if (App.running)
                root.progressOpen = true;
        }
    }

    function synthHistory() {
        if (App.gaugeHistory.length > 0)
            return App.gaugeHistory;
        const r = root.gaugeResult;
        if (!r)
            return [];
        const out = [];
        if (r.down > 0)
            out.push({ kind: "down", mbps: r.down });
        if (r.up > 0)
            out.push({ kind: "up", mbps: r.up });
        return out;
    }

    // --- Controls ------------------------------------------------------------
    Card {
        id: controlsCard

        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.medium
            visible: App.running || App.runError !== ""

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: statusText.implicitHeight + Tokens.padding.small * 2
                radius: Tokens.rounding.medium
                color: App.runError !== "" ? Colours.colours.errorContainer
                      : App.running ? Colours.colours.secondaryContainer
                      : Colours.colours.tertiaryContainer

                Text {
                    id: statusText
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: Tokens.padding.medium
                    anchors.rightMargin: Tokens.padding.medium
                    text: {
                        if (App.runError !== "")
                            return I18n.t("Ошибка") + ": " + App.runError;
                        if (App.running) {
                            const name = App.progressTarget !== "" ? App._targetName(App.progressTarget) : "";
                            const base = App.progressText !== "" ? App.progressText : I18n.t("Выполняется…");
                            return (name !== "" ? name + " · " : "") + base;
                        }
                        return App.runCancelled ? I18n.t("Замер отменён") : I18n.t("Готово");
                    }
                    color: App.runError !== "" ? Colours.colours.onErrorContainer
                         : App.running ? Colours.colours.onSecondaryContainer
                         : Colours.colours.onTertiaryContainer
                    font: Tokens.font.label.medium
                    elide: Text.ElideRight
                }
            }
        }

        Flow {
            Layout.fillWidth: true
            spacing: Tokens.spacing.small

            CsButton {
                text: App.running ? I18n.t("Остановить") : I18n.t("Запустить замер")
                icon: App.running ? "stop" : "play_arrow"
                primary: !App.running
                danger: App.running
                onClicked: {
                    if (App.running)
                        App.cancelRun();
                    else
                        App.runBench();
                }
            }

            CsButton {
                text: I18n.t("Включить лучший")
                icon: "star"
                tonal: true
                enabled: root.canApplyBest
                onClicked: App.switchBest()
            }

            CsButton {
                id: channelsButton

                text: I18n.t("Каналы") + ` (${App.selectedIds.length}/${App.targets.length})`
                icon: "tune"
                tonal: true
                enabled: !App.running
                onClicked: channelsPopup.opened ? channelsPopup.close() : channelsPopup.open()
            }

            ColumnLayout {
                spacing: Tokens.spacing.extraSmall

                Text {
                    text: I18n.t("Рейтинг")
                    color: Colours.colours.onSurfaceVariant
                    font: Tokens.font.label.small
                }

                CsComboBox {
                    options: root.presetOptions
                    value: App.settings.score_preset
                    enabled: !App.running
                    onSelected: value => App.updateSetting("score_preset", value)
                }
            }

            ColumnLayout {
                spacing: Tokens.spacing.extraSmall

                Text {
                    text: I18n.t("Режим")
                    color: Colours.colours.onSurfaceVariant
                    font: Tokens.font.label.small
                }

                CsComboBox {
                    options: root.modeOptions
                    value: App.settings.target_mode
                    enabled: !App.running
                    onSelected: value => App.updateSetting("target_mode", value)
                }
            }
        }

        Text {
            Layout.fillWidth: true
            visible: App.settings.auto_apply_best || App.selectedIds.length < App.targets.length
            text: {
                const parts = [];
                if (App.settings.auto_apply_best)
                    parts.push(I18n.t("Автолучший") + " · " + I18n.t("Включить лучший после замера"));
                if (App.selectedIds.length < App.targets.length)
                    parts.push(I18n.t("Скрытые каналы не участвуют"));
                return parts.join(" · ");
            }
            color: Colours.colours.onSurfaceVariant
            font: Tokens.font.body.small
            wrapMode: Text.Wrap
        }
    }

    // --- Live progress / gauge ----------------------------------------------
    Card {
        visible: App.running || App.progressText !== "" || App.runError !== "" || (App.lastResults || []).length > 0

        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.medium

            ColumnLayout {
                Layout.fillWidth: true
                spacing: Tokens.spacing.extraSmall

                Text {
                    Layout.fillWidth: true
                    text: I18n.t("Ход замера")
                    color: Colours.colours.onSurface
                    font: Tokens.font.title.small
                }

                Text {
                    Layout.fillWidth: true
                    text: root.statusLine
                    color: App.runError !== "" ? Colours.colours.error : Colours.colours.onSurfaceVariant
                    font: Tokens.font.body.small
                    wrapMode: Text.Wrap
                }
            }

            Rectangle {
                visible: App.running
                implicitWidth: pctText.implicitWidth + Tokens.padding.small * 2
                implicitHeight: pctText.implicitHeight + Tokens.padding.extraSmall * 2
                radius: Tokens.rounding.full
                color: Colours.colours.secondaryContainer

                Text {
                    id: pctText
                    anchors.centerIn: parent
                    text: Math.round(App.progressFraction * 100) + "%"
                    color: Colours.colours.onSecondaryContainer
                    font: Tokens.font.label.medium
                }
            }

            CsButton {
                icon: root.progressOpen ? "expand_less" : "expand_more"
                flat: true
                onClicked: root.progressOpen = !root.progressOpen
            }
        }

        Text {
            visible: App.running && App.progressTotal > 1
            Layout.fillWidth: true
            text: `${I18n.t("Канал")} ${App.progressIndex} / ${App.progressTotal}`
            color: Colours.colours.onSurfaceVariant
            font: Tokens.font.label.small
        }

        SpeedGauge {
            visible: root.progressOpen
            Layout.fillWidth: true
            Layout.preferredHeight: implicitHeight

            downloadMbps: App.running ? App.liveDownMbps : (root.gaugeResult ? root.gaugeResult.down : 0)
            uploadMbps: App.running ? App.liveUpMbps : (root.gaugeResult ? root.gaugeResult.up : 0)
            pingMs: App.running ? App.livePingMs : (root.gaugeResult ? root.gaugeResult.ping : 0)
            jitterMs: root.gaugeResult ? root.gaugeResult.jitter : 0
            active: App.running
            finished: !App.running && App.progressFraction >= 1
            progress: App.progressFraction
            phase: App.progressText
            history: root.synthHistory()
        }
    }

    // --- Results -------------------------------------------------------------
    Card {
        title: I18n.t("Результаты")
        subtitle: {
            if (App.running)
                return I18n.t("Выполняется…");
            if ((root.displayResults || []).length === 0)
                return I18n.t("Нет сохранённых результатов");
            const preset = root.presetOptions.find(o => o.value === App.lastPreset);
            let sub = I18n.t("Последний отчёт");
            if (preset)
                sub += " · " + I18n.t("Пресет последнего отчёта") + ": " + preset.text;
            if (App.finalSummary !== "")
                sub += " · " + I18n.t("Текущее подключение") + ": " + App.finalSummary;
            return sub;
        }

        ColumnLayout {
            visible: (root.displayResults || []).length === 0 && !App.running
            Layout.fillWidth: true
            Layout.topMargin: Tokens.spacing.large
            Layout.bottomMargin: Tokens.spacing.large
            spacing: Tokens.spacing.medium

            CsIcon {
                Layout.alignment: Qt.AlignHCenter
                text: "monitor_heart"
                color: Colours.colours.onSurfaceVariant
                fontStyle: Tokens.font.icon.large
            }

            Text {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: I18n.t("Нет сохранённых результатов")
                color: Colours.colours.onSurface
                font: Tokens.font.body.large
            }

            Text {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: I18n.t("Запустите первый замер")
                color: Colours.colours.onSurfaceVariant
                font: Tokens.font.body.small
            }

            CsButton {
                Layout.alignment: Qt.AlignHCenter
                text: I18n.t("Запустить замер")
                icon: "play_arrow"
                primary: true
                onClicked: App.runBench()
            }
        }

        ResultsTable {
            visible: (root.displayResults || []).length > 0
            results: root.displayResults || []
            busy: App.running
        }
    }

    // --- Channel popup -------------------------------------------------------
    Popup {
        id: channelsPopup

        parent: channelsButton
        x: 0
        y: channelsButton.height + Tokens.spacing.small
        width: Math.round(Tokens.font.body.medium.pointSize * 24)
        padding: Tokens.padding.medium
        closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
        modal: false

        background: Rectangle {
            color: Colours.colours.surfaceContainerHigh
            radius: Tokens.rounding.large
            border.width: 1
            border.color: Colours.colours.outlineVariant
        }

        contentItem: ColumnLayout {
            spacing: Tokens.spacing.small

            RowLayout {
                Layout.fillWidth: true

                Text {
                    Layout.fillWidth: true
                    text: I18n.t("Каналы")
                    color: Colours.colours.onSurface
                    font: Tokens.font.title.small
                }

                CsButton {
                    text: I18n.t("Показать все")
                    flat: true
                    enabled: App.targets.length > 0
                    onClicked: App.setAllChannels(true)
                }

                CsButton {
                    text: I18n.t("Скрыть все")
                    flat: true
                    enabled: App.targets.length > 0
                    onClicked: App.setAllChannels(false)
                }
            }

            Flickable {
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(channelColumn.implicitHeight, Tokens.font.body.medium.pointSize * 20)
                contentWidth: width
                contentHeight: channelColumn.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                ColumnLayout {
                    id: channelColumn
                    width: parent.width
                    spacing: Tokens.spacing.extraSmall

                    Repeater {
                        model: App.targets

                        delegate: Rectangle {
                            id: chRow

                            required property var modelData

                            Layout.fillWidth: true
                            implicitHeight: chContent.implicitHeight + Tokens.padding.small * 2
                            radius: Tokens.rounding.medium
                            color: chMouse.containsMouse ? Colours.layer(Colours.colours.surfaceContainerHighest, 1) : "transparent"

                            MouseArea {
                                id: chMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: App.toggleChannel(chRow.modelData.id)
                            }

                            RowLayout {
                                id: chContent
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.leftMargin: Tokens.padding.small
                                anchors.rightMargin: Tokens.padding.small
                                spacing: Tokens.spacing.small

                                CsIcon {
                                    text: chRow.modelData.isDirect ? "lan" : "vpn_lock"
                                    color: chRow.modelData.isDirect ? Colours.colours.tertiary : Colours.colours.primary
                                    fontStyle: Tokens.font.icon.small
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 0

                                    Text {
                                        Layout.fillWidth: true
                                        text: chRow.modelData.name || chRow.modelData.id
                                        color: Colours.colours.onSurface
                                        font: Tokens.font.body.medium
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        visible: chRow.modelData.protocol !== ""
                                        Layout.fillWidth: true
                                        text: chRow.modelData.protocol
                                        color: Colours.colours.onSurfaceVariant
                                        font: Tokens.font.label.small
                                        elide: Text.ElideRight
                                    }
                                }

                                CsSwitch {
                                    checked: App.selectedIds.indexOf(chRow.modelData.id) >= 0
                                    onToggled: value => {
                                        if ((App.selectedIds.indexOf(chRow.modelData.id) >= 0) !== value)
                                            App.toggleChannel(chRow.modelData.id);
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Text {
                Layout.fillWidth: true
                text: I18n.t("Скрытые каналы не участвуют")
                color: Colours.colours.onSurfaceVariant
                font: Tokens.font.label.small
                wrapMode: Text.Wrap
            }
        }
    }
}
