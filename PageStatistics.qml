// SPDX-License-Identifier: GPL-3.0-or-later
//
// Statistics page with Nexus segmented tabs and segmented lists: Overview,
// Leaderboard, Head-to-head and Provider. All numbers come from the daemon.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Caelestia.Config

PageScroll {
    id: root

    readonly property real contentWidth: Math.min(root.width, Tokens.sizes.nexus.maxContentWidth)
    readonly property int kpiColumns: root.contentWidth >= Tokens.font.body.medium.pointSize * 46 ? 3 : root.contentWidth >= Tokens.font.body.medium.pointSize * 25 ? 2 : 1
    readonly property bool compactH2H: root.contentWidth < Tokens.font.body.medium.pointSize * 38
    readonly property real h2hValueWidth: Math.max(Tokens.font.label.medium.pointSize * 5.2, Tokens.font.body.medium.pointSize * 4.2)
    readonly property bool connected: App.connected
    readonly property bool overviewEmpty: !App.statsLoaded || App.totalRuns === 0
        || ((App.board || []).length === 0 && ((App.kpis && App.kpis.samples) || 0) === 0)
    readonly property var targetOptions: {
        const out = [];
        for (const t of App.targets)
            out.push({ value: t.id, text: t.name || t.id });
        return out;
    }
    readonly property var tabs: [
        { value: "overview", text: I18n.t("Обзор"), icon: "dashboard" },
        { value: "leaderboard", text: I18n.t("Лидерборд"), icon: "leaderboard" },
        { value: "h2h", text: I18n.t("Лоб в лоб"), icon: "compare_arrows" },
        { value: "provider", text: I18n.t("Провайдер"), icon: "badge" }
    ]
    readonly property var metricLabels: ({
        score: I18n.t("Оценка"),
        down: I18n.t("Загрузка") + " · " + I18n.t("Мбит/с"),
        up: I18n.t("Отдача") + " · " + I18n.t("Мбит/с"),
        ping: I18n.t("Пинг") + " · " + I18n.t("мс"),
        jitter: I18n.t("Джиттер") + " · " + I18n.t("мс"),
        loss: I18n.t("Потери") + " · %",
        ttfb: I18n.t("TTFB") + " · " + I18n.t("мс")
    })

    Component.onCompleted: {
        if (App.connected && !App.statsLoaded)
            App.refreshStats();
    }

    Connections {
        target: App
        function onConnectedChanged() {
            if (App.connected && !App.statsLoaded)
                App.refreshStats();
        }
    }

    function fmt(value, digits) {
        if (value === null || value === undefined)
            return "—";
        const n = Number(value);
        if (!isFinite(n))
            return "—";
        return n.toFixed(digits === undefined ? 1 : digits);
    }

    function fmtDay(day) {
        if (day === null || day === undefined || day === "")
            return "—";
        const s = String(day);
        if (/^\d{4}-\d{2}-\d{2}/.test(s))
            return `${s.slice(8, 10)}.${s.slice(5, 7)}.${s.slice(0, 4)}`;
        return s;
    }

    function parseTs(ts) {
        if (!ts)
            return null;
        let s = String(ts).trim().replace(" ", "T");
        if (s.length > 19)
            s = s.slice(0, 19);
        const d = new Date(s);
        return isNaN(d.getTime()) ? null : d;
    }

    function ageText(lastRun) {
        const d = root.parseTs(lastRun);
        if (!d)
            return "—";
        const sec = Math.max(0, (Date.now() - d.getTime()) / 1000);
        if (sec < 90)
            return I18n.t("только что");
        if (sec < 3600)
            return Math.floor(sec / 60) + " " + I18n.t("мин назад");
        if (sec < 86400)
            return Math.floor(sec / 3600) + " " + I18n.t("ч назад");
        return Math.floor(sec / 86400) + " " + I18n.t("дн назад");
    }

    function trendValue() {
        const kp = App.kpis || ({});
        if (kp.trend_pct === null || kp.trend_pct === undefined)
            return "—";
        const v = Number(kp.trend_pct);
        if (!isFinite(v))
            return "—";
        const arrow = v >= 1 ? "↑" : v <= -1 ? "↓" : "→";
        return `${arrow} ${v >= 0 ? "+" : ""}${v.toFixed(1)} %`;
    }

    function fmtSigned(value) {
        if (value === null || value === undefined)
            return "—";
        const n = Number(value);
        if (!isFinite(n))
            return "—";
        if (Math.abs(n) < 0.05)
            return "0.0";
        return (n > 0 ? "+" : "−") + Math.abs(n).toFixed(1);
    }

    function isDirectTarget(id) {
        for (const t of App.targets)
            if (t.id === id)
                return t.isDirect;
        return String(id || "").indexOf("direct") === 0;
    }

    function boardTooltip(row) {
        if (!row)
            return "";
        const parts = [];
        if (row.ping_median !== null && row.ping_median !== undefined)
            parts.push(I18n.t("Пинг") + " " + root.fmt(row.ping_median) + " " + I18n.t("мс"));
        if (row.up_median !== null && row.up_median !== undefined)
            parts.push("↑ " + root.fmt(row.up_median) + " " + I18n.t("Мбит/с"));
        if (row.jitter_median !== null && row.jitter_median !== undefined)
            parts.push(I18n.t("Джиттер") + " " + root.fmt(row.jitter_median) + " " + I18n.t("мс"));
        if (row.loss_median !== null && row.loss_median !== undefined)
            parts.push(I18n.t("Потери") + " " + root.fmt(row.loss_median) + " %");
        if (row.last_seen)
            parts.push(I18n.t("Последний замер") + " " + root.fmtDay(row.last_seen));
        if (row.few_data)
            parts.push(I18n.t("Мало данных") + " (< 3 " + I18n.t("Замеров") + ")");
        return parts.join(" · ");
    }

    // --- Tabs ----------------------------------------------------------------
    CsSegmentedButtons {
        Layout.fillWidth: true
        Layout.topMargin: Tokens.spacing.small
        options: root.tabs
        value: App.statsTab
        onSelected: value => App.setStatsTab(value)
    }

    // --- Scope + export ------------------------------------------------------
    Flow {
        Layout.fillWidth: true
        spacing: Tokens.spacing.small

        CsSegmentedButtons {
            options: App.scopeOptions
            value: App.scope
            onSelected: value => App.setScope(value)
        }

        CsButton {
            text: I18n.t("CSV")
            icon: "download"
            tonal: true
            enabled: App.statsLoaded && App.totalRuns > 0
            onClicked: App.exportStats("csv")
        }

        CsButton {
            text: I18n.t("JSON")
            icon: "download"
            tonal: true
            enabled: App.statsLoaded && App.totalRuns > 0
            onClicked: App.exportStats("json")
        }

        CsButton {
            text: I18n.t("Обновить")
            icon: "refresh"
            flat: true
            onClicked: App.refreshStats()
        }
    }

    // --- Connection / empty states ------------------------------------------
    Card {
        visible: !root.connected
        title: I18n.t("Нет соединения с демоном")

        Text {
            Layout.fillWidth: true
            text: Backend.lastError !== "" ? Backend.lastError : I18n.t("Ошибка запроса")
            color: Colours.colours.onSurfaceVariant
            font: Tokens.font.body.medium
            wrapMode: Text.Wrap
        }
    }

    // --- Overview ------------------------------------------------------------
    ColumnLayout {
        visible: App.statsTab === "overview" && root.connected
        Layout.fillWidth: true
        spacing: Tokens.spacing.medium

        Card {
            visible: root.overviewEmpty
            title: I18n.t("Нет замеров")

            ColumnLayout {
                Layout.fillWidth: true
                Layout.topMargin: Tokens.spacing.large
                Layout.bottomMargin: Tokens.spacing.large
                Layout.alignment: Qt.AlignHCenter
                spacing: Tokens.spacing.medium

                CsIcon {
                    Layout.alignment: Qt.AlignHCenter
                    text: "query_stats"
                    color: Colours.colours.onSurfaceVariant
                    fontStyle: Tokens.font.icon.large
                }

                Text {
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignHCenter
                    text: I18n.t("Запустите первый замер")
                    color: Colours.colours.onSurfaceVariant
                    font: Tokens.font.body.medium
                    wrapMode: Text.Wrap
                }

                CsButton {
                    Layout.alignment: Qt.AlignHCenter
                    text: I18n.t("Запустить замер")
                    icon: "play_arrow"
                    primary: true
                    onClicked: App.page = "bench"
                }
            }
        }

        ColumnLayout {
            visible: !root.overviewEmpty
            Layout.fillWidth: true
            spacing: Tokens.spacing.medium

            GridLayout {
                Layout.fillWidth: true
                columns: root.kpiColumns
                columnSpacing: Tokens.spacing.medium
                rowSpacing: Tokens.spacing.medium

                KpiCard {
                    accent: true
                    label: I18n.t("Лучший день")
                    value: root.fmtDay(App.kpis.best_day)
                    hint: `${I18n.t("Замеров")} ${root.fmt(App.kpis.best_day_runs, 0)} · ${I18n.t("Оценка")} ${root.fmt(App.kpis.best_day_score)}`
                }

                KpiCard {
                    label: I18n.t("Лучший провайдер")
                    value: (App.kpis.best_provider && (App.kpis.best_provider.name || App.kpis.best_provider.target_id)) || "—"
                    hint: App.kpis.best_provider
                        ? `${I18n.t("Оценка")} ${root.fmt(App.kpis.best_provider.score_median)} · ${I18n.t("Замеров")} ${root.fmt(App.kpis.best_provider.runs, 0)}`
                        : I18n.t("Нет данных")
                }

                KpiCard {
                    label: I18n.t("Медиана ↓")
                    value: root.fmt(App.kpis.down_median) + " " + I18n.t("Мбит/с")
                    hint: "↑ " + root.fmt(App.kpis.up_median) + " " + I18n.t("Мбит/с")
                }

                KpiCard {
                    label: I18n.t("Тренд недели")
                    value: root.trendValue()
                    hint: I18n.t("к прошлой неделе")
                }

                KpiCard {
                    label: I18n.t("Свежесть")
                    value: root.ageText(App.kpis.last_run)
                    hint: `${root.fmt(App.kpis.days_with_runs, 0)} ${I18n.t("дн. с прогонами")}`
                }
            }

            Card {
                title: I18n.t("Тепловая карта года")
                subtitle: I18n.t("Медиана оценки по дням")

                Heatmap {
                    Layout.fillWidth: true
                    kind: "year"
                    cells: (App.year && App.year.cells) || []
                    bounds: (App.year && App.year.bounds) || []
                    selectedDay: App.selectedDay
                    onDayClicked: day => App.loadDay(day)
                }

                RowLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: Tokens.spacing.small
                    spacing: Tokens.spacing.extraSmall

                    Text {
                        text: I18n.t("Меньше")
                        color: Colours.colours.onSurfaceVariant
                        font: Tokens.font.label.small
                    }

                    Repeater {
                        model: [0.30, 0.48, 0.66, 0.83, 1.0]

                        delegate: Rectangle {
                            required property var modelData
                            implicitWidth: Tokens.padding.small
                            implicitHeight: Tokens.padding.small
                            radius: Tokens.rounding.extraSmall
                            color: Colours.alpha(Colours.colours.primary, modelData)
                        }
                    }

                    Text {
                        text: I18n.t("Больше")
                        color: Colours.colours.onSurfaceVariant
                        font: Tokens.font.label.small
                    }
                }
            }

            Card {
                title: I18n.t("Активность по часам")
                subtitle: I18n.t("Медиана загрузки по дням недели и часам")

                Heatmap {
                    Layout.fillWidth: true
                    kind: "hours"
                    cells: (App.hours && App.hours.cells) || []
                    bounds: (App.hours && App.hours.bounds) || []
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: Tokens.spacing.extraSmall

                SectionHeader { text: I18n.t("Подробности дня") }

                Text {
                    Layout.fillWidth: true
                    Layout.leftMargin: Tokens.padding.small
                    Layout.bottomMargin: Tokens.spacing.extraSmall
                    text: App.selectedDay !== "" ? root.fmtDay(App.selectedDay) : I18n.t("Выберите день на карте")
                    color: Colours.colours.onSurfaceVariant
                    font: Tokens.font.body.small
                    wrapMode: Text.Wrap
                }

                DayDetail {
                    day: App.selectedDay
                    detail: App.dayDetail || ({})
                    runs: App.dayRuns || []
                }
            }
        }
    }

    // --- Leaderboard ---------------------------------------------------------
    ColumnLayout {
        visible: App.statsTab === "leaderboard" && root.connected
        Layout.fillWidth: true
        spacing: Tokens.spacing.extraSmall

        SectionHeader { text: I18n.t("Лидерборд") }

        Text {
            Layout.fillWidth: true
            Layout.leftMargin: Tokens.padding.small
            text: I18n.t("Медианы по каналам за выбранный охват")
            color: Colours.colours.onSurfaceVariant
            font: Tokens.font.body.small
            wrapMode: Text.Wrap
        }

        Flow {
            Layout.fillWidth: true
            Layout.topMargin: Tokens.spacing.small
            spacing: Tokens.spacing.small

            Text {
                text: I18n.t("Сортировка")
                color: Colours.colours.onSurfaceVariant
                font: Tokens.font.label.medium
            }

            CsComboBox {
                options: App.sortOptions
                value: (App.sortOptions[App.sortKey] || App.sortOptions[0]).value
                onSelected: value => {
                    const idx = App.sortOptions.findIndex(o => o.value === value);
                    if (idx >= 0)
                        App.sortKey = idx;
                }
            }

            CsButton {
                icon: (App.sortKey === 3 ? !App.sortAsc : App.sortAsc) ? "arrow_upward" : "arrow_downward"
                text: (App.sortKey === 3 ? !App.sortAsc : App.sortAsc) ? I18n.t("Возр.") : I18n.t("Убыв.")
                flat: true
                onClicked: App.sortAsc = !App.sortAsc
            }
        }

        Text {
            visible: (App.sortedBoard || []).length > 0
            Layout.fillWidth: true
            Layout.leftMargin: Tokens.padding.small
            Layout.topMargin: Tokens.spacing.extraSmall
            text: "* — " + I18n.t("Мало данных") + " (< 3 " + I18n.t("Замеров") + ")"
            color: Colours.colours.onSurfaceVariant
            font: Tokens.font.label.small
            wrapMode: Text.Wrap
        }

        Text {
            visible: (App.sortedBoard || []).length === 0
            Layout.fillWidth: true
            Layout.topMargin: Tokens.spacing.large
            Layout.bottomMargin: Tokens.spacing.large
            horizontalAlignment: Text.AlignHCenter
            text: App.connected ? I18n.t("Нет данных") : I18n.t("Нет соединения с демоном")
            color: Colours.colours.onSurfaceVariant
            font: Tokens.font.body.medium
            wrapMode: Text.Wrap
        }

        SegmentedList {
            visible: (App.sortedBoard || []).length > 0

            Repeater {
                model: App.sortedBoard || []

                delegate: ConnectedRect {
                    id: lbRow

                    required property var modelData
                    required property int index
                    readonly property bool rowWide: root.contentWidth >= Tokens.font.body.medium.pointSize * 40

                    first: lbRow.index === 0
                    last: lbRow.index === (App.sortedBoard || []).length - 1
                    implicitHeight: lbLayout.implicitHeight + Tokens.padding.medium * 2

                    CsStateLayer {
                        id: lbState

                        anchors.fill: parent
                        topLeftRadius: lbRow.topLeftRadius
                        topRightRadius: lbRow.topRightRadius
                        bottomLeftRadius: lbRow.bottomLeftRadius
                        bottomRightRadius: lbRow.bottomRightRadius
                        onClicked: {
                            App.profileId = lbRow.modelData.target_id;
                            App.setStatsTab("provider");
                        }
                    }

                    ToolTip {
                        id: lbTip
                        visible: lbState.containsMouse
                        delay: 450
                        text: root.boardTooltip(lbRow.modelData)
                        background: Rectangle {
                            color: Colours.colours.inverseSurface
                            radius: Tokens.rounding.medium
                        }
                        contentItem: Text {
                            text: lbTip.text
                            color: Colours.colours.inverseOnSurface
                            font: Tokens.font.label.small
                            wrapMode: Text.Wrap
                        }
                    }

                    RowLayout {
                        id: lbLayout
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: Tokens.padding.largeIncreased
                        anchors.rightMargin: Tokens.padding.largeIncreased
                        spacing: Tokens.spacing.small

                        Text {
                            Layout.preferredWidth: Tokens.font.label.medium.pointSize * 1.7
                            text: String(lbRow.index + 1)
                            color: Colours.colours.onSurfaceVariant
                            font: Tokens.font.label.medium
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: Tokens.spacing.extraSmall

                                CsIcon {
                                    text: root.isDirectTarget(lbRow.modelData.target_id) ? "lan" : "vpn_lock"
                                    color: root.isDirectTarget(lbRow.modelData.target_id) ? Colours.colours.tertiary : Colours.colours.primary
                                    fontStyle: Tokens.font.icon.small
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: (lbRow.modelData.name || lbRow.modelData.target_id) + (lbRow.modelData.few_data ? " *" : "")
                                    color: Colours.colours.onSurface
                                    font: Tokens.font.body.small
                                    wrapMode: Text.Wrap
                                }
                            }

                            Text {
                                Layout.fillWidth: true
                                visible: !lbRow.rowWide
                                text: `${I18n.t("Замеров")} ${root.fmt(lbRow.modelData.runs, 0)} · ${I18n.t("Загрузка")} ${root.fmt(lbRow.modelData.down_median)} · ${I18n.t("Пинг")} ${root.fmt(lbRow.modelData.ping_median)}`
                                color: Colours.colours.onSurfaceVariant
                                font: Tokens.font.label.small
                                wrapMode: Text.Wrap
                            }
                        }

                        Text {
                            Layout.preferredWidth: Tokens.font.label.medium.pointSize * 4.2
                            horizontalAlignment: Text.AlignRight
                            text: root.fmt(lbRow.modelData.runs, 0)
                            color: Colours.colours.onSurfaceVariant
                            font: Tokens.font.label.medium
                        }

                        Text {
                            Layout.preferredWidth: Tokens.font.label.medium.pointSize * 4.2
                            horizontalAlignment: Text.AlignRight
                            text: root.fmt(lbRow.modelData.score_median)
                            color: Colours.colours.primary
                            font: Tokens.font.title.small
                        }

                        Text {
                            visible: lbRow.rowWide
                            Layout.preferredWidth: Tokens.font.label.medium.pointSize * 4.5
                            horizontalAlignment: Text.AlignRight
                            text: root.fmt(lbRow.modelData.down_median)
                            color: Colours.colours.onSurface
                            font: Tokens.font.label.medium
                        }

                        Text {
                            visible: lbRow.rowWide
                            Layout.preferredWidth: Tokens.font.label.medium.pointSize * 4.5
                            horizontalAlignment: Text.AlignRight
                            text: root.fmt(lbRow.modelData.up_median)
                            color: Colours.colours.onSurface
                            font: Tokens.font.label.medium
                        }

                        Text {
                            visible: lbRow.rowWide
                            Layout.preferredWidth: Tokens.font.label.medium.pointSize * 4.0
                            horizontalAlignment: Text.AlignRight
                            text: root.fmt(lbRow.modelData.ping_median)
                            color: Colours.colours.onSurface
                            font: Tokens.font.label.medium
                        }

                        Text {
                            visible: lbRow.rowWide
                            Layout.preferredWidth: Tokens.font.label.medium.pointSize * 4.0
                            horizontalAlignment: Text.AlignRight
                            text: root.fmt(lbRow.modelData.jitter_median)
                            color: Colours.colours.onSurfaceVariant
                            font: Tokens.font.label.medium
                        }

                        Text {
                            visible: lbRow.rowWide
                            Layout.preferredWidth: Tokens.font.label.medium.pointSize * 3.4
                            horizontalAlignment: Text.AlignRight
                            text: root.fmt(lbRow.modelData.loss_median)
                            color: Colours.colours.onSurfaceVariant
                            font: Tokens.font.label.medium
                        }
                    }
                }
            }
        }
    }

    // --- Head-to-head --------------------------------------------------------
    ColumnLayout {
        visible: App.statsTab === "h2h" && root.connected
        Layout.fillWidth: true
        spacing: Tokens.spacing.extraSmall

        SectionHeader { text: I18n.t("Лоб в лоб") }

        Text {
            Layout.fillWidth: true
            Layout.leftMargin: Tokens.padding.small
            Layout.bottomMargin: Tokens.spacing.extraSmall
            text: I18n.t("Лоб в лоб — сравнение двух каналов")
            color: Colours.colours.onSurfaceVariant
            font: Tokens.font.body.small
            wrapMode: Text.Wrap
        }

        SegmentedList {
            SettingRow {
                label: I18n.t("Канал A")
                first: true

                CsComboBox {
                    options: root.targetOptions
                    value: App.h2hA
                    placeholder: I18n.t("Выберите канал")
                    onSelected: value => {
                        App.h2hA = value;
                        App.loadH2H();
                    }
                }
            }

            SettingRow {
                label: I18n.t("Канал B")
                last: true

                CsComboBox {
                    options: root.targetOptions
                    value: App.h2hB
                    placeholder: I18n.t("Выберите канал")
                    onSelected: value => {
                        App.h2hB = value;
                        App.loadH2H();
                    }
                }
            }
        }

        Text {
            visible: App.h2hA === "" || App.h2hB === "" || App.h2hA === App.h2hB
            Layout.fillWidth: true
            Layout.topMargin: Tokens.spacing.medium
            text: I18n.t("Выберите два разных канала")
            color: Colours.colours.onSurfaceVariant
            font: Tokens.font.body.medium
            wrapMode: Text.Wrap
        }

        ColumnLayout {
            visible: !!(App.h2hA !== "" && App.h2hB !== "" && App.h2hA !== App.h2hB && App.h2h && App.h2h.metrics)
            Layout.fillWidth: true
            spacing: Tokens.spacing.extraSmall

            SectionHeader {
                text: (App.h2h.a && App.h2h.a.name ? App.h2h.a.name : App.h2hA) + " vs " + (App.h2h.b && App.h2h.b.name ? App.h2h.b.name : App.h2hB)
            }

            Text {
                Layout.fillWidth: true
                Layout.leftMargin: Tokens.padding.small
                text: `${I18n.t("Замеров")}: A ${root.fmt(App.h2h.a ? App.h2h.a.runs : 0, 0)}${App.h2h.a && App.h2h.a.few_data ? " *" : ""} · B ${root.fmt(App.h2h.b ? App.h2h.b.runs : 0, 0)}${App.h2h.b && App.h2h.b.few_data ? " *" : ""}`
                color: Colours.colours.onSurfaceVariant
                font: Tokens.font.body.small
                wrapMode: Text.Wrap
            }

            // Wide header (plain labels, not a list row).
            RowLayout {
                visible: !root.compactH2H
                Layout.fillWidth: true
                Layout.leftMargin: Tokens.padding.largeIncreased
                Layout.rightMargin: Tokens.padding.largeIncreased
                Layout.topMargin: Tokens.spacing.small
                spacing: Tokens.spacing.small

                Text { Layout.fillWidth: true; text: I18n.t("Сравнение"); color: Colours.colours.onSurfaceVariant; font: Tokens.font.label.small }
                Text { Layout.preferredWidth: root.h2hValueWidth; horizontalAlignment: Text.AlignRight; text: "A"; color: Colours.colours.onSurfaceVariant; font: Tokens.font.label.small }
                Text { Layout.preferredWidth: root.h2hValueWidth; horizontalAlignment: Text.AlignRight; text: "B"; color: Colours.colours.onSurfaceVariant; font: Tokens.font.label.small }
                Text { Layout.preferredWidth: root.h2hValueWidth; horizontalAlignment: Text.AlignRight; text: "Δ"; color: Colours.colours.onSurfaceVariant; font: Tokens.font.label.small }
                Text { Layout.preferredWidth: Tokens.font.label.small.pointSize * 3.2; horizontalAlignment: Text.AlignRight; text: I18n.t("Победитель"); color: Colours.colours.onSurfaceVariant; font: Tokens.font.label.small }
            }

            SegmentedList {
                Repeater {
                    model: App.h2h.metrics || []

                    delegate: ConnectedRect {
                        id: metricRow

                        required property var modelData
                        required property int index

                        first: metricRow.index === 0
                        last: metricRow.index === (App.h2h.metrics || []).length - 1
                        implicitHeight: (root.compactH2H ? compactMetric.implicitHeight : h2hWideRow.implicitHeight) + Tokens.padding.medium * 2

                        RowLayout {
                            id: h2hWideRow
                            visible: !root.compactH2H
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.leftMargin: Tokens.padding.largeIncreased
                            anchors.rightMargin: Tokens.padding.largeIncreased
                            spacing: Tokens.spacing.small

                            Text {
                                Layout.fillWidth: true
                                text: root.metricLabels[metricRow.modelData.key] || metricRow.modelData.key
                                color: Colours.colours.onSurface
                                font: Tokens.font.body.small
                                wrapMode: Text.Wrap
                            }

                            Text {
                                Layout.preferredWidth: root.h2hValueWidth
                                horizontalAlignment: Text.AlignRight
                                text: root.fmt(metricRow.modelData.a)
                                color: metricRow.modelData.winner === "a" ? Colours.colours.primary : Colours.colours.onSurface
                                font: metricRow.modelData.winner === "a" ? Tokens.font.title.small : Tokens.font.label.medium
                            }

                            Text {
                                Layout.preferredWidth: root.h2hValueWidth
                                horizontalAlignment: Text.AlignRight
                                text: root.fmt(metricRow.modelData.b)
                                color: metricRow.modelData.winner === "b" ? Colours.colours.tertiary : Colours.colours.onSurface
                                font: metricRow.modelData.winner === "b" ? Tokens.font.title.small : Tokens.font.label.medium
                            }

                            Text {
                                Layout.preferredWidth: root.h2hValueWidth
                                horizontalAlignment: Text.AlignRight
                                text: root.fmtSigned(metricRow.modelData.delta)
                                color: metricRow.modelData.winner === "a" ? Colours.colours.primary
                                     : metricRow.modelData.winner === "b" ? Colours.colours.tertiary
                                     : Colours.colours.onSurfaceVariant
                                font: Tokens.font.label.medium
                            }

                            Text {
                                Layout.preferredWidth: Tokens.font.label.small.pointSize * 3.2
                                horizontalAlignment: Text.AlignRight
                                text: metricRow.modelData.winner === "a" ? "A" : metricRow.modelData.winner === "b" ? "B" : "="
                                color: metricRow.modelData.winner === "a" ? Colours.colours.primary
                                     : metricRow.modelData.winner === "b" ? Colours.colours.tertiary
                                     : Colours.colours.onSurfaceVariant
                                font: Tokens.font.label.medium
                            }
                        }

                        ColumnLayout {
                            id: compactMetric

                            visible: root.compactH2H
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: parent.top
                            anchors.margins: Tokens.padding.medium
                            anchors.leftMargin: Tokens.padding.largeIncreased
                            anchors.rightMargin: Tokens.padding.largeIncreased
                            spacing: Tokens.spacing.extraSmall

                            Text {
                                Layout.fillWidth: true
                                text: root.metricLabels[metricRow.modelData.key] || metricRow.modelData.key
                                color: Colours.colours.onSurface
                                font: Tokens.font.body.small
                                wrapMode: Text.Wrap
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: Tokens.spacing.small

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 0
                                    Text { text: "A"; color: Colours.colours.onSurfaceVariant; font: Tokens.font.label.small }
                                    Text {
                                        Layout.fillWidth: true
                                        text: root.fmt(metricRow.modelData.a)
                                        color: metricRow.modelData.winner === "a" ? Colours.colours.primary : Colours.colours.onSurface
                                        font: Tokens.font.label.medium
                                        wrapMode: Text.Wrap
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 0
                                    Text { text: "B"; color: Colours.colours.onSurfaceVariant; font: Tokens.font.label.small }
                                    Text {
                                        Layout.fillWidth: true
                                        text: root.fmt(metricRow.modelData.b)
                                        color: metricRow.modelData.winner === "b" ? Colours.colours.tertiary : Colours.colours.onSurface
                                        font: Tokens.font.label.medium
                                        wrapMode: Text.Wrap
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 0
                                    Text { text: "Δ"; color: Colours.colours.onSurfaceVariant; font: Tokens.font.label.small }
                                    Text {
                                        Layout.fillWidth: true
                                        text: root.fmtSigned(metricRow.modelData.delta)
                                        color: metricRow.modelData.winner === "a" ? Colours.colours.primary
                                             : metricRow.modelData.winner === "b" ? Colours.colours.tertiary
                                             : Colours.colours.onSurfaceVariant
                                        font: Tokens.font.label.medium
                                        wrapMode: Text.Wrap
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 0
                                    Text { text: I18n.t("Победитель"); color: Colours.colours.onSurfaceVariant; font: Tokens.font.label.small; wrapMode: Text.Wrap }
                                    Text {
                                        Layout.fillWidth: true
                                        text: metricRow.modelData.winner === "a" ? "A" : metricRow.modelData.winner === "b" ? "B" : "="
                                        color: metricRow.modelData.winner === "a" ? Colours.colours.primary
                                             : metricRow.modelData.winner === "b" ? Colours.colours.tertiary
                                             : Colours.colours.onSurfaceVariant
                                        font: Tokens.font.label.medium
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Text {
                visible: !!((App.h2h.a && App.h2h.a.few_data) || (App.h2h.b && App.h2h.b.few_data))
                Layout.fillWidth: true
                Layout.leftMargin: Tokens.padding.small
                text: "* — " + I18n.t("Мало данных") + " (< 3 " + I18n.t("Замеров") + ")"
                color: Colours.colours.onSurfaceVariant
                font: Tokens.font.label.small
                wrapMode: Text.Wrap
            }

            SectionHeader {
                text: I18n.t("Сравнение по дням")
                Layout.topMargin: Tokens.spacing.large
            }

            SegmentedList {
                Repeater {
                    model: [
                        { label: I18n.t("Дней с обоими каналами"), value: root.fmt(App.h2h.paired ? App.h2h.paired.days : 0, 0) },
                        { label: I18n.t("Дней A"), value: root.fmt(App.h2h.paired ? App.h2h.paired.a_days : 0, 0) },
                        { label: I18n.t("Дней B"), value: root.fmt(App.h2h.paired ? App.h2h.paired.b_days : 0, 0) },
                        { label: I18n.t("Ничьих"), value: root.fmt(App.h2h.paired ? App.h2h.paired.tie_days : 0, 0) },
                        { label: I18n.t("Медианная разница"), value: root.fmtSigned(App.h2h.paired ? App.h2h.paired.median_delta : null) }
                    ]

                    delegate: ConnectedRect {
                        id: pairRow

                        required property var modelData
                        required property int index
                        readonly property int count: 5

                        first: pairRow.index === 0
                        last: pairRow.index === pairRow.count - 1
                        implicitHeight: pairLayout.implicitHeight + Tokens.padding.medium * 2

                        RowLayout {
                            id: pairLayout
                            anchors.fill: parent
                            anchors.leftMargin: Tokens.padding.largeIncreased
                            anchors.rightMargin: Tokens.padding.largeIncreased
                            anchors.topMargin: Tokens.padding.medium
                            anchors.bottomMargin: Tokens.padding.medium
                            spacing: Tokens.spacing.medium

                            Text {
                                Layout.fillWidth: true
                                text: pairRow.modelData.label
                                color: Colours.colours.onSurfaceVariant
                                font: Tokens.font.body.small
                                wrapMode: Text.Wrap
                            }

                            Text {
                                text: pairRow.modelData.value
                                color: Colours.colours.onSurface
                                font: Tokens.font.title.small
                            }
                        }
                    }
                }
            }

            Text {
                visible: !!(App.h2h.paired && App.h2h.paired.days === 0)
                Layout.fillWidth: true
                Layout.leftMargin: Tokens.padding.small
                text: I18n.t("Нет общих дней для парного сравнения")
                color: Colours.colours.onSurfaceVariant
                font: Tokens.font.body.small
                wrapMode: Text.Wrap
            }

            Text {
                visible: !!(App.h2h.paired && App.h2h.paired.few_data && App.h2h.paired.days > 0)
                Layout.fillWidth: true
                Layout.leftMargin: Tokens.padding.small
                text: "* — " + I18n.t("Мало данных") + " (< 3 " + I18n.t("Замеров") + ")"
                color: Colours.colours.onSurfaceVariant
                font: Tokens.font.label.small
                wrapMode: Text.Wrap
            }
        }

        Card {
            visible: !!(App.h2hA !== "" && App.h2hB !== "" && App.h2hA !== App.h2hB && (!App.h2h || !App.h2h.metrics))
            title: I18n.t("Нет данных")
            Text {
                Layout.fillWidth: true
                text: I18n.t("Успешных замеров пока нет")
                color: Colours.colours.onSurfaceVariant
                font: Tokens.font.body.medium
                wrapMode: Text.Wrap
            }
        }
    }

    // --- Provider profile ----------------------------------------------------
    ColumnLayout {
        visible: App.statsTab === "provider" && root.connected
        Layout.fillWidth: true
        spacing: Tokens.spacing.extraSmall

        SectionHeader { text: I18n.t("Профиль провайдера") }

        Text {
            Layout.fillWidth: true
            Layout.leftMargin: Tokens.padding.small
            Layout.bottomMargin: Tokens.spacing.extraSmall
            text: I18n.t("Медианы, история и ошибки одного канала")
            color: Colours.colours.onSurfaceVariant
            font: Tokens.font.body.small
            wrapMode: Text.Wrap
        }

        SegmentedList {
            SettingRow {
                label: I18n.t("Канал")
                first: true
                last: true

                CsComboBox {
                    options: root.targetOptions
                    value: App.profileId
                    placeholder: I18n.t("Выберите канал")
                    onSelected: value => {
                        App.profileId = value;
                        App.loadProvider();
                    }
                }
            }
        }

        Text {
            visible: App.profileId === "" || !App.profile || Object.keys(App.profile).length === 0
            Layout.fillWidth: true
            Layout.topMargin: Tokens.spacing.medium
            text: I18n.t("Выберите канал") + " · " + I18n.t("Успешных замеров пока нет")
            color: Colours.colours.onSurfaceVariant
            font: Tokens.font.body.medium
            wrapMode: Text.Wrap
        }

        ColumnLayout {
            visible: App.profileId !== "" && !!App.profile && Object.keys(App.profile).length > 0
            Layout.fillWidth: true
            spacing: Tokens.spacing.medium

            GridLayout {
                Layout.fillWidth: true
                columns: root.kpiColumns
                columnSpacing: Tokens.spacing.medium
                rowSpacing: Tokens.spacing.medium

                KpiCard {
                    accent: true
                    label: I18n.t("Оценка")
                    value: root.fmt(App.profile.metrics ? App.profile.metrics.score : null)
                    hint: (App.profile.name || App.profileId) + (App.profile.few_data ? " *" : "")
                }

                KpiCard {
                    label: I18n.t("Загрузка")
                    value: root.fmt(App.profile.metrics ? App.profile.metrics.down : null) + " " + I18n.t("Мбит/с")
                }

                KpiCard {
                    label: I18n.t("Отдача")
                    value: root.fmt(App.profile.metrics ? App.profile.metrics.up : null) + " " + I18n.t("Мбит/с")
                }

                KpiCard {
                    label: I18n.t("Пинг")
                    value: root.fmt(App.profile.metrics ? App.profile.metrics.ping : null) + " " + I18n.t("мс")
                }

                KpiCard {
                    label: I18n.t("Замеров")
                    value: root.fmt(App.profile.runs, 0)
                    hint: App.profile.few_data ? "* " + I18n.t("Мало данных") : ""
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: Tokens.spacing.extraSmall

                SectionHeader { text: (App.profile.name || App.profileId) + (App.profile.few_data ? " *" : "") }

                Text {
                    visible: (App.profile.total || 0) === 0
                    Layout.fillWidth: true
                    Layout.leftMargin: Tokens.padding.small
                    text: I18n.t("Замеров по этому каналу нет.")
                    color: Colours.colours.onSurfaceVariant
                    font: Tokens.font.body.small
                    wrapMode: Text.Wrap
                }

                SegmentedList {
                    visible: (App.profile.total || 0) > 0

                    Repeater {
                        model: [
                            { label: I18n.t("Лучший день"), value: root.fmtDay(App.profile.best_day), hint: App.profile.best_score !== null && App.profile.best_score !== undefined ? I18n.t("Оценка") + " " + root.fmt(App.profile.best_score) : "" },
                            { label: I18n.t("Дней с замерами"), value: root.fmt(App.profile.days_with_runs, 0), hint: "" },
                            { label: I18n.t("Успешных"), value: root.fmt(App.profile.ok_runs, 0), hint: "" },
                            { label: I18n.t("Ошибок"), value: root.fmt(App.profile.error_runs, 0), hint: "" }
                        ]

                        delegate: ConnectedRect {
                            id: profRow

                            required property var modelData
                            required property int index
                            readonly property int count: 4

                            first: profRow.index === 0
                            last: profRow.index === profRow.count - 1
                            implicitHeight: profLayout.implicitHeight + Tokens.padding.medium * 2

                            RowLayout {
                                id: profLayout
                                anchors.fill: parent
                                anchors.leftMargin: Tokens.padding.largeIncreased
                                anchors.rightMargin: Tokens.padding.largeIncreased
                                anchors.topMargin: Tokens.padding.medium
                                anchors.bottomMargin: Tokens.padding.medium
                                spacing: Tokens.spacing.medium

                                Text {
                                    Layout.fillWidth: true
                                    text: profRow.modelData.label
                                    color: Colours.colours.onSurfaceVariant
                                    font: Tokens.font.body.small
                                    wrapMode: Text.Wrap
                                }

                                ColumnLayout {
                                    spacing: 0

                                    Text {
                                        Layout.alignment: Qt.AlignRight
                                        text: profRow.modelData.value
                                        color: Colours.colours.onSurface
                                        font: Tokens.font.body.small
                                    }

                                    Text {
                                        Layout.alignment: Qt.AlignRight
                                        visible: profRow.modelData.hint !== ""
                                        text: profRow.modelData.hint
                                        color: Colours.colours.onSurfaceVariant
                                        font: Tokens.font.label.small
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Card {
                title: I18n.t("Тепловая карта года")
                subtitle: App.profile.name || App.profileId

                Heatmap {
                    Layout.fillWidth: true
                    kind: "year"
                    cells: (App.profileYear && App.profileYear.cells) || []
                    bounds: (App.profileYear && App.profileYear.bounds) || []
                    selectedDay: App.selectedDay
                    onDayClicked: day => App.loadDay(day)
                }
            }

            Card {
                title: I18n.t("Тепловая карта провайдера")
                subtitle: I18n.t("Активность по часам")

                Heatmap {
                    Layout.fillWidth: true
                    kind: "hours"
                    cells: (App.profileHours && App.profileHours.cells) || []
                    bounds: (App.profileHours && App.profileHours.bounds) || []
                }
            }

            ColumnLayout {
                visible: App.selectedDay !== ""
                Layout.fillWidth: true
                spacing: Tokens.spacing.extraSmall

                SectionHeader { text: I18n.t("Подробности дня") }

                Text {
                    Layout.fillWidth: true
                    Layout.leftMargin: Tokens.padding.small
                    Layout.bottomMargin: Tokens.spacing.extraSmall
                    text: root.fmtDay(App.selectedDay)
                    color: Colours.colours.onSurfaceVariant
                    font: Tokens.font.body.small
                    wrapMode: Text.Wrap
                }

                DayDetail {
                    day: App.selectedDay
                    detail: App.dayDetail || ({})
                    runs: App.dayRuns || []
                }
            }
        }
    }
}
