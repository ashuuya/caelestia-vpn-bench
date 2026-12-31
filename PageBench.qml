// SPDX-License-Identifier: GPL-3.0-or-later
//
// Benchmark page: run controls, channel/preset/mode selectors, live gauge and
// the single all-target results table.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Caelestia.Config

PageScroll {
    id: root

    property bool gaugeShowing: false
    property real gaugeReveal: 0
    property real revealTarget: 0
    readonly property bool gaugeExpanded: App.settings.gauge_expanded !== false

    readonly property bool busy: App.running || App.switching
    readonly property var presetOptions: [
        { value: "balanced", text: I18n.t("Баланс") },
        { value: "latency", text: I18n.t("Мин. пинг") },
        { value: "throughput", text: I18n.t("Скорость") }
    ]
    readonly property var modeOptions: [
        { value: "selective", text: I18n.t("Selective") },
        { value: "full", text: I18n.t("Full") }
    ]
    readonly property var best: App.best || null
    readonly property bool hasBest: !!(App.best && App.best.target_id)
    readonly property string shortBest: root.compactName(String(App.best && App.best.display_name ? App.best.display_name : ""))
    readonly property string targetModeLabel: App.settings.target_mode === "full" ? "Full" : "Selective"
    readonly property string presetTip: {
        const cur = root.presetOptions.find(o => o.value === App.settings.score_preset) || root.presetOptions[0];
        let desc = I18n.t("45% Download · 25% Пинг · 10% TTFB · 10% Upload · 10% Стабильность");
        if (App.settings.score_preset === "latency")
            desc = I18n.t("50% Пинг · 15% TTFB · 20% Стабильность · 15% Download");
        else if (App.settings.score_preset === "throughput")
            desc = I18n.t("70% Download · 15% Upload · 15% Пинг");
        return cur.text + ": " + desc;
    }
    readonly property var displayResults: App.running ? App.liveResults : App.lastResults
    readonly property var activeChips: {
        const chips = [];
        if (App.settings.duration_mode === "fast")
            chips.push(I18n.t("⚡ Быстрый"));
        if (App.settings.auto_apply_best)
            chips.push(I18n.t("Автовкл. лучшего"));
        if (App.settings.direct_mode === "eu_unified")
            chips.push("Direct: EU");
        return chips;
    }
    readonly property string lastTimestamp: {
        if (App.best && App.best.measured_at)
            return String(App.best.measured_at);
        for (const r of (App.lastResults || [])) {
            if (r.measuredAt)
                return String(r.measuredAt);
        }
        return "";
    }
    readonly property string statusLine: {
        if (App.runError !== "")
            return App.runError;
        if (App.switching)
            return App.progressText !== "" ? I18n.t(App.progressText) : I18n.t("Переключение…");
        if (App.running)
            return App.progressText !== "" ? I18n.t(App.progressText) : I18n.t("Выполняется…");
        if (App.runCancelled)
            return I18n.t("Отменено");
        if (App.progressText !== "")
            return I18n.t(App.progressText);
        return I18n.t("Готово к запуску");
    }

    Connections {
        target: App
        function onRunningChanged() {
            if (App.running) {
                if (!root.gaugeShowing)
                    root.gaugeReveal = 0;
                root.gaugeShowing = true;
                root.revealTarget = 1;
                revealAnim.restart();
            } else if (root.gaugeShowing) {
                root.revealTarget = 0;
                revealAnim.restart();
            }
        }
    }

    NumberAnimation {
        id: revealAnim
        target: root
        property: "gaugeReveal"
        to: root.revealTarget
        duration: Tokens.anim.durations.expressiveDefaultEffects
        easing: Tokens.anim.expressiveDefaultEffects
        onFinished: {
            if (root.revealTarget <= 0.001 && !App.running)
                root.gaugeShowing = false;
        }
    }

    function num(value, digits) {
        if (value === null || value === undefined)
            return "—";
        const n = Number(value);
        if (!isFinite(n))
            return "—";
        return n.toFixed(digits === undefined ? 1 : digits);
    }

    function compactName(name) {
        for (const suffix of [" AmneziaWG", " VLESS"]) {
            if (name.endsWith(suffix) && name.length > 22)
                return name.slice(0, -suffix.length);
        }
        return name;
    }

    function winnerTitle() {
        const b = App.best;
        if (!b || !b.target_id)
            return "";
        return I18n.t("★ Лучший: " + String(b.display_name || "") + " (" + root.num(b.score, 1) + "/100)");
    }

    function winnerSub() {
        const b = App.best;
        if (!b || !b.target_id)
            return "";
        const ms = I18n.t("мс");
        const mbps = I18n.t("Мбит/с");
        const parts = [];
        parts.push(b.exit_loc || "—");
        parts.push(root.num(b.ping_ms, 1) + " " + ms + " (±" + root.num(b.jitter_ms, 1) + ")");
        parts.push("↓ " + root.num(b.download_mbps, 1) + " " + mbps);
        parts.push("↑ " + root.num(b.upload_mbps, 1) + " " + mbps);
        const dir = (App.lastResults || []).find(r => r.isDirect && r.status === "ok");
        if (dir && Number(dir.down) > 0) {
            const pct = Math.min(100, Math.round((Number(b.download_mbps) / Number(dir.down)) * 100));
            parts.push(I18n.t(pct + "% от прямого"));
        }
        if (String(b.display_name || "").toLowerCase().indexOf("[p2p]") >= 0 && App.settings.target_mode === "full")
            parts.push(I18n.t("РФ-сайты в Full закрыты"));
        return parts.join("  ·  ");
    }

    // Winner strip only when idle and a best result exists.
    Rectangle {
        visible: !root.busy && root.hasBest
        Layout.fillWidth: true
        implicitHeight: winnerCol.implicitHeight + Tokens.padding.medium * 2
        radius: Tokens.rounding.large
        color: Colours.colours.secondaryContainer

        ColumnLayout {
            id: winnerCol

            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: Tokens.padding.medium
            anchors.rightMargin: Tokens.padding.medium
            spacing: Tokens.spacing.extraSmall

            Text {
                Layout.fillWidth: true
                text: root.winnerTitle()
                color: Colours.colours.onSecondaryContainer
                font: Tokens.font.title.small
                wrapMode: Text.Wrap
            }

            Text {
                Layout.fillWidth: true
                text: root.winnerSub()
                color: Colours.colours.onSecondaryContainer
                font: Tokens.font.label.small
                wrapMode: Text.Wrap
            }
        }
    }

    // --- Controls ------------------------------------------------------------
    Card {
        id: controlsCard

        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.medium
            visible: App.running || App.switching || App.runError !== ""

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: statusText.implicitHeight + Tokens.padding.small * 2
                radius: Tokens.rounding.medium
                color: App.runError !== "" ? Colours.colours.errorContainer
                      : App.running ? Colours.colours.secondaryContainer
                      : App.switching ? Colours.colours.secondaryContainer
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
                        if (App.switching)
                            return App.progressText !== "" ? I18n.t(App.progressText) : I18n.t("Переключение…");
                        if (App.running) {
                            const name = App.progressTarget !== "" ? App._targetName(App.progressTarget) : "";
                            const base = App.progressText !== "" ? I18n.t(App.progressText) : I18n.t("Выполняется…");
                            return (name !== "" ? name + " · " : "") + base;
                        }
                        return App.runCancelled ? I18n.t("Замер отменён") : I18n.t("Готово");
                    }
                    color: App.runError !== "" ? Colours.colours.onErrorContainer
                         : (App.running || App.switching) ? Colours.colours.onSecondaryContainer
                         : Colours.colours.onTertiaryContainer
                    font: Tokens.font.label.medium
                    wrapMode: Text.Wrap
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
                enabled: App.running || !App.switching
                onClicked: {
                    if (App.running)
                        App.cancelRun();
                    else
                        App.runBench();
                }
            }

            CsButton {
                id: bestButton

                text: root.hasBest
                    ? I18n.t("★ Включить: " + root.shortBest)
                    : I18n.t("★ Лучший VPN")
                tonal: true
                enabled: root.hasBest && !root.busy
                onClicked: App.switchBest()

                ToolTip {
                    id: bestTip

                    visible: bestButton.hovered && bestButton.enabled
                    delay: 450
                    text: root.hasBest && root.best
                        ? I18n.t("Переключить систему и Caelestia на «" + String(root.best.display_name || "") + "» (" + root.targetModeLabel + ")")
                        : I18n.t("Сначала выполните замер хотя бы одного VPN-туннеля")
                    background: Rectangle {
                        color: Colours.colours.inverseSurface
                        radius: Tokens.rounding.medium
                    }
                    contentItem: Text {
                        text: bestTip.text
                        color: Colours.colours.inverseOnSurface
                        font: Tokens.font.label.small
                        wrapMode: Text.Wrap
                    }
                }
            }
        }

        Flow {
            Layout.fillWidth: true
            spacing: Tokens.spacing.medium

            RowLayout {
                spacing: Tokens.spacing.small

                Text {
                    Layout.alignment: Qt.AlignVCenter
                    text: I18n.t("Рейтинг:")
                    color: Colours.colours.onSurfaceVariant
                    font: Tokens.font.label.small
                }

                CsComboBox {
                    options: root.presetOptions
                    value: App.settings.score_preset
                    enabled: !root.busy
                    tooltip: root.presetTip
                    onSelected: value => App.updateSetting("score_preset", value)
                }
            }

            RowLayout {
                spacing: Tokens.spacing.small

                Text {
                    Layout.alignment: Qt.AlignVCenter
                    text: I18n.t("Режим:")
                    color: Colours.colours.onSurfaceVariant
                    font: Tokens.font.label.small
                }

                CsComboBox {
                    options: root.modeOptions
                    value: App.settings.target_mode
                    enabled: !root.busy
                    tooltip: I18n.t("В каком режиме включать VPN кнопками «Лучший VPN» и «Включить»")
                    onSelected: value => App.updateSetting("target_mode", value)
                }
            }
        }

    }

    // --- Live benchmark gauge (appears only on Run Benchmark) --------------
    Item {
        id: gaugeSlot
        visible: root.gaugeShowing
        Layout.fillWidth: true
        Layout.preferredHeight: gaugeCard.height * root.gaugeReveal
        clip: true

        Card {
            id: gaugeCard
            width: gaugeSlot.width
            height: implicitHeight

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
                        wrapMode: Text.Wrap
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
                    visible: App.running
                    icon: root.gaugeExpanded ? "expand_less" : "expand_more"
                    flat: true
                    onClicked: App.updateSetting("gauge_expanded", !root.gaugeExpanded)
                }
            }

            Item {
                id: gaugeBody
                Layout.fillWidth: true
                Layout.preferredHeight: root.gaugeExpanded ? gaugeInner.implicitHeight : 0
                visible: root.gaugeExpanded || height > 0.5
                clip: true

                Behavior on Layout.preferredHeight {
                    NumberAnimation {
                        duration: Tokens.anim.durations.expressiveDefaultEffects
                        easing: Tokens.anim.expressiveDefaultEffects
                    }
                }

                ColumnLayout {
                    id: gaugeInner
                    width: gaugeBody.width
                    spacing: Tokens.spacing.medium

                    Text {
                        visible: App.progressTotal > 1
                        Layout.fillWidth: true
                        text: `${I18n.t("Канал")} ${App.progressIndex} / ${App.progressTotal}`
                        color: Colours.colours.onSurfaceVariant
                        font: Tokens.font.label.small
                    }

                    SpeedGauge {
                        Layout.fillWidth: true
                        Layout.preferredHeight: implicitHeight
                        running: App.running
                        fastMode: App.settings.duration_mode === "fast"
                        phase: App.livePhase
                        stageText: App.progressText !== "" ? I18n.t(App.progressText) : ""
                        targetName: App.progressTarget !== ""
                            ? String(App._targetName(App.progressTarget))
                            : String(I18n.t("Замер"))
                        targetId: App.progressTarget
                        runSeq: App.gaugeRunSeq
                        targetIndex: App.progressIndex > 0 ? App.progressIndex : 1
                        targetTotal: App.progressTotal > 0 ? App.progressTotal : 1
                        pingMs: App.livePingMs
                        jitterMs: App.liveJitterMs
                        speedMbps: App.liveSpeedMbps
                        hasSpeed: App.gaugeHasSpeed
                        progress: App.progressFraction
                    }
                }
            }
        }
    }

    // --- Results -------------------------------------------------------------
    ColumnLayout {
        Layout.fillWidth: true
        spacing: Tokens.spacing.extraSmall

        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.small

            SectionHeader {
                Layout.fillWidth: false
                Layout.preferredWidth: implicitWidth
                Layout.leftMargin: 0
                text: I18n.t("Подключения")
            }

            Item { Layout.fillWidth: true }

            Text {
                Layout.alignment: Qt.AlignVCenter
                Layout.maximumWidth: Math.max(Tokens.font.label.small.pointSize * 20, root.width * 0.6)
                horizontalAlignment: Text.AlignRight
                text: root.lastTimestamp !== ""
                    ? I18n.t("Обновлено: " + root.lastTimestamp)
                    : I18n.t("Нажмите «Запустить замер» или «Тест» в нужной строке")
                color: Colours.colours.onSurfaceVariant
                font: Tokens.font.label.small
                wrapMode: Text.Wrap
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: Tokens.padding.small
            Layout.rightMargin: Tokens.padding.small
            Layout.bottomMargin: Tokens.spacing.extraSmall
            spacing: Tokens.spacing.small

            Flow {
                Layout.fillWidth: true
                spacing: Tokens.spacing.extraSmall

                Repeater {
                    model: [
                        { mode: "all", text: I18n.t("Все") },
                        { mode: "vpn", text: I18n.t("Только ВПН") },
                        { mode: "none", text: I18n.t("Снять все") }
                    ]

                    delegate: Rectangle {
                        id: filterPill

                        required property var modelData

                        readonly property bool allowed: !root.busy && (App.targets || []).length > 0

                        implicitWidth: filterText.implicitWidth + Tokens.padding.medium * 2
                        implicitHeight: filterText.implicitHeight + Tokens.padding.small * 2
                        radius: Tokens.rounding.full
                        color: Colours.colours.secondaryContainer
                        opacity: filterPill.allowed ? 1 : 0.38

                        Text {
                            id: filterText
                            anchors.centerIn: parent
                            text: filterPill.modelData.text
                            color: Colours.colours.onSecondaryContainer
                            font: Tokens.font.label.small
                        }

                        CsStateLayer {
                            anchors.fill: parent
                            radius: filterPill.radius
                            color: Colours.colours.onSecondaryContainer
                            enabled: filterPill.allowed
                            onClicked: App.selectChannelGroup(filterPill.modelData.mode)
                        }
                    }
                }
            }

            Flow {
                visible: root.activeChips.length > 0
                Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                spacing: Tokens.spacing.extraSmall

                Repeater {
                    model: root.activeChips

                    delegate: Rectangle {
                        required property string modelData

                        implicitWidth: chipText.implicitWidth + Tokens.padding.small * 2
                        implicitHeight: chipText.implicitHeight + Tokens.padding.extraSmall * 2
                        radius: Tokens.rounding.full
                        color: Colours.colours.secondaryContainer

                        Text {
                            id: chipText
                            anchors.centerIn: parent
                            text: parent.modelData
                            color: Colours.colours.onSecondaryContainer
                            font: Tokens.font.label.small
                        }
                    }
                }
            }
        }

        ColumnLayout {
            visible: (root.displayResults || []).length === 0 && !App.running && (App.targets || []).length === 0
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
                wrapMode: Text.Wrap
            }

            Text {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: I18n.t("Запустите первый замер")
                color: Colours.colours.onSurfaceVariant
                font: Tokens.font.body.small
                wrapMode: Text.Wrap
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
            visible: (root.displayResults || []).length > 0 || (App.targets || []).length > 0
            results: root.displayResults || []
            busy: App.running || App.switching
        }
    }
}
