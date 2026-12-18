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
        return parts.join(" · ");
    }

    function scoreMain(row) {
        if (row.state !== "ok")
            return "—";
        if (row.isDirect)
            return I18n.t("Эталон");
        return row.result ? root.num(row.result.score, 1) : "—";
    }

    function scoreCaption(row) {
        if (row.state !== "ok")
            return "";
        if (row.isDirect)
            return "ISP";
        return "/100";
    }

    function scoreFont(row) {
        if (row.state === "ok" && row.isDirect)
            return Tokens.font.title.small;
        return Tokens.font.title.large;
    }

    function scoreColor(row) {
        if (row.state !== "ok" || row.isDirect)
            return Colours.colours.onSurfaceVariant;
        return row.best ? Colours.colours.primary : Colours.colours.onSurface;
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
                implicitHeight: rowLayout.implicitHeight + Tokens.padding.medium * 2

                // Hover/press state layer with the row's own shape.
                CsStateLayer {
                    anchors.fill: parent
                    topLeftRadius: rowRect.topLeftRadius
                    topRightRadius: rowRect.topRightRadius
                    bottomLeftRadius: rowRect.bottomLeftRadius
                    bottomRightRadius: rowRect.bottomRightRadius
                    onClicked: root.openMenuId = ""
                }

                // Row context menu is opened only by right click.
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
                    id: rowLayout

                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: Tokens.padding.largeIncreased
                    anchors.rightMargin: Tokens.padding.largeIncreased
                    spacing: Tokens.spacing.medium

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        spacing: Tokens.spacing.extraSmall
                        opacity: rowRect.row.muted ? 0.55 : 1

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
                                id: targetName

                                Layout.fillWidth: true
                                Layout.alignment: Qt.AlignVCenter
                                text: rowRect.row.name
                                color: Colours.colours.onSurface
                                font: Tokens.font.body.medium
                                wrapMode: Text.Wrap

                                HoverHandler { id: targetNameHover }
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

                        ToolTip {
                            id: nameTip

                            visible: targetNameHover.hovered
                            delay: 450
                            text: rowRect.row.isDirect
                                ? I18n.t("Прямой маршрут провайдера")
                                : rowRect.row.name + " (" + rowRect.row.id + " · " + rowRect.row.protocol + ")"
                            background: Rectangle {
                                color: Colours.colours.inverseSurface
                                radius: Tokens.rounding.medium
                            }
                            contentItem: Text {
                                text: nameTip.text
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

                    RowLayout {
                        Layout.alignment: Qt.AlignVCenter
                        spacing: Tokens.spacing.medium

                        ColumnLayout {
                            Layout.alignment: Qt.AlignVCenter
                            Layout.preferredWidth: Tokens.font.title.large.pointSize * 4.2
                            spacing: 0
                            opacity: rowRect.row.muted ? 0.55 : 1

                            Text {
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignRight
                                text: root.scoreMain(rowRect.row)
                                color: root.scoreColor(rowRect.row)
                                font: root.scoreFont(rowRect.row)
                                wrapMode: Text.Wrap
                            }

                            Text {
                                visible: root.scoreCaption(rowRect.row) !== ""
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignRight
                                text: root.scoreCaption(rowRect.row)
                                color: Colours.colours.onSurfaceVariant
                                font: Tokens.font.label.small
                                wrapMode: Text.Wrap
                            }
                        }

                        CsCheckbox {
                            Layout.alignment: Qt.AlignVCenter
                            checked: rowRect.row.enabled
                            enabled: !root.busy
                            onToggled: value => {
                                if (!root.busy && rowRect.row.enabled !== value)
                                    App.toggleChannel(rowRect.row.id);
                            }
                        }
                    }
                }

                // Two-entry row menu, opened only by right-clicking the row.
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
