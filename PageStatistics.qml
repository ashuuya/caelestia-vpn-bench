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
    readonly property real h2hValueWidth: Math.max(Tokens.font.label.medium.pointSize * 9.2, Tokens.font.body.medium.pointSize * 7.8)
    readonly property bool connected: App.connected
    readonly property bool overviewEmpty: !App.statsLoaded || App.totalRuns === 0
        || ((App.board || []).length === 0 && ((App.kpis && App.kpis.samples) || 0) === 0)
    // Pickers list the same filtered ranking as the leaderboard, like the
    // original stats page; selections are kept while they remain in scope.
    readonly property var providerOptions: {
        const out = [];
        for (const b of (App.board || [])) {
            if (b.target_id)
                out.push({ value: b.target_id, text: b.name || b.target_id });
        }
        return out;
    }
    readonly property var tabs: [
        { value: "overview", text: I18n.t("Обзор"), icon: "dashboard" },
        { value: "leaderboard", text: I18n.t("Лидерборд"), icon: "leaderboard" },
        { value: "h2h", text: I18n.t("Лоб в лоб"), icon: "compare_arrows" },
        { value: "provider", text: I18n.t("Провайдер"), icon: "badge" }
    ]
    Component.onCompleted: {
        if (App.connected)
            App.refreshStats();
    }

    Connections {
        target: App
        function onConnectedChanged() {
            if (App.connected)
                App.refreshStats();
        }
    }

    function metricLabel(key) {
        const map = {
            score: "балл",
            down: "скорость ↓",
            up: "скорость ↑",
            ping: "пинг",
            jitter: "джиттер",
            loss: "потери",
            ttfb: "TTFB"
        };
        return I18n.t(map[key] || String(key));
    }

    function metricUnit(key) {
        const map = {
            score: "/100",
            down: "Мбит/с",
            up: "Мбит/с",
            ping: "мс",
            jitter: "мс",
            loss: "%",
            ttfb: "мс"
        };
        return I18n.t(map[key] || "");
    }

    function deltaText(metric) {
        if (!metric || metric.delta === null || metric.delta === undefined)
            return "—";
        const d = Number(metric.delta);
        if (!isFinite(d))
            return "—";
        if (Math.abs(d) < 0.05)
            return "=";
        return (d > 0 ? "▲ " : "▼ ") + root.fmt(Math.abs(d));
    }

    function deltaColor(metric) {
        if (!metric || metric.delta === null || metric.delta === undefined)
            return Colours.colours.onSurfaceVariant;
        const d = Number(metric.delta);
        if (!isFinite(d) || Math.abs(d) < 0.05)
            return Colours.colours.onSurfaceVariant;
        const higher = metric.higher !== false;
        const betterForA = higher ? d > 0 : d < 0;
        return betterForA ? Colours.colours.success : Colours.colours.error;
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
            return I18n.t("{n} мин назад").replace("{n}", String(Math.floor(sec / 60)));
        if (sec < 86400)
            return I18n.t("{n} ч назад").replace("{n}", String(Math.floor(sec / 3600)));
        return I18n.t("{n} дн назад").replace("{n}", String(Math.floor(sec / 86400)));
    }

    function trendValue() {
        const kp = App.kpis || ({});
        if (kp.trend_pct === null || kp.trend_pct === undefined)
            return "—";
        const v = Number(kp.trend_pct);
        if (!isFinite(v))
            return "—";
        const arrow = v >= 1 ? "↑" : v <= -1 ? "↓" : "→";
        return `${arrow} ${I18n.t("{v} %").replace("{v}", Math.abs(v).toFixed(0))}`;
    }

    function providerNote() {
        const p = App.profile || ({});
        if (!App.profileId || !p || Object.keys(p).length === 0)
            return "";
        if (Number(p.total || 0) === 0)
            return I18n.t("Замеров по этому каналу нет.");
        const parts = [];
        if (p.best_day && p.best_score !== null && p.best_score !== undefined)
            parts.push(I18n.t("Лучший день: {d} · {v}")
                .replace("{d}", root.fmtDay(p.best_day))
                .replace("{v}", root.fmt(p.best_score)));
        if (Number(p.error_runs || 0) > 0)
            parts.push(I18n.t("неудачных замеров: {n}").replace("{n}", root.fmt(p.error_runs, 0)));
        return parts.join(" · ");
    }

    function h2hPairedScoreText() {
        const h = App.h2h || ({});
        const pa = h.paired || ({});
        if (!pa.days)
            return "";
        let t = I18n.t("{a} лучше в {x} дн., {b} — в {y} дн., поровну {z}");
        t = t.replace("{a}", (h.a && h.a.name) || App.h2hA)
             .replace("{b}", (h.b && h.b.name) || App.h2hB)
             .replace("{x}", root.fmt(pa.a_days, 0))
             .replace("{y}", root.fmt(pa.b_days, 0))
             .replace("{z}", root.fmt(pa.tie_days, 0));
        return t;
    }

    function h2hPairedDetail() {
        const h = App.h2h || ({});
        const pa = h.paired || ({});
        if (!pa.days)
            return "";
        let t = I18n.t("Парных дней: {n} — только дни, когда оба канала замерялись в одну дату.")
            .replace("{n}", root.fmt(pa.days, 0));
        if (pa.median_delta !== null && pa.median_delta !== undefined)
            t += " " + I18n.t("Медиана разницы балла по этим дням: {v}")
                .replace("{v}", root.fmt(pa.median_delta));
        if (pa.few_data)
            t += " " + I18n.t("Мало парных дней — вывод предварительный.");
        return t;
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
            parts.push(I18n.t("пинг {v} мс").replace("{v}", root.fmt(row.ping_median)));
        if (row.up_median !== null && row.up_median !== undefined)
            parts.push(I18n.t("↑ {v} Мбит/с").replace("{v}", root.fmt(row.up_median)));
        if (row.jitter_median !== null && row.jitter_median !== undefined)
            parts.push(I18n.t("джиттер {v} мс").replace("{v}", root.fmt(row.jitter_median)));
        if (row.loss_median !== null && row.loss_median !== undefined)
            parts.push(I18n.t("потери {v} %").replace("{v}", root.fmt(row.loss_median)));
        if (row.last_seen)
            parts.push(I18n.t("последний замер {d}").replace("{d}", root.fmtDay(row.last_seen)));
        if (row.few_data)
            parts.push(I18n.t("мало данных: меньше {n} замеров").replace("{n}", "3"));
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
                    label: I18n.t("Лучший день")
                    value: root.fmtDay(App.kpis.best_day)
                    hint: App.kpis.best_day
                        ? I18n.t("{n} зам. · score {s}")
                            .replace("{n}", root.fmt(App.kpis.best_day_runs, 0))
                            .replace("{s}", root.fmt(App.kpis.best_day_score))
                        : ""
                }

                KpiCard {
                    accent: true
                    label: I18n.t("Лучший провайдер")
                    value: (App.kpis.best_provider && (App.kpis.best_provider.name || App.kpis.best_provider.target_id)) || "—"
                    hint: App.kpis.best_provider && App.kpis.best_provider.score_median !== null && App.kpis.best_provider.score_median !== undefined
                        ? I18n.t("score {s}").replace("{s}", root.fmt(App.kpis.best_provider.score_median))
                        : ""
                }

                KpiCard {
                    label: I18n.t("Медиана ↓")
                    value: App.kpis.down_median !== null && App.kpis.down_median !== undefined
                        ? root.fmt(App.kpis.down_median) + " " + I18n.t("Мбит/с")
                        : "—"
                    hint: App.kpis.up_median !== null && App.kpis.up_median !== undefined
                        ? I18n.t("↑ {v} Мбит/с").replace("{v}", root.fmt(App.kpis.up_median))
                        : ""
                }

                KpiCard {
                    label: I18n.t("Тренд недели")
                    value: root.trendValue()
                    hint: I18n.t("к прошлой неделе")
                }

                KpiCard {
                    label: I18n.t("Свежесть")
                    value: root.ageText(App.kpis.last_run)
                    hint: App.kpis.last_run
                        ? I18n.t("{n} дн. с прогонами").replace("{n}", root.fmt(App.kpis.days_with_runs, 0))
                        : ""
                }

                KpiCard {
                    label: I18n.t("Медиана пинга")
                    value: App.kpis.ping_median !== null && App.kpis.ping_median !== undefined
                        ? root.fmt(App.kpis.ping_median) + " " + I18n.t("мс")
                        : "—"
                    hint: I18n.t("по успешным замерам")
                }
            }

            Card {
                title: I18n.t("Год: медиана score по дням")
                subtitle: I18n.t("Чем ярче клетка, тем выше балл. Клик по дню — детали за этот день.")

                Text {
                    Layout.alignment: Qt.AlignRight
                    Layout.fillWidth: true
                    horizontalAlignment: Text.AlignRight
                    text: I18n.t("за год")
                    color: Colours.colours.onSurfaceVariant
                    font: Tokens.font.label.small
                }

                Heatmap {
                    Layout.fillWidth: true
                    kind: "year"
                    cells: (App.year && App.year.cells) || []
                    bounds: (App.year && App.year.bounds) || []
                    selectedDay: App.selectedDay
                    onDayClicked: day => App.loadDay(App.selectedDay === day ? "" : day)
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
                title: I18n.t("Часы × дни недели: медиана ↓")
                subtitle: I18n.t("Когда канал быстрее: медиана Download по часу и дню недели.")

                Heatmap {
                    Layout.fillWidth: true
                    kind: "hours"
                    cells: (App.hours && App.hours.cells) || []
                    bounds: (App.hours && App.hours.bounds) || []
                }
            }

            DayDetail {
                visible: App.selectedDay !== ""
                day: App.selectedDay
                detail: App.dayDetail || ({})
                runs: App.dayRuns || []
                onClosed: App.loadDay("")
            }
        }
    }

    // --- Leaderboard ---------------------------------------------------------
    ColumnLayout {
        visible: App.statsTab === "leaderboard" && root.connected
        Layout.fillWidth: true
        spacing: Tokens.spacing.extraSmall

        SectionHeader { text: I18n.t("Рейтинг провайдеров") }

        Text {
            Layout.fillWidth: true
            Layout.leftMargin: Tokens.padding.small
            text: I18n.t("Медианы за год по всем замерам. «*» — меньше {n} замеров, такой строке рано в рейтинг.").replace("{n}", "3")
            color: Colours.colours.onSurfaceVariant
            font: Tokens.font.body.small
            wrapMode: Text.Wrap
        }

        Flow {
            Layout.fillWidth: true
            Layout.topMargin: Tokens.spacing.small
            spacing: Tokens.spacing.small

            Text {
                Layout.alignment: Qt.AlignVCenter
                text: I18n.t("Сортировка")
                color: Colours.colours.onSurfaceVariant
                font: Tokens.font.label.medium
            }

            CsComboBox {
                options: App.sortOptions
                value: (App.sortOptions[App.sortKey] || App.sortOptions[0]).value
                tooltip: I18n.t("По какому столбцу сортировать рейтинг")
                onSelected: value => {
                    const idx = App.sortOptions.findIndex(o => o.value === value);
                    if (idx >= 0)
                        App.sortKey = idx;
                }
            }
        }

        RowLayout {
            visible: (App.sortedBoard || []).length > 0
            Layout.fillWidth: true
            Layout.leftMargin: Tokens.padding.largeIncreased
            Layout.rightMargin: Tokens.padding.largeIncreased
            Layout.topMargin: Tokens.spacing.small
            spacing: Tokens.spacing.small

            Text { Layout.fillWidth: true; text: I18n.t("Провайдер"); color: Colours.colours.onSurfaceVariant; font: Tokens.font.label.small; wrapMode: Text.Wrap }
            Text { Layout.preferredWidth: Tokens.font.label.small.pointSize * 6.2; horizontalAlignment: Text.AlignRight; text: I18n.t("замеров"); color: Colours.colours.onSurfaceVariant; font: Tokens.font.label.small; wrapMode: Text.Wrap }
            Text { Layout.preferredWidth: Tokens.font.label.small.pointSize * 4.6; horizontalAlignment: Text.AlignRight; text: "↓"; color: Colours.colours.onSurfaceVariant; font: Tokens.font.label.small }
            Text { Layout.preferredWidth: Tokens.font.label.small.pointSize * 4.2; horizontalAlignment: Text.AlignRight; text: I18n.t("балл"); color: Colours.colours.onSurfaceVariant; font: Tokens.font.label.small; wrapMode: Text.Wrap }
        }

        Text {
            visible: (App.sortedBoard || []).length === 0
            Layout.fillWidth: true
            Layout.topMargin: Tokens.spacing.large
            Layout.bottomMargin: Tokens.spacing.large
            Layout.leftMargin: Tokens.padding.small
            text: I18n.t("За год замеров нет — сделайте прогон замера")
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

                    first: lbRow.index === 0
                    last: lbRow.index === (App.sortedBoard || []).length - 1
                    implicitHeight: lbLayout.implicitHeight + Tokens.padding.medium * 2

                    HoverHandler { id: lbHover }

                    ToolTip {
                        id: lbTip
                        visible: lbHover.hovered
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

                    CsStateLayer {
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

                    RowLayout {
                        id: lbLayout
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: Tokens.padding.largeIncreased
                        anchors.rightMargin: Tokens.padding.largeIncreased
                        spacing: Tokens.spacing.small

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: Tokens.spacing.extraSmall

                            Text {
                                Layout.alignment: Qt.AlignVCenter
                                text: String(lbRow.index + 1) + "."
                                color: Colours.colours.onSurfaceVariant
                                font: Tokens.font.label.medium
                            }

                            CsIcon {
                                Layout.alignment: Qt.AlignVCenter
                                text: root.isDirectTarget(lbRow.modelData.target_id) ? "lan" : "vpn_lock"
                                color: root.isDirectTarget(lbRow.modelData.target_id) ? Colours.colours.tertiary : Colours.colours.primary
                                fontStyle: Tokens.font.icon.small
                            }

                            Text {
                                Layout.fillWidth: true
                                Layout.alignment: Qt.AlignVCenter
                                text: (lbRow.modelData.name || lbRow.modelData.target_id || "—") + (lbRow.modelData.few_data ? " *" : "")
                                color: Colours.colours.onSurface
                                font: Tokens.font.body.small
                                wrapMode: Text.Wrap
                            }
                        }

                        Text {
                            Layout.preferredWidth: Tokens.font.label.small.pointSize * 6.2
                            horizontalAlignment: Text.AlignRight
                            text: root.fmt(lbRow.modelData.runs, 0)
                            color: Colours.colours.onSurfaceVariant
                            font: Tokens.font.label.medium
                        }

                        Text {
                            Layout.preferredWidth: Tokens.font.label.small.pointSize * 4.6
                            horizontalAlignment: Text.AlignRight
                            text: root.fmt(lbRow.modelData.down_median)
                            color: Colours.colours.onSurface
                            font: Tokens.font.label.medium
                        }

                        Text {
                            Layout.preferredWidth: Tokens.font.label.small.pointSize * 4.2
                            horizontalAlignment: Text.AlignRight
                            text: root.fmt(lbRow.modelData.score_median)
                            color: Colours.colours.primary
                            font: Tokens.font.title.small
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

        SectionHeader { text: I18n.t("Два провайдера против друг друга") }

        SegmentedList {
            SettingRow {
                label: I18n.t("Первый")
                first: true

                CsComboBox {
                    options: root.providerOptions
                    value: App.h2hA
                    placeholder: I18n.t("Выберите канал")
                    tooltip: I18n.t("Канал, который сравниваем")
                    onSelected: value => {
                        App.h2hA = value;
                        App.loadH2H();
                    }
                }
            }

            SettingRow {
                label: I18n.t("Второй")
                last: true

                CsComboBox {
                    options: root.providerOptions
                    value: App.h2hB
                    placeholder: I18n.t("Выберите канал")
                    tooltip: I18n.t("Канал, с которым сравниваем")
                    onSelected: value => {
                        App.h2hB = value;
                        App.loadH2H();
                    }
                }
            }
        }

        Text {
            visible: App.h2hA === "" || App.h2hB === ""
            Layout.fillWidth: true
            Layout.topMargin: Tokens.spacing.small
            Layout.leftMargin: Tokens.padding.small
            text: I18n.t("Выберите два разных провайдера")
            color: Colours.colours.onSurfaceVariant
            font: Tokens.font.body.medium
            wrapMode: Text.Wrap
        }

        Text {
            visible: App.h2hA !== "" && App.h2hB !== "" && App.h2hA === App.h2hB
            Layout.fillWidth: true
            Layout.topMargin: Tokens.spacing.small
            Layout.leftMargin: Tokens.padding.small
            text: I18n.t("Выбран один и тот же провайдер — сравнивать нечего")
            color: Colours.colours.onSurfaceVariant
            font: Tokens.font.body.medium
            wrapMode: Text.Wrap
        }

        ColumnLayout {
            visible: !!(App.h2hA !== "" && App.h2hB !== "" && App.h2hA !== App.h2hB && App.h2h && App.h2h.metrics)
            Layout.fillWidth: true
            Layout.topMargin: Tokens.spacing.small
            spacing: Tokens.spacing.extraSmall

            // Wide header with the real provider names and a separate unit column.
            RowLayout {
                visible: !root.compactH2H
                Layout.fillWidth: true
                Layout.leftMargin: Tokens.padding.largeIncreased
                Layout.rightMargin: Tokens.padding.largeIncreased
                spacing: Tokens.spacing.small

                Text { Layout.fillWidth: true; text: I18n.t("метрика"); color: Colours.colours.onSurfaceVariant; font: Tokens.font.label.small; wrapMode: Text.Wrap }
                Text { Layout.preferredWidth: Tokens.font.label.small.pointSize * 4.8; horizontalAlignment: Text.AlignLeft; text: I18n.t("ед."); color: Colours.colours.onSurfaceVariant; font: Tokens.font.label.small; wrapMode: Text.Wrap }
                Text { Layout.preferredWidth: root.h2hValueWidth; horizontalAlignment: Text.AlignRight; text: (App.h2h.a && App.h2h.a.name) || App.h2hA; color: Colours.colours.onSurfaceVariant; font: Tokens.font.label.small; wrapMode: Text.Wrap }
                Text { Layout.preferredWidth: root.h2hValueWidth; horizontalAlignment: Text.AlignRight; text: (App.h2h.b && App.h2h.b.name) || App.h2hB; color: Colours.colours.onSurfaceVariant; font: Tokens.font.label.small; wrapMode: Text.Wrap }

                Text {
                    id: deltaHeader
                    Layout.preferredWidth: root.h2hValueWidth
                    horizontalAlignment: Text.AlignRight
                    text: I18n.t("разница")
                    color: Colours.colours.onSurfaceVariant
                    font: Tokens.font.label.small
                    wrapMode: Text.Wrap
                    HoverHandler { id: deltaHeaderHover }
                }

                ToolTip {
                    id: deltaTip
                    visible: deltaHeaderHover.hovered
                    delay: 450
                    text: I18n.t("▲ — у первого больше, ▼ — меньше; зелёная — лучше для первого, красная — хуже; = — одинаково")
                    background: Rectangle {
                        color: Colours.colours.inverseSurface
                        radius: Tokens.rounding.medium
                    }
                    contentItem: Text {
                        text: deltaTip.text
                        color: Colours.colours.inverseOnSurface
                        font: Tokens.font.label.small
                        wrapMode: Text.Wrap
                    }
                }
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
                                text: root.metricLabel(metricRow.modelData.key)
                                color: Colours.colours.onSurface
                                font: Tokens.font.body.small
                                wrapMode: Text.Wrap
                            }

                            Text {
                                Layout.preferredWidth: Tokens.font.label.small.pointSize * 4.8
                                text: root.metricUnit(metricRow.modelData.key)
                                color: Colours.colours.onSurfaceVariant
                                font: Tokens.font.label.small
                                wrapMode: Text.Wrap
                            }

                            Text {
                                Layout.preferredWidth: root.h2hValueWidth
                                horizontalAlignment: Text.AlignRight
                                text: root.fmt(metricRow.modelData.a)
                                color: metricRow.modelData.winner === "a" ? Colours.colours.primary : Colours.colours.onSurface
                                font: metricRow.modelData.winner === "a" ? Tokens.font.title.small : Tokens.font.label.medium
                                wrapMode: Text.Wrap
                            }

                            Text {
                                Layout.preferredWidth: root.h2hValueWidth
                                horizontalAlignment: Text.AlignRight
                                text: root.fmt(metricRow.modelData.b)
                                color: metricRow.modelData.winner === "b" ? Colours.colours.primary : Colours.colours.onSurface
                                font: metricRow.modelData.winner === "b" ? Tokens.font.title.small : Tokens.font.label.medium
                                wrapMode: Text.Wrap
                            }

                            Text {
                                Layout.preferredWidth: root.h2hValueWidth
                                horizontalAlignment: Text.AlignRight
                                text: root.deltaText(metricRow.modelData)
                                color: root.deltaColor(metricRow.modelData)
                                font: Tokens.font.label.medium
                                wrapMode: Text.Wrap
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

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: Tokens.spacing.small

                                Text {
                                    Layout.fillWidth: true
                                    text: root.metricLabel(metricRow.modelData.key)
                                    color: Colours.colours.onSurface
                                    font: Tokens.font.body.small
                                    wrapMode: Text.Wrap
                                }

                                Text {
                                    text: root.metricUnit(metricRow.modelData.key)
                                    color: Colours.colours.onSurfaceVariant
                                    font: Tokens.font.label.small
                                    wrapMode: Text.Wrap
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: Tokens.spacing.small

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 0

                                    Text {
                                        Layout.fillWidth: true
                                        text: (App.h2h.a && App.h2h.a.name) || App.h2hA
                                        color: Colours.colours.onSurfaceVariant
                                        font: Tokens.font.label.small
                                        wrapMode: Text.Wrap
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: root.fmt(metricRow.modelData.a)
                                        color: metricRow.modelData.winner === "a" ? Colours.colours.primary : Colours.colours.onSurface
                                        font: metricRow.modelData.winner === "a" ? Tokens.font.title.small : Tokens.font.label.medium
                                        wrapMode: Text.Wrap
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 0

                                    Text {
                                        Layout.fillWidth: true
                                        text: (App.h2h.b && App.h2h.b.name) || App.h2hB
                                        color: Colours.colours.onSurfaceVariant
                                        font: Tokens.font.label.small
                                        wrapMode: Text.Wrap
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: root.fmt(metricRow.modelData.b)
                                        color: metricRow.modelData.winner === "b" ? Colours.colours.primary : Colours.colours.onSurface
                                        font: metricRow.modelData.winner === "b" ? Tokens.font.title.small : Tokens.font.label.medium
                                        wrapMode: Text.Wrap
                                    }
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 0

                                    Text {
                                        Layout.fillWidth: true
                                        text: I18n.t("разница")
                                        color: Colours.colours.onSurfaceVariant
                                        font: Tokens.font.label.small
                                        wrapMode: Text.Wrap
                                    }

                                    Text {
                                        Layout.fillWidth: true
                                        text: root.deltaText(metricRow.modelData)
                                        color: root.deltaColor(metricRow.modelData)
                                        font: Tokens.font.label.medium
                                        wrapMode: Text.Wrap
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Paired-day score.
            Text {
                visible: !!(App.h2h.paired && App.h2h.paired.days > 0)
                Layout.fillWidth: true
                Layout.topMargin: Tokens.spacing.medium
                Layout.leftMargin: Tokens.padding.small
                text: root.h2hPairedScoreText()
                color: Colours.colours.onSurface
                font: Tokens.font.title.small
                wrapMode: Text.Wrap
            }

            Text {
                visible: !!(App.h2h.paired && App.h2h.paired.days > 0)
                Layout.fillWidth: true
                Layout.leftMargin: Tokens.padding.small
                text: root.h2hPairedDetail()
                color: Colours.colours.onSurfaceVariant
                font: Tokens.font.body.small
                wrapMode: Text.Wrap
            }

            Text {
                visible: !!(App.h2h.paired && App.h2h.paired.days === 0)
                Layout.fillWidth: true
                Layout.topMargin: Tokens.spacing.medium
                Layout.leftMargin: Tokens.padding.small
                text: I18n.t("Парных дней нет: каналы замерялись в разные даты.")
                color: Colours.colours.onSurface
                font: Tokens.font.title.small
                wrapMode: Text.Wrap
            }

            Text {
                visible: !!(App.h2h.paired && App.h2h.paired.days === 0)
                Layout.fillWidth: true
                Layout.leftMargin: Tokens.padding.small
                text: I18n.t("Счёт по дням не считается, сравнивайте медианы выше.")
                color: Colours.colours.onSurfaceVariant
                font: Tokens.font.body.small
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

        SectionHeader { text: I18n.t("Один канал: как он держится") }

        SegmentedList {
            SettingRow {
                label: I18n.t("Канал")
                first: true
                last: true

                CsComboBox {
                    options: root.providerOptions
                    value: App.profileId
                    placeholder: I18n.t("Выберите канал")
                    tooltip: I18n.t("Канал, который разбираем")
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
            Layout.topMargin: Tokens.spacing.small
            Layout.leftMargin: Tokens.padding.small
            text: I18n.t("Выберите канал")
            color: Colours.colours.onSurfaceVariant
            font: Tokens.font.body.medium
            wrapMode: Text.Wrap
        }

        ColumnLayout {
            visible: App.profileId !== "" && !!App.profile && Object.keys(App.profile).length > 0
            Layout.fillWidth: true
            spacing: Tokens.spacing.medium

            Text {
                visible: root.providerNote() !== ""
                Layout.fillWidth: true
                Layout.leftMargin: Tokens.padding.small
                Layout.topMargin: Tokens.spacing.small
                text: root.providerNote()
                color: Colours.colours.onSurfaceVariant
                font: Tokens.font.body.small
                wrapMode: Text.Wrap
            }

            GridLayout {
                Layout.fillWidth: true
                columns: root.kpiColumns
                columnSpacing: Tokens.spacing.medium
                rowSpacing: Tokens.spacing.medium

                KpiCard {
                    accent: true
                    label: I18n.t("Балл")
                    value: root.fmt(App.profile.metrics ? App.profile.metrics.score : null)
                    hint: App.profile.few_data
                        ? I18n.t("мало замеров: меньше {n}").replace("{n}", "3")
                        : I18n.t("медиана за год")
                }

                KpiCard {
                    label: I18n.t("Пинг")
                    value: root.fmt(App.profile.metrics ? App.profile.metrics.ping : null)
                    hint: I18n.t("мс")
                }

                KpiCard {
                    label: I18n.t("Скорость ↓")
                    value: root.fmt(App.profile.metrics ? App.profile.metrics.down : null)
                    hint: I18n.t("Мбит/с")
                }

                KpiCard {
                    label: I18n.t("Скорость ↑")
                    value: root.fmt(App.profile.metrics ? App.profile.metrics.up : null)
                    hint: I18n.t("Мбит/с")
                }

                KpiCard {
                    label: I18n.t("Замеров")
                    value: root.fmt(App.profile.runs, 0)
                    hint: I18n.t("{n} дн. с замерами").replace("{n}", root.fmt(App.profile.days_with_runs, 0))
                }
            }

            Card {
                title: I18n.t("История по дням: медиана балла за день")

                Heatmap {
                    Layout.fillWidth: true
                    kind: "year"
                    cells: (App.profileYear && App.profileYear.cells) || []
                    bounds: (App.profileYear && App.profileYear.bounds) || []
                    selectedDay: App.selectedDay
                    onDayClicked: day => App.loadDay(App.selectedDay === day ? "" : day)
                }
            }

            Card {
                title: I18n.t("Часы × дни недели: медиана балла")

                Heatmap {
                    Layout.fillWidth: true
                    kind: "hours"
                    cells: (App.profileHours && App.profileHours.cells) || []
                    bounds: (App.profileHours && App.profileHours.bounds) || []
                }
            }

            DayDetail {
                visible: App.selectedDay !== ""
                day: App.selectedDay
                detail: App.dayDetail || ({})
                runs: App.dayRuns || []
                onClosed: App.loadDay("")
            }
        }
    }
}
