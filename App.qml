// SPDX-License-Identifier: GPL-3.0-or-later
//
// Application state shared by all pages. Talks to the daemon only through
// Backend; no measurements or statistics are computed in QML.

pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "GaugeMath.js" as GaugeMath

Singleton {
    id: root

    property bool connected: Backend.connected
    property bool bootSettingsLoaded: false
    property string version: Version.version
    property string daemonVersion: ""
    property bool _restartingDaemon: false
    property var targets: []
    property var snapshot: ({})
    property string activeSummary: ""
    property var settings: ({
        score_preset: "balanced",
        target_mode: "selective",
        auto_apply_best: false,
        direct_mode: "yandex_ru",
        duration_mode: "standard",
        lang: "ru",
        disabled_targets: [],
        gauge_expanded: true
    })
    property var selectedIds: []
    property var lastResults: []
    property string lastPreset: "balanced"
    property var best: null

    // Statistics
    property string scope: "vpn"
    property int days: 365
    property string statsTab: "overview"
    property var board: []
    property var kpis: ({})
    property var year: ({cells: [], bounds: [], today: ""})
    property var hours: ({cells: [], bounds: []})
    property var names: ({})
    property int totalRuns: 0
    property var lastRuns: []
    property bool statsLoaded: false
    property int sortKey: 0
    property string h2hA: ""
    property string h2hB: ""
    property var h2h: ({})
    property string profileId: ""
    property var profile: ({})
    property var profileYear: ({cells: [], bounds: [], today: ""})
    property var profileHours: ({cells: [], bounds: []})
    property string selectedDay: ""
    property var dayDetail: ({})
    property var dayRuns: []

    // Live run
    property bool running: false
    property bool switching: false
    property bool runCancelled: false
    property string runError: ""
    property string progressText: ""
    property int progressIndex: 0
    property int progressTotal: 0
    property real progressValue: 0
    property real progressFraction: 0
    property string progressTarget: ""
    property var liveResults: []
    property string finalSummary: ""
    property bool appliedBest: false
    property var progressSamples: []
    property string livePhase: ""
    property real livePingMs: 0
    property real liveJitterMs: 0
    property real liveSpeedMbps: 0
    property bool gaugeHasSpeed: false
    property var livePingSamples: []
    property int gaugeRunSeq: 0

    // UI
    property string page: "bench"
    property string toastText: ""
    property bool toastError: false
    property bool settingsBusy: false

    readonly property string _configDir: {
        const xdg = Quickshell.env("XDG_CONFIG_HOME");
        if (xdg && xdg !== "")
            return xdg + "/caelestia-vpn-bench-2";
        const home = Quickshell.env("HOME");
        return (home && home !== "" ? home : "") + "/.config/caelestia-vpn-bench-2";
    }
    readonly property string _settingsPath: root._configDir + "/settings.json"

    readonly property var scopeOptions: [
        { value: "vpn", text: I18n.t("Только VPN") },
        { value: "all", text: I18n.t("Всё, включая Direct") },
        { value: "direct", text: I18n.t("Только Direct") }
    ]
    // Original board sorting: score, ping, download, upload. Ping sorts
    // ascending; the other three descending; missing values always go last.
    readonly property var sortOptions: [
        { value: "score", text: I18n.t("Балл"), key: "score_median", asc: false },
        { value: "ping", text: I18n.t("Пинг"), key: "ping_median", asc: true },
        { value: "down", text: I18n.t("↓"), key: "down_median", asc: false },
        { value: "up", text: I18n.t("↑"), key: "up_median", asc: false }
    ]
    readonly property var sortedBoard: {
        const opt = root.sortOptions[root.sortKey] || root.sortOptions[0];
        const key = opt.key;
        const arr = (root.board || []).slice();
        arr.sort((a, b) => {
            const av = a[key], bv = b[key];
            const am = av === null || av === undefined;
            const bm = bv === null || bv === undefined;
            if (am !== bm)
                return am ? 1 : -1;
            if (!am && av !== bv) {
                const an = Number(av), bn = Number(bv);
                if (isFinite(an) && isFinite(bn) && an !== bn)
                    return opt.asc ? an - bn : bn - an;
            }
            return String(a.name || a.target_id || "").localeCompare(String(b.name || b.target_id || ""));
        });
        return arr;
    }

    function showToast(text, error) {
        root.toastText = text;
        root.toastError = !!error;
        toastTimer.restart();
    }

    FileView {
        id: bootSettingsFile
        path: root._settingsPath
        onLoaded: root.applyBootSettings(text())
        onLoadFailed: root.bootSettingsLoaded = true
    }

    Timer {
        id: toastTimer
        interval: 4500
        onTriggered: root.toastText = ""
    }

    Timer {
        id: daemonRestartTimer
        interval: 6000
        onTriggered: root._restartingDaemon = false
    }

    Timer {
        interval: 12000
        repeat: true
        running: Backend.connected && !root.running && !root.switching
        onTriggered: root.loadStatus(false)
    }

    Connections {
        target: Backend
        function onConnectedChanged() {
            root.connected = Backend.connected;
            if (Backend.connected)
                root.loadStatus(true);
        }
        function onEvent(name, data) {
            root.handleEvent(name, data);
        }
    }

    Component.onCompleted: {
        if (Backend.connected)
            root.loadStatus(true);
    }

    function applyBootSettings(raw) {
        try {
            const parsed = JSON.parse(String(raw ?? ""));
            if (parsed && (parsed.lang === "en" || parsed.lang === "ru"))
                I18n.setLanguage(parsed.lang);
        } catch (e) {
            // Missing or malformed settings fall back to the default language;
            // the daemon response remains authoritative after startup.
        }
        root.bootSettingsLoaded = true;
    }

    function _targetName(id) {
        for (const t of root.targets)
            if (t.id === id)
                return t.name || t.displayName || id;
        return (root.names && root.names[id]) || id;
    }

    function targetById(id) {
        for (const t of root.targets)
            if (t.id === id)
                return t;
        return null;
    }

    function _normTarget(t) {
        return {
            id: String(t.id ?? t.target_id ?? ""),
            name: String(t.name ?? t.display_name ?? t.displayName ?? t.id ?? ""),
            protocol: String(t.protocol ?? ""),
            isDirect: !!(t.is_direct ?? t.isDirect ?? false),
            isP2p: !!(t.is_p2p ?? t.isP2p ?? false),
            hasSelective: t.has_selective ?? t.hasSelective ?? true,
            hasFull: t.has_full ?? t.hasFull ?? true
        };
    }

    function _normResult(r) {
        r = r || ({});
        const status = String(r.status ?? "");
        return {
            targetId: String(r.target_id ?? r.targetId ?? ""),
            name: String(r.display_name ?? r.name ?? r.displayName ?? root._targetName(r.target_id ?? r.targetId ?? "")),
            protocol: String(r.protocol ?? ""),
            isDirect: !!(r.is_direct ?? r.isDirect ?? false),
            status: status,
            error: String(r.error ?? ""),
            ping: Number(r.ping_ms ?? r.ping ?? 0),
            jitter: Number(r.jitter_ms ?? r.jitter ?? 0),
            ttfb: Number(r.ttfb_ms ?? r.ttfb ?? 0),
            loss: Number(r.loss_pct ?? r.loss ?? 0),
            down: Number(r.download_mbps ?? r.down ?? 0),
            up: Number(r.upload_mbps ?? r.up ?? 0),
            score: r.score === null || r.score === undefined ? null : Number(r.score),
            backendNote: String(r.backend_note ?? r.backendNote ?? ""),
            measuredAt: String(r.measured_at ?? r.measuredAt ?? ""),
            exitLoc: String(r.exit_loc ?? r.exitLoc ?? "")
        };
    }

    function _normBoardRow(b) {
        b = b || ({});
        return {
            target_id: String(b.target_id ?? b.targetId ?? ""),
            name: String(b.name ?? root._targetName(b.target_id ?? b.targetId ?? "")),
            runs: Number(b.runs ?? 0),
            score_median: b.score_median ?? null,
            score_best: b.score_best ?? null,
            ping_median: b.ping_median ?? null,
            jitter_median: b.jitter_median ?? null,
            down_median: b.down_median ?? null,
            up_median: b.up_median ?? null,
            loss_median: b.loss_median ?? null,
            last_seen: String(b.last_seen ?? ""),
            few_data: !!b.few_data
        };
    }

    function loadStatus(initial, notifyRefresh) {
        Backend.request("status", {}, function(r, err) {
            if (!r) {
                if (initial)
                    root.runError = I18n.t("Нет связи с сервисом замеров") + (err ? ": " + err : "");
                return;
            }
            if (initial)
                root.runError = "";
            const dv = String(r.version ?? "");
            root.daemonVersion = dv;
            root.version = Version.version;
            if (dv !== "" && dv !== Version.version && !root._restartingDaemon) {
                root._restartingDaemon = true;
                daemonRestartTimer.restart();
                Backend.request("shutdown", {}, function() {});
            } else if (dv === Version.version) {
                root._restartingDaemon = false;
            }
            root.targets = (r.targets || []).map(root._normTarget);
            root.snapshot = r.snapshot || ({});
            root.activeSummary = String(r.active_summary ?? "");
            const s = r.settings || root.settings;
            root.settings = {
                score_preset: s.score_preset || "balanced",
                target_mode: s.target_mode || "selective",
                auto_apply_best: !!s.auto_apply_best,
                direct_mode: s.direct_mode || "yandex_ru",
                duration_mode: s.duration_mode || "standard",
                lang: s.lang === "en" ? "en" : "ru",
                disabled_targets: s.disabled_targets || [],
                gauge_expanded: s.gauge_expanded !== false
            };
            I18n.setLanguage(root.settings.lang);
            const validIds = root.targets.map(t => t.id);
            const disabled = root.settings.disabled_targets || [];
            const available = validIds.filter(id => disabled.indexOf(id) < 0);
            if (root.selectedIds.length === 0 || !root.selectedIds.some(id => validIds.indexOf(id) >= 0))
                root.selectedIds = available.length > 0 ? available : validIds.slice();
            else
                root.selectedIds = root.selectedIds.filter(id => validIds.indexOf(id) >= 0);
            root.lastResults = (r.last_results || []).map(root._normResult);
            root.lastPreset = String(r.last_preset ?? root.settings.score_preset);
            root.best = r.best || null;
            if (!root.h2hA && validIds.length > 0)
                root.h2hA = validIds[0];
            if (!root.h2hB && validIds.length > 1)
                root.h2hB = validIds.find(id => id !== root.h2hA) || "";
            if (!root.profileId && validIds.length > 0)
                root.profileId = validIds[0];
            if (notifyRefresh) {
                const vpnCount = root.targets.filter(t => !t.isDirect).length;
                root.showToast(I18n.t("Обновлено") + " · " + I18n.t("Уникальных VPN") + ": " + vpnCount, false);
            }
        });
    }

    function updateSetting(key, value) {
        if ((root.running || root.switching) && key !== "lang" && key !== "gauge_expanded") {
            root.showToast(I18n.t("Идёт замер — дождитесь завершения"), true);
            return;
        }
        const next = Object.assign({}, root.settings);
        next[key] = value;
        root.settings = next;
        if (key === "lang")
            I18n.setLanguage(value);
        root.settingsBusy = true;
        Backend.request("setSettings", { settings: { [key]: value } }, function(r, err) {
            root.settingsBusy = false;
            if (!r) {
                root.showToast(I18n.t("Ошибка запроса") + ": " + err, true);
                root.loadStatus(false);
                return;
            }
            if (r.settings)
                root.settings = Object.assign({}, root.settings, r.settings);
        });
    }

    function saveSettingsGroup(group) {
        if (root.running || root.switching) {
            root.showToast(I18n.t("Идёт замер — дождитесь завершения"), true);
            return;
        }
        const s = root.settings;
        const patch = group === "switch"
            ? { auto_apply_best: !!s.auto_apply_best, target_mode: s.target_mode, score_preset: s.score_preset }
            : { duration_mode: s.duration_mode, direct_mode: s.direct_mode };
        root.settingsBusy = true;
        Backend.request("setSettings", { settings: patch }, function(r, err) {
            root.settingsBusy = false;
            if (!r) {
                root.showToast(I18n.t(group === "switch"
                    ? "Не удалось сохранить параметры переключения"
                    : "Не удалось сохранить параметры замера"), true);
                return;
            }
            if (r.settings)
                root.settings = r.settings;
            root.showToast(I18n.t(group === "switch"
                ? "Параметры переключения сохранены"
                : "Параметры замера сохранены"), false);
        });
    }

    function refreshEnvironment() {
        if (root.running || root.switching) {
            root.showToast(I18n.t("Идёт замер — дождитесь завершения"), true);
            return;
        }
        root.loadStatus(false, true);
    }

    function selectChannelGroup(mode) {
        if (root.running || root.switching) {
            root.showToast(I18n.t("Идёт замер — дождитесь завершения"), true);
            return;
        }
        const ids = mode === "all" ? root.targets.map(t => t.id)
                  : mode === "vpn" ? root.targets.filter(t => !t.isDirect).map(t => t.id)
                  : [];
        root.selectedIds = ids;
        root.updateSetting("disabled_targets", root.targets.map(t => t.id).filter(id => ids.indexOf(id) < 0));
    }

    function toggleChannel(id) {
        if (root.running || root.switching) {
            root.showToast(I18n.t("Идёт замер — дождитесь завершения"), true);
            return;
        }
        const idx = root.selectedIds.indexOf(id);
        if (idx >= 0)
            root.selectedIds = root.selectedIds.filter(x => x !== id);
        else
            root.selectedIds = root.selectedIds.concat([id]);
        const ids = root.targets.map(t => t.id);
        const disabled = ids.filter(x => root.selectedIds.indexOf(x) < 0);
        root.updateSetting("disabled_targets", disabled);
    }

    function setAllChannels(selected) {
        if (root.running || root.switching) {
            root.showToast(I18n.t("Идёт замер — дождитесь завершения"), true);
            return;
        }
        root.selectedIds = selected ? root.targets.map(t => t.id) : [];
        root.updateSetting("disabled_targets", selected ? [] : root.targets.map(t => t.id));
    }

    function setScope(value) {
        if (root.scope === value)
            return;
        root.scope = value;
        root.selectedDay = "";
        root.dayDetail = ({});
        root.dayRuns = [];
        root.refreshStats();
    }

    function refreshStats() {
        if (!Backend.connected)
            return;
        root.loadStats();
    }

    function loadStats() {
        const reqScope = root.scope;
        const reqDays = root.days;
        Backend.request("stats", { action: "overview", days: reqDays, scope: reqScope }, function(r, err) {
            if (reqScope !== root.scope || reqDays !== root.days)
                return;
            if (!r) {
                root.showToast(I18n.t("Ошибка запроса") + ": " + err, true);
                return;
            }
            root.board = (r.board || []).map(root._normBoardRow);
            root.kpis = r.kpis || ({});
            root.year = r.year || ({cells: [], bounds: [], today: ""});
            root.hours = r.hours || ({cells: [], bounds: []});
            root.names = r.names || ({});
            root.totalRuns = Number(r.total_runs ?? 0);
            root.lastRuns = r.last_runs || [];
            root.statsLoaded = true;
            // Keep head-to-head and provider selections inside the scoped board.
            const boardIds = root.board.map(b => b.target_id);
            if (boardIds.length > 0) {
                if (boardIds.indexOf(root.h2hA) < 0)
                    root.h2hA = boardIds[0];
                if (root.h2hB === root.h2hA || boardIds.indexOf(root.h2hB) < 0)
                    root.h2hB = boardIds.find(id => id !== root.h2hA) || "";
                if (boardIds.indexOf(root.profileId) < 0)
                    root.profileId = boardIds[0];
            } else {
                root.h2hA = "";
                root.h2hB = "";
                root.profileId = "";
                root.h2h = ({});
                root.profile = ({});
                root.profileYear = ({cells: [], bounds: [], today: ""});
                root.profileHours = ({cells: [], bounds: []});
            }
            // Dependent tabs load only after the board and selections are current.
            if (root.statsTab === "h2h")
                root.loadH2H();
            else if (root.statsTab === "provider")
                root.loadProvider();
            if (root.selectedDay !== "")
                root.loadDay(root.selectedDay);
        });
    }

    function loadH2H() {
        const boardIds = (root.board || []).map(b => b.target_id);
        if (!root.statsLoaded || !root.h2hA || !root.h2hB || root.h2hA === root.h2hB
                || boardIds.indexOf(root.h2hA) < 0 || boardIds.indexOf(root.h2hB) < 0) {
            root.h2h = ({});
            return;
        }
        const reqA = root.h2hA;
        const reqB = root.h2hB;
        const reqScope = root.scope;
        Backend.request("stats", {
            action: "headtohead", a: reqA, b: reqB,
            days: root.days, scope: reqScope
        }, function(r, err) {
            if (root.h2hA !== reqA || root.h2hB !== reqB || root.scope !== reqScope)
                return;
            if (!r) {
                root.showToast(I18n.t("Ошибка запроса") + ": " + err, true);
                return;
            }
            root.h2h = r;
        });
    }

    function loadProvider() {
        const boardIds = (root.board || []).map(b => b.target_id);
        if (!root.statsLoaded || !root.profileId || boardIds.indexOf(root.profileId) < 0) {
            root.profile = ({});
            root.profileYear = ({cells: [], bounds: [], today: ""});
            root.profileHours = ({cells: [], bounds: []});
            return;
        }
        const reqId = root.profileId;
        const reqScope = root.scope;
        Backend.request("stats", {
            action: "provider", target_id: reqId,
            days: root.days, scope: reqScope
        }, function(r, err) {
            if (root.profileId !== reqId || root.scope !== reqScope)
                return;
            if (!r) {
                root.showToast(I18n.t("Ошибка запроса") + ": " + err, true);
                return;
            }
            root.profile = r.profile || ({});
            root.profileYear = r.year || ({cells: [], bounds: [], today: ""});
            root.profileHours = r.hours || ({cells: [], bounds: []});
        });
    }

    function loadDay(day) {
        root.selectedDay = day || "";
        if (!root.selectedDay) {
            root.dayDetail = ({});
            root.dayRuns = [];
            return;
        }
        const reqDay = root.selectedDay;
        const reqScope = root.scope;
        Backend.request("stats", {
            action: "day", day: reqDay, days: root.days, scope: reqScope
        }, function(r, err) {
            if (root.selectedDay !== reqDay || root.scope !== reqScope)
                return;
            if (!r) {
                root.showToast(I18n.t("Ошибка запроса") + ": " + err, true);
                return;
            }
            root.dayDetail = r.day || ({});
            root.dayRuns = r.runs || [];
        });
    }

    function setStatsTab(tab) {
        root.statsTab = tab;
        if (!root.statsLoaded) {
            root.loadStats();
            return;
        }
        if (tab === "h2h")
            root.loadH2H();
        else if (tab === "provider")
            root.loadProvider();
    }

    function exportStats(format) {
        Backend.request("export", {
            format: format, days: root.days, scope: root.scope
        }, function(r, err) {
            if (!r) {
                root.showToast(I18n.t("Ошибка запроса") + ": " + err, true);
                return;
            }
            root.showToast(I18n.t("Выгружено строк:") + " " + String(r.count ?? 0) + " → " + String(r.path ?? ""), false);
        });
    }

    function startRun(ids) {
        if (root.running || root.switching)
            return;
        if (!ids || ids.length === 0) {
            root.showToast(I18n.t("Выберите хотя бы один канал"), true);
            return;
        }
        root.running = true;
        root.runCancelled = false;
        root.runError = "";
        root.progressText = "";
        root.progressIndex = 0;
        root.progressTotal = ids.length;
        root.progressValue = 0;
        root.progressFraction = 0;
        root.liveResults = [];
        root.progressSamples = [];
        root.livePhase = "";
        root.livePingMs = 0;
        root.liveJitterMs = 0;
        root.liveSpeedMbps = 0;
        root.gaugeHasSpeed = false;
        root.livePingSamples = [];
        root.gaugeRunSeq += 1;
        root.appliedBest = false;
        const params = {
            only: ids,
            preset: root.settings.score_preset,
            mode: root.settings.target_mode,
            duration_mode: root.settings.duration_mode,
            direct_mode: root.settings.direct_mode,
            apply_best: root.settings.auto_apply_best,
            trigger: "manual"
        };
        Backend.request("run", params, function(r, err) {
            if (!r) {
                root.running = false;
                root.runError = String(err || "error");
                root.showToast(I18n.t("Ошибка") + ": " + root.runError, true);
                return;
            }
            if (r.started !== undefined && !r.started)
                root.running = false;
        });
    }

    function runBench() {
        root.startRun(root.selectedIds.slice());
    }

    function runSingle(id) {
        root.startRun([id]);
    }

    function cancelRun() {
        if (!root.running)
            return;
        Backend.request("cancel", {}, function(r, err) {
            if (!r)
                root.showToast(I18n.t("Ошибка запроса") + ": " + err, true);
        });
    }

    function switchBest() {
        if (root.running || root.switching) {
            root.showToast(I18n.t("Идёт замер — дождитесь завершения"), true);
            return;
        }
        root.switching = true;
        root.runError = "";
        const bestName = root.best && root.best.display_name ? String(root.best.display_name) : "";
        root.progressText = I18n.t("Переключение сети на") + (bestName !== "" ? " «" + bestName + "»…" : "…");
        Backend.request("switchBest", {
            preset: root.settings.score_preset,
            mode: root.settings.target_mode
        }, function(r, err) {
            root.switching = false;
            root.progressText = "";
            if (!r) {
                root.showToast(err || I18n.t("Нечего применять"), true);
                return;
            }
            root.activeSummary = String(r.summary ?? root.activeSummary);
            root.showToast(I18n.t("Лучший включён") + ": " + root.activeSummary, false);
            root.loadStatus(false);
        });
    }

    function switchTarget(id) {
        if (root.running || root.switching) {
            root.showToast(I18n.t("Идёт замер — дождитесь завершения"), true);
            return;
        }
        const tgt = root.targetById(id);
        if (!tgt) {
            root.showToast(I18n.t("Канал не найден") + ": " + id, true);
            return;
        }
        root.switching = true;
        root.runError = "";
        root.progressText = I18n.t("Переключение сети на") + " «" + tgt.name + "»…";
        Backend.request("switchTarget", {
            target_id: id,
            mode: root.settings.target_mode
        }, function(r, err) {
            root.switching = false;
            root.progressText = "";
            if (!r) {
                const msg = String(err || "");
                root.runError = msg;
                root.showToast(I18n.t("Ошибка переключения") + ": " + msg, true);
                root.loadStatus(false);
                return;
            }
            root.activeSummary = String(r.summary ?? root.activeSummary);
            root.showToast(I18n.t("Активно") + ": " + root.activeSummary, false);
            root.loadStatus(false);
        });
    }

    function clearReport() {
        if (root.running || root.switching) {
            root.showToast(I18n.t("Идёт замер — дождитесь завершения"), true);
            return;
        }
        Backend.request("clear", {}, function(r, err) {
            if (!r) {
                root.showToast(I18n.t("Ошибка запроса") + ": " + err, true);
                return;
            }
            root.lastResults = [];
            root.best = null;
            root.finalSummary = "";
            root.progressText = "";
            root.progressFraction = 0;
            root.liveResults = [];
            root.livePhase = "";
            root.livePingMs = 0;
            root.liveJitterMs = 0;
            root.liveSpeedMbps = 0;
            root.gaugeHasSpeed = false;
            root.livePingSamples = [];
            root.runCancelled = false;
            root.runError = "";
            root.showToast(I18n.t("Сохранённые результаты замеров очищены"), false);
            root.loadStatus(false);
        });
    }

    function handleEvent(name, data) {
        if (name === "progress") {
            const phase = String(data.phase ?? "");
            const targetId = String(data.target_id ?? "");
            const value = Number(data.value ?? 0);
            const frac = Number(data.fraction ?? 0);
            const targetChanged = targetId !== root.progressTarget;
            root.progressIndex = Number(data.index ?? root.progressIndex);
            root.progressTotal = Number(data.total ?? root.progressTotal);
            root.progressTarget = targetId;
            root.progressText = String(data.text ?? "");
            root.livePhase = phase;
            root.progressValue = isFinite(value) ? value : 0;
            if (isFinite(frac))
                root.progressFraction = Math.max(root.progressFraction, GaugeMath.clamp(frac, 0, 1));
            if (targetChanged) {
                root.livePingMs = 0;
                root.liveJitterMs = 0;
                root.liveSpeedMbps = 0;
                root.gaugeHasSpeed = false;
                root.livePingSamples = [];
            }
            const arr = root.progressSamples.slice();
            arr.push({ index: root.progressIndex, total: root.progressTotal,
                       targetId: targetId, phase: phase, text: root.progressText,
                       value: root.progressValue, fraction: root.progressFraction });
            if (arr.length > 400)
                arr.shift();
            root.progressSamples = arr;

            if (phase === "ping") {
                if (GaugeMath.valid(value) && value > 0) {
                    root.livePingMs = value;
                    const samples = root.livePingSamples.slice();
                    samples.push(value);
                    if (samples.length > 10)
                        samples.shift();
                    root.livePingSamples = samples;
                    const live = GaugeMath.liveJitter(samples);
                    if (isFinite(live))
                        root.liveJitterMs = live;
                }
            } else if (phase === "download" || phase === "upload") {
                if (GaugeMath.valid(value)) {
                    root.liveSpeedMbps = value;
                    root.gaugeHasSpeed = true;
                }
            }
        } else if (name === "target") {
            const nr = root._normResult(data);
            const arr = root.liveResults.filter(x => x.targetId !== nr.targetId);
            arr.push(nr);
            root.liveResults = arr;
            if (nr.targetId === root.progressTarget) {
                if (GaugeMath.valid(nr.ping) && nr.ping > 0)
                    root.livePingMs = nr.ping;
                if (GaugeMath.valid(nr.jitter))
                    root.liveJitterMs = nr.jitter;
            }
        } else if (name === "finished") {
            root.livePhase = "connect";
            root.running = false;
            const results = (data && data.results) ? data.results.map(root._normResult) : root.liveResults.slice();
            root.liveResults = results;
            root.lastResults = results;
            root.runCancelled = !!(data && (data.cancelled ?? data.run_cancelled));
            root.appliedBest = !!(data && (data.applied_best ?? data.appliedBest));
            root.finalSummary = String(data?.final_summary ?? data?.finalSummary ?? root.activeSummary);
            root.progressText = root.runCancelled ? I18n.t("Замер отменён") : I18n.t("Готово");
            root.progressFraction = 1;
            root.progressValue = 0;
            if (root.runCancelled)
                root.showToast(I18n.t("Замер отменён"), false);
            else if (root.appliedBest)
                root.showToast(I18n.t("Проверка завершена") + ": " + I18n.t("Лучший включён"), false);
            else
                root.showToast(I18n.t("Проверка завершена"), false);
            root.loadStatus(false);
            root.loadStats();
            if (root.statsTab === "h2h")
                root.loadH2H();
            else if (root.statsTab === "provider")
                root.loadProvider();
        } else if (name === "failed") {
            root.running = false;
            root.runError = String((data && data.error) || "error");
            root.showToast(I18n.t("Ошибка") + ": " + root.runError, true);
        }
    }
}
