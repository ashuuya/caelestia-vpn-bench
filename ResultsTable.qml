// SPDX-License-Identifier: GPL-3.0-or-later
//
// All benchmark targets as a Nexus segmented list: connected rows, 2 px gaps,
// wide table or narrow stacked content, row badges and the two-item row menu.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Caelestia.Config

ColumnLayout {
    id: root

    property var results: []
    property bool busy: App.running || App.switching
    property string openMenuId: ""

    Layout.fillWidth: true
    spacing: Tokens.spacing.extraSmall

    readonly property bool wide: root.width >= Tokens.font.label.small.pointSize * 96

    // Rebuilt whenever the target list, results, selection, current tunnel or
    // best target changes. Each row carries its precomputed display state.
    readonly property var rows: {
        const incoming = root.results || [];
        const byId = {};
        for (let i = 0; i < incoming.length; ++i)
            byId[incoming[i].targetId] = incoming[i];

        let targets = (App.targets || []).slice();
        if (targets.length === 0 && incoming.length > 0) {
            targets = incoming.map(r => ({
                id: r.targetId,
                name: r.name || r.targetId,
                protocol: r.protocol || "",
                isDirect: !!r.isDirect
            }));
        }

        const selected = App.selectedIds || [];
        const running = !!App.running;
        const progressTarget = App.progressTarget || "";
        const snap = App.snapshot || {};
        const activeIface = snap.active_iface ? String(snap.active_iface) : "";
        const activeOn = !root.busy;

        const scoreOf = t => {
            const r = byId[t.id];
            if (!r || r.status !== "ok" || r.score === null || r.score === undefined)
                return -Infinity;
            const n = Number(r.score);
            return isFinite(n) ? n : -Infinity;
        };
        const downOf = t => {
            const r = byId[t.id];
            if (!r || r.status !== "ok" || r.down === null || r.down === undefined)
                return -Infinity;
            const n = Number(r.down);
            return isFinite(n) ? n : -Infinity;
        };
        const hasOk = t => {
            const r = byId[t.id];
            return !!(r && r.status === "ok");
        };

        const direct = targets.filter(t => t.isDirect);
        const vpn = targets.filter(t => !t.isDirect);
        const anyVpnOk = vpn.some(hasOk);
        if (anyVpnOk) {
            vpn.sort((a, b) => {
                const oa = hasOk(a) ? 1 : 0;
                const ob = hasOk(b) ? 1 : 0;
                if (oa !== ob)
                    return ob - oa;
                const sa = scoreOf(a);
                const sb = scoreOf(b);
                if (sa !== sb)
                    return sb - sa;
                return downOf(b) - downOf(a);
            });
        }

        let bestId = "";
        if (!running && App.best && App.best.target_id)
            bestId = String(App.best.target_id);
        if (bestId === "" || running) {
            let bestScore = -Infinity;
            let bestTid = "";
            for (const t of vpn) {
                const s = scoreOf(t);
                if (hasOk(t) && s > bestScore) {
                    bestScore = s;
                    bestTid = t.id;
                }
            }
            if (running || bestId === "")
                bestId = bestTid;
        }

        const out = [];
        const ordered = direct.concat(vpn);
        for (const t of ordered) {
            const r = byId[t.id] || null;
            const enabled = selected.indexOf(t.id) >= 0;
            let state = "untested";
            let errorText = "";
            if (r) {
                if (r.status === "ok")
                    state = "ok";
                else if (r.status === "skipped")
                    state = "skipped";
                else if (r.status === "pending")
                    state = "pending";
                else if (r.status === "running")
                    state = "running";
                else {
                    state = "error";
                    errorText = r.error ? String(r.error) : String(r.status || "");
                }
            } else if (running) {
                if (!enabled)
                    state = "not-selected";
                else if (progressTarget === t.id)
                    state = "running";
                else
                    state = "pending";
            } else {
                state = enabled ? "untested" : "not-selected";
            }
            const isActive = t.isDirect ? activeIface === "" : activeIface === t.id;
            const isBest = state === "ok" && !t.isDirect && t.id === bestId;
            const isRunning = state === "running";
            out.push({
                id: t.id,
                name: t.name || t.id,
                protocol: t.protocol || "",
                isDirect: !!t.isDirect,
                target: t,
                result: r,
                state: state,
                errorText: errorText,
                enabled: enabled,
                muted: !enabled,
                best: isBest,
                active: isActive,
                showActive: isActive && activeOn,
                running: isRunning,
                highlighted: isBest || isRunning || (isActive && activeOn)
            });
        }
        return out;
    }

    function num(value, digits) {
        if (value === null || value === undefined)
            return "—";
        const n = Number(value);
        if (!isFinite(n))
            return "—";
        return n.toFixed(digits === undefined ? 1 : digits);
    }

    function stateText(row) {
        if (row.state === "untested")
            return I18n.t("Не проверялся");
        if (row.state === "not-selected")
            return I18n.t("Пропуск в групповом замере");
        if (row.state === "pending")
            return I18n.t("В очереди на замер…");
        if (row.state === "running")
            return I18n.t("Выполняется измерение…");
        if (row.state === "skipped")
            return I18n.t("Остановлено пользователем");
        if (row.state === "error")
            return I18n.t("Ошибка:") + " " + (row.errorText !== "" ? row.errorText : "—");
        return "—";
    }

    function stateColor(row) {
        if (row.state === "error")
            return Colours.colours.error;
        if (row.state === "running" || row.state === "pending")
            return Colours.colours.primary;
        return Colours.colours.onSurfaceVariant;
    }

    function narrowSummary(row) {
        const r = row.result;
        if (!r)
            return root.stateText(row);
        const ms = I18n.t("мс");
        const mbps = I18n.t("Мбит/с");
        const parts = [];
        parts.push(r.exitLoc || "—");
        parts.push(I18n.t("Пинг") + " " + root.num(r.ping, 1) + " " + ms + " (±" + root.num(r.jitter, 1) + ")");
        parts.push("TTFB " + root.num(r.ttfb, 0) + " " + ms);
        parts.push("↓ " + root.num(r.down, 1) + " " + mbps);
        parts.push("↑ " + root.num(r.up, 1) + " " + mbps);
        if (row.isDirect)
            parts.push(I18n.t("Эталон ISP"));
        else
            parts.push(I18n.t("Балл") + " " + root.num(r.score, 1) + "/100");
        return parts.join(" · ");
    }

    // Column headers (not a list row).
    RowLayout {
        visible: root.wide && root.rows.length > 0
        Layout.fillWidth: true
        Layout.leftMargin: Tokens.padding.largeIncreased
        Layout.rightMargin: Tokens.padding.medium
        spacing: Tokens.spacing.small

        Text { Layout.fillWidth: true; Layout.preferredWidth: Tokens.font.label.small.pointSize * 16; text: I18n.t("ПОДКЛЮЧЕНИЕ"); color: Colours.colours.onSurfaceVariant; font: Tokens.font.label.small; wrapMode: Text.Wrap }
        Text { Layout.preferredWidth: Tokens.font.label.small.pointSize * 6.8; horizontalAlignment: Text.AlignRight; text: I18n.t("ВЫХОД"); color: Colours.colours.onSurfaceVariant; font: Tokens.font.label.small; wrapMode: Text.Wrap }
        Text { Layout.preferredWidth: Tokens.font.label.small.pointSize * 9.8; horizontalAlignment: Text.AlignRight; text: I18n.t("ПИНГ / ДЖИТТЕР"); color: Colours.colours.onSurfaceVariant; font: Tokens.font.label.small; wrapMode: Text.Wrap }
        Text { Layout.preferredWidth: Tokens.font.label.small.pointSize * 4.4; horizontalAlignment: Text.AlignRight; text: I18n.t("TTFB"); color: Colours.colours.onSurfaceVariant; font: Tokens.font.label.small }
        Text { Layout.preferredWidth: Tokens.font.label.small.pointSize * 8.2; horizontalAlignment: Text.AlignRight; text: I18n.t("↓ СКАЧИВАНИЕ"); color: Colours.colours.onSurfaceVariant; font: Tokens.font.label.small; wrapMode: Text.Wrap }
        Text { Layout.preferredWidth: Tokens.font.label.small.pointSize * 7.8; horizontalAlignment: Text.AlignRight; text: I18n.t("↑ ОТДАЧА"); color: Colours.colours.onSurfaceVariant; font: Tokens.font.label.small; wrapMode: Text.Wrap }
        Text { Layout.preferredWidth: Tokens.font.label.small.pointSize * 5.4; horizontalAlignment: Text.AlignRight; text: I18n.t("БАЛЛ"); color: Colours.colours.onSurfaceVariant; font: Tokens.font.label.small }
        Item { Layout.preferredWidth: Tokens.font.label.small.pointSize * 4.0 }
    }

    SegmentedList {
        visible: root.rows.length > 0

        Repeater {
            model: root.rows

            delegate: ConnectedRect {
                id: rowRect

                required property var modelData
                required property int index

                readonly property var row: rowRect.modelData

                Layout.fillWidth: true
                first: rowRect.index === 0
                last: rowRect.index === root.rows.length - 1
                color: rowRect.row.highlighted
                    ? Colours.colours.surfaceContainerHigh
                    : Colours.layer(Colours.colours.surfaceContainer, 1)
                opacity: rowRect.row.muted ? 0.55 : 1
                implicitHeight: (root.wide ? wideRow.implicitHeight : narrowRow.implicitHeight) + Tokens.padding.medium * 2

                // Hover/press state layer with the row's own shape.
                CsStateLayer {
                    anchors.fill: parent
                    topLeftRadius: rowRect.topLeftRadius
                    topRightRadius: rowRect.topRightRadius
                    bottomLeftRadius: rowRect.bottomLeftRadius
                    bottomRightRadius: rowRect.bottomRightRadius
                    onClicked: root.openMenuId = ""
                }

                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.RightButton
                    onClicked: {
                        if (root.busy)
                            return;
                        root.openMenuId = root.openMenuId === rowRect.row.id ? "" : rowRect.row.id;
                    }
                }

                Rectangle {
                    visible: rowRect.row.best || rowRect.row.showActive
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.leftMargin: Tokens.padding.extraSmall
                    anchors.topMargin: Tokens.padding.small
                    anchors.bottomMargin: Tokens.padding.small
                    width: Tokens.spacing.extraSmall
                    radius: Tokens.rounding.full
                    color: rowRect.row.best ? Colours.colours.tertiary : Colours.colours.primary
                }

                RowLayout {
                    id: wideRow

                    visible: root.wide
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: Tokens.padding.largeIncreased
                    anchors.rightMargin: Tokens.padding.medium
                    spacing: Tokens.spacing.small

                    RowLayout {
                        Layout.fillWidth: true
                        Layout.preferredWidth: Tokens.font.label.small.pointSize * 16
                        Layout.alignment: Qt.AlignVCenter
                        spacing: Tokens.spacing.extraSmall

                        CsIcon {
                            Layout.alignment: Qt.AlignVCenter
                            text: rowRect.row.isDirect ? "lan" : "vpn_lock"
                            color: rowRect.row.isDirect ? Colours.colours.tertiary : Colours.colours.primary
                            fontStyle: Tokens.font.icon.small
                        }

                        Text {
                            id: wideName

                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            text: rowRect.row.name
                            color: Colours.colours.onSurface
                            font: Tokens.font.body.medium
                            wrapMode: Text.Wrap

                            HoverHandler { id: wideNameHover }
                        }

                        ToolTip {
                            id: rowTip1

                            visible: wideNameHover.hovered
                            delay: 450
                            text: rowRect.row.isDirect
                                ? I18n.t("Прямой маршрут провайдера")
                                : rowRect.row.name + " (" + rowRect.row.id + " · " + rowRect.row.protocol + ")"
                            background: Rectangle {
                                color: Colours.colours.inverseSurface
                                radius: Tokens.rounding.medium
                            }
                            contentItem: Text {
                                text: rowTip1.text
                                color: Colours.colours.inverseOnSurface
                                font: Tokens.font.label.small
                                wrapMode: Text.Wrap
                            }
                        }

                        CsIcon {
                            visible: rowRect.row.best
                            Layout.alignment: Qt.AlignVCenter
                            text: "star"
                            fill: 1
                            color: Colours.colours.tertiary
                            fontStyle: Tokens.font.icon.small
                        }

                        Rectangle {
                            visible: rowRect.row.showActive
                            Layout.alignment: Qt.AlignVCenter
                            implicitWidth: Tokens.spacing.small
                            implicitHeight: Tokens.spacing.small
                            radius: Tokens.rounding.full
                            color: Colours.colours.primary
                        }
                    }

                    // Successful result: exit, ping/jitter, TTFB, download, upload, score.
                    Text {
                        visible: rowRect.row.state === "ok"
                        Layout.preferredWidth: Tokens.font.label.small.pointSize * 6.8
                        horizontalAlignment: Text.AlignRight
                        text: rowRect.row.result ? (rowRect.row.result.exitLoc || "—") : "—"
                        color: Colours.colours.onSurface
                        font: Tokens.font.label.medium
                        wrapMode: Text.Wrap
                    }

                    Text {
                        id: widePing

                        visible: rowRect.row.state === "ok"
                        Layout.preferredWidth: Tokens.font.label.small.pointSize * 9.8
                        horizontalAlignment: Text.AlignRight
                        text: rowRect.row.result
                            ? root.num(rowRect.row.result.ping, 1) + " / " + root.num(rowRect.row.result.jitter, 1) + " " + I18n.t("мс")
                            : "—"
                        color: Colours.colours.onSurface
                        font: Tokens.font.label.medium
                        wrapMode: Text.Wrap

                        HoverHandler { id: pingHover }
                    }

                    ToolTip {
                        id: rowTip2

                        visible: pingHover.hovered && rowRect.row.result && Number(rowRect.row.result.loss) > 0
                        delay: 450
                        text: rowRect.row.result
                            ? I18n.t("Потери пакетов:") + " " + root.num(rowRect.row.result.loss, 1) + "%"
                            : ""
                        background: Rectangle {
                            color: Colours.colours.inverseSurface
                            radius: Tokens.rounding.medium
                        }
                        contentItem: Text {
                            text: rowTip2.text
                            color: Colours.colours.inverseOnSurface
                            font: Tokens.font.label.small
                            wrapMode: Text.Wrap
                        }
                    }

                    Text {
                        visible: rowRect.row.state === "ok"
                        Layout.preferredWidth: Tokens.font.label.small.pointSize * 4.4
                        horizontalAlignment: Text.AlignRight
                        text: rowRect.row.result
                            ? root.num(rowRect.row.result.ttfb, 0) + " " + I18n.t("мс")
                            : "—"
                        color: Colours.colours.onSurface
                        font: Tokens.font.label.medium
                        wrapMode: Text.Wrap
                    }

                    Text {
                        visible: rowRect.row.state === "ok"
                        Layout.preferredWidth: Tokens.font.label.small.pointSize * 8.2
                        horizontalAlignment: Text.AlignRight
                        text: rowRect.row.result
                            ? root.num(rowRect.row.result.down, 1) + " " + I18n.t("Мбит/с")
                            : "—"
                        color: Colours.colours.onSurface
                        font: Tokens.font.label.medium
                        wrapMode: Text.Wrap
                    }

                    Text {
                        visible: rowRect.row.state === "ok"
                        Layout.preferredWidth: Tokens.font.label.small.pointSize * 7.8
                        horizontalAlignment: Text.AlignRight
                        text: rowRect.row.result
                            ? root.num(rowRect.row.result.up, 1) + " " + I18n.t("Мбит/с")
                            : "—"
                        color: Colours.colours.onSurface
                        font: Tokens.font.label.medium
                        wrapMode: Text.Wrap
                    }

                    Text {
                        visible: rowRect.row.state === "ok"
                        Layout.preferredWidth: Tokens.font.label.small.pointSize * 5.4
                        horizontalAlignment: Text.AlignRight
                        text: rowRect.row.isDirect
                            ? I18n.t("Эталон")
                            : (rowRect.row.result ? root.num(rowRect.row.result.score, 1) : "—")
                        color: rowRect.row.best ? Colours.colours.tertiary : Colours.colours.onSurface
                        font: Tokens.font.label.medium
                        wrapMode: Text.Wrap
                    }

                    // Non-ok state takes the metric area instead of fake numbers.
                    Text {
                        visible: rowRect.row.state !== "ok"
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignRight
                        text: root.stateText(rowRect.row)
                        color: root.stateColor(rowRect.row)
                        font: Tokens.font.label.medium
                        wrapMode: Text.Wrap
                    }

                    CsButton {
                        id: wideMenuButton

                        Layout.preferredWidth: Tokens.font.label.small.pointSize * 4.0
                        icon: "more_vert"
                        flat: true
                        enabled: !root.busy
                        onClicked: root.openMenuId = root.openMenuId === rowRect.row.id ? "" : rowRect.row.id

                        ToolTip {
                            id: rowTip3

                            visible: wideMenuButton.hovered
                            delay: 450
                            text: I18n.t("Действия для этой точки (или правый клик по строке)")
                            background: Rectangle {
                                color: Colours.colours.inverseSurface
                                radius: Tokens.rounding.medium
                            }
                            contentItem: Text {
                                text: rowTip3.text
                                color: Colours.colours.inverseOnSurface
                                font: Tokens.font.label.small
                                wrapMode: Text.Wrap
                            }
                        }
                    }
                }

                ColumnLayout {
                    id: narrowRow

                    visible: !root.wide
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: Tokens.padding.largeIncreased
                    anchors.rightMargin: Tokens.padding.medium
                    spacing: Tokens.spacing.extraSmall

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Tokens.spacing.extraSmall

                        CsIcon {
                            Layout.alignment: Qt.AlignVCenter
                            text: rowRect.row.isDirect ? "lan" : "vpn_lock"
                            color: rowRect.row.isDirect ? Colours.colours.tertiary : Colours.colours.primary
                            fontStyle: Tokens.font.icon.small
                        }

                        Text {
                            id: narrowName

                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignVCenter
                            text: rowRect.row.name
                            color: Colours.colours.onSurface
                            font: Tokens.font.body.medium
                            wrapMode: Text.Wrap

                            HoverHandler { id: narrowNameHover }
                        }

                        CsIcon {
                            visible: rowRect.row.best
                            Layout.alignment: Qt.AlignVCenter
                            text: "star"
                            fill: 1
                            color: Colours.colours.tertiary
                            fontStyle: Tokens.font.icon.small
                        }

                        Rectangle {
                            visible: rowRect.row.showActive
                            Layout.alignment: Qt.AlignVCenter
                            implicitWidth: Tokens.spacing.small
                            implicitHeight: Tokens.spacing.small
                            radius: Tokens.rounding.full
                            color: Colours.colours.primary
                        }

                        CsButton {
                            id: narrowMenuButton

                            icon: "more_vert"
                            flat: true
                            enabled: !root.busy
                            onClicked: root.openMenuId = root.openMenuId === rowRect.row.id ? "" : rowRect.row.id
                        }
                    }

                    ToolTip {
                        id: rowTip4

                        visible: narrowNameHover.hovered
                        delay: 450
                        text: rowRect.row.isDirect
                            ? I18n.t("Прямой маршрут провайдера")
                            : rowRect.row.name + " (" + rowRect.row.id + " · " + rowRect.row.protocol + ")"
                        background: Rectangle {
                            color: Colours.colours.inverseSurface
                            radius: Tokens.rounding.medium
                        }
                        contentItem: Text {
                            text: rowTip4.text
                            color: Colours.colours.inverseOnSurface
                            font: Tokens.font.label.small
                            wrapMode: Text.Wrap
                        }
                    }

                    Text {
                        visible: rowRect.row.state === "ok"
                        Layout.fillWidth: true
                        text: root.narrowSummary(rowRect.row)
                        color: Colours.colours.onSurfaceVariant
                        font: Tokens.font.label.small
                        wrapMode: Text.Wrap
                    }

                    Text {
                        visible: rowRect.row.state !== "ok"
                        Layout.fillWidth: true
                        text: root.stateText(rowRect.row)
                        color: root.stateColor(rowRect.row)
                        font: Tokens.font.label.medium
                        wrapMode: Text.Wrap
                    }
                }

                // Two-entry row menu (also opened by right-clicking the row).
                Popup {
                    id: rowMenu

                    parent: rowRect
                    x: Math.max(Tokens.spacing.extraSmall, rowRect.width - width - Tokens.padding.small)
                    y: rowRect.height + Tokens.spacing.extraSmall
                    width: Math.max(Tokens.font.body.medium.pointSize * 22, Tokens.font.label.medium.pointSize * 26)
                    padding: Tokens.padding.extraSmall
                    visible: root.openMenuId === rowRect.row.id && !root.busy
                    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
                    onClosed: {
                        if (root.openMenuId === rowRect.row.id)
                            root.openMenuId = "";
                    }

                    background: Rectangle {
                        color: Colours.colours.surfaceContainerLow
                        radius: Tokens.rounding.large
                    }

                    contentItem: ColumnLayout {
                        spacing: Tokens.spacing.extraSmall

                        Rectangle {
                            id: testItem

                            readonly property bool allowed: !root.busy

                            Layout.fillWidth: true
                            Layout.preferredHeight: testItemRow.implicitHeight + Tokens.padding.small * 2
                            radius: Tokens.rounding.medium
                            color: Colours.alpha(Colours.colours.surfaceContainerLow, 0)
                            opacity: testItem.allowed ? 1 : 0.38

                            RowLayout {
                                id: testItemRow

                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.leftMargin: Tokens.padding.small
                                anchors.rightMargin: Tokens.padding.small
                                spacing: Tokens.spacing.small

                                CsIcon {
                                    Layout.alignment: Qt.AlignVCenter
                                    text: "play_arrow"
                                    color: Colours.colours.onSurface
                                    fontStyle: Tokens.font.icon.small
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: I18n.t("Проверить эту точку")
                                    color: Colours.colours.onSurface
                                    font: Tokens.font.label.medium
                                    wrapMode: Text.Wrap
                                }
                            }

                            CsStateLayer {
                                anchors.fill: parent
                                topLeftRadius: testItem.radius
                                topRightRadius: testItem.radius
                                bottomLeftRadius: testItem.radius
                                bottomRightRadius: testItem.radius
                                enabled: testItem.allowed
                                onClicked: {
                                    root.openMenuId = "";
                                    App.runSingle(rowRect.row.id);
                                }
                            }
                        }

                        Rectangle {
                            id: switchItem

                            readonly property bool allowed: !root.busy && !rowRect.row.active

                            Layout.fillWidth: true
                            Layout.preferredHeight: switchItemRow.implicitHeight + Tokens.padding.small * 2
                            radius: Tokens.rounding.medium
                            color: Colours.alpha(Colours.colours.surfaceContainerLow, 0)
                            opacity: switchItem.allowed ? 1 : 0.38

                            RowLayout {
                                id: switchItemRow

                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                anchors.leftMargin: Tokens.padding.small
                                anchors.rightMargin: Tokens.padding.small
                                spacing: Tokens.spacing.small

                                CsIcon {
                                    Layout.alignment: Qt.AlignVCenter
                                    text: "power_settings_new"
                                    color: Colours.colours.onSurface
                                    fontStyle: Tokens.font.icon.small
                                }

                                Text {
                                    Layout.fillWidth: true
                                    text: rowRect.row.active
                                        ? I18n.t("Активен сейчас")
                                        : (rowRect.row.isDirect ? I18n.t("Отключить VPN") : I18n.t("Включить этот VPN"))
                                    color: Colours.colours.onSurface
                                    font: Tokens.font.label.medium
                                    wrapMode: Text.Wrap
                                }
                            }

                            CsStateLayer {
                                anchors.fill: parent
                                topLeftRadius: switchItem.radius
                                topRightRadius: switchItem.radius
                                bottomLeftRadius: switchItem.radius
                                bottomRightRadius: switchItem.radius
                                enabled: switchItem.allowed
                                onClicked: {
                                    root.openMenuId = "";
                                    App.switchTarget(rowRect.row.id);
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
