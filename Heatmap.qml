// SPDX-License-Identifier: GPL-3.0-or-later
//
// Year (53 weeks × weekday) and hours (24 h × weekday) heatmaps. Cells come
// from the daemon; colours only from the live palette.

import QtQuick
import Caelestia.Config

Item {
    id: root

    property var cells: []
    property var bounds: []
    property string kind: "year" // "year" | "hours"
    property string selectedDay: ""
    property string emptyText: ""

    signal dayClicked(string day)

    readonly property bool isYear: root.kind === "year"
    readonly property int cols: root.isYear ? 53 : 24
    readonly property real fontSize: Tokens.font.label.small.pointSize
    readonly property real leftPad: root.fontSize * 2.8
    readonly property real topPad: root.isYear ? root.fontSize * 1.8 : 0
    readonly property real bottomPad: root.isYear ? 0 : root.fontSize * 2.0
    readonly property real cellSize: Math.max(2, Math.floor((width - root.leftPad - 1) / root.cols))

    property string hoverText: ""
    property real hoverX: 0
    property real hoverY: 0
    property var paletteRev: Colours.colours
    property string langRev: I18n.language

    implicitHeight: root.cellSize > 0 ? root.topPad + 7 * root.cellSize + root.bottomPad : 100

    onCellsChanged: canvas.requestPaint()
    onBoundsChanged: canvas.requestPaint()
    onSelectedDayChanged: canvas.requestPaint()
    onPaletteRevChanged: canvas.requestPaint()
    onLangRevChanged: canvas.requestPaint()
    onWidthChanged: canvas.requestPaint()

    readonly property var weekdaysRu: ["Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Вс"]
    readonly property var weekdaysEn: ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
    readonly property var monthsRu: ["янв", "фев", "мар", "апр", "май", "июн", "июл", "авг", "сен", "окт", "ноя", "дек"]
    readonly property var monthsEn: ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

    function css(color, alpha) {
        return Colours.css(color, alpha);
    }

    function roundedPath(ctx, x, y, w, h, r) {
        const rr = Math.min(r, w / 2, h / 2);
        ctx.beginPath();
        ctx.moveTo(x + rr, y);
        ctx.lineTo(x + w - rr, y);
        ctx.quadraticCurveTo(x + w, y, x + w, y + rr);
        ctx.lineTo(x + w, y + h - rr);
        ctx.quadraticCurveTo(x + w, y + h, x + w - rr, y + h);
        ctx.lineTo(x + rr, y + h);
        ctx.quadraticCurveTo(x, y + h, x, y + h - rr);
        ctx.lineTo(x, y + rr);
        ctx.quadraticCurveTo(x, y, x + rr, y);
        ctx.closePath();
    }

    function cellColor(cell, alphaBoost) {
        const c = Colours.colours;
        const alpha = alphaBoost === undefined ? 1 : alphaBoost;
        if (cell.value === null || cell.value === undefined) {
            if (cell.day === null || cell.day === undefined)
                return css(c.onSurface, 0.025 * alpha);
            return css(c.onSurface, 0.12 * alpha);
        }
        const heat = Colours.heat(cell.value, root.bounds || [], 0.12);
        return css(heat, (heat.a || 1) * alpha);
    }

    function cellAt(mx, my) {
        if (!root.cells || root.cells.length === 0 || root.cellSize <= 0)
            return null;
        const col = Math.floor((mx - root.leftPad) / root.cellSize);
        const row = Math.floor((my - root.topPad) / root.cellSize);
        if (col < 0 || col >= root.cols || row < 0 || row >= 7)
            return null;
        for (let i = 0; i < root.cells.length; ++i) {
            const c = root.cells[i];
            if (c.col === col && c.row === row)
                return c;
        }
        return null;
    }

    function describe(cell) {
        const weekdays = I18n.english ? root.weekdaysEn : root.weekdaysRu;
        if (root.isYear) {
            if (!cell.day)
                return "";
            if (cell.value === null || cell.value === undefined)
                return `${cell.day} · ${I18n.t(root.emptyText || "Нет данных")}`;
            return `${cell.day} · ${I18n.t("Оценка")} ${Number(cell.value).toFixed(1)} · ${I18n.t("Замеров")} ${cell.runs || 0}`;
        }
        const hour = String(cell.hour !== undefined ? cell.hour : cell.col).padStart(2, "0");
        if (cell.value === null || cell.value === undefined)
            return `${weekdays[cell.row]} ${hour}:00 · ${I18n.t("Нет данных")}`;
        return `${weekdays[cell.row]} ${hour}:00 · ${I18n.t("Загрузка")} ${Number(cell.value).toFixed(1)} ${I18n.t("Мбит/с")} · ${I18n.t("Замеров")} ${cell.runs || 0}`;
    }

    Canvas {
        id: canvas

        anchors.fill: parent
        antialiasing: true

        onPaint: {
            const ctx = canvas.getContext("2d");
            ctx.clearRect(0, 0, canvas.width, canvas.height);
            const c = Colours.colours;
            if (!c || !c.primary)
                return;
            const fs = root.fontSize;
            const cell = root.cellSize;
            const left = root.leftPad;
            const top = root.topPad;
            if (cell < 2)
                return;

            const weekdays = I18n.english ? root.weekdaysEn : root.weekdaysRu;
            const months = I18n.english ? root.monthsEn : root.monthsRu;
            const labelColor = root.css(c.onSurfaceVariant, 0.82);
            ctx.font = `${Math.max(8, Math.round(fs * 0.85))}px sans-serif`;
            ctx.textBaseline = "middle";

            // Row labels (weekdays), kept legible at tiny cell sizes.
            const rowLabels = cell >= 16 ? [0, 1, 2, 3, 4, 5, 6]
                : cell >= 9 ? [0, 2, 4, 6]
                : [0, 3, 6];
            ctx.textAlign = "right";
            ctx.fillStyle = labelColor;
            for (const row of rowLabels) {
                ctx.fillText(weekdays[row], left - fs * 0.55, top + row * cell + cell * 0.55);
            }

            // Cells.
            const cells = root.cells || [];
            for (let i = 0; i < cells.length; ++i) {
                const item = cells[i];
                if (item.col >= root.cols || item.row >= 7)
                    continue;
                const x = left + item.col * cell + Math.max(0.5, cell * 0.06);
                const y = top + item.row * cell + Math.max(0.5, cell * 0.06);
                const s = Math.max(1, cell - Math.max(1, cell * 0.12));
                ctx.fillStyle = root.cellColor(item);
                root.roundedPath(ctx, x, y, s, s, Math.max(1, s * 0.22));
                ctx.fill();
                if (root.isYear && root.selectedDay !== "" && item.day === root.selectedDay) {
                    ctx.strokeStyle = root.css(c.onSurface, 0.95);
                    ctx.lineWidth = Math.max(1, cell * 0.1);
                    root.roundedPath(ctx, x, y, s, s, Math.max(1, s * 0.22));
                    ctx.stroke();
                }
            }

            if (root.isYear) {
                // Month labels along the top.
                const days = [];
                for (let col = 0; col < root.cols; ++col) {
                    let first = null;
                    for (let row = 0; row < 7; ++row) {
                        const cc = root.cells.find(x => x.col === col && x.row === row);
                        if (cc && cc.day) {
                            first = cc;
                            break;
                        }
                    }
                    days.push(first);
                }
                let lastMonth = -1;
                let lastCol = -100;
                ctx.textAlign = "left";
                ctx.fillStyle = labelColor;
                for (let col = 0; col < root.cols; ++col) {
                    const item = days[col];
                    if (!item || !item.day)
                        continue;
                    const month = Number(String(item.day).slice(5, 7)) - 1;
                    if (month === lastMonth)
                        continue;
                    lastMonth = month;
                    if (col - lastCol < 3)
                        continue;
                    lastCol = col;
                    if (month >= 0 && month < 12)
                        ctx.fillText(months[month], left + col * cell, top - fs * 0.65);
                }
            } else {
                // Hour labels along the bottom.
                ctx.textAlign = "center";
                ctx.fillStyle = labelColor;
                for (let h = 0; h < 24; h += 3) {
                    const x = left + h * cell + cell * 0.5;
                    ctx.fillText(String(h).padStart(2, "0"), x, top + 7 * cell + fs * 1.15);
                }
            }
        }
    }

    MouseArea {
        id: area

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: root.isYear ? Qt.PointingHandCursor : Qt.ArrowCursor

        onPositionChanged: mouse => {
            const item = root.cellAt(mouse.x, mouse.y);
            if (item) {
                root.hoverText = root.describe(item);
                root.hoverX = mouse.x;
                root.hoverY = mouse.y;
            } else {
                root.hoverText = "";
            }
        }

        onExited: root.hoverText = ""

        onClicked: mouse => {
            if (!root.isYear)
                return;
            const item = root.cellAt(mouse.x, mouse.y);
            if (item && item.day)
                root.dayClicked(String(item.day));
        }
    }

    Rectangle {
        id: hoverTip

        visible: root.hoverText !== ""
        z: 50
        x: Math.min(Math.max(0, root.hoverX + Tokens.spacing.medium), Math.max(0, root.width - width))
        y: Math.max(0, root.hoverY - implicitHeight - Tokens.spacing.small)
        implicitWidth: Math.min(hoverLabel.implicitWidth + Tokens.padding.medium * 2,
            Math.max(Tokens.font.label.small.pointSize * 12, root.width - Tokens.padding.small * 2))
        implicitHeight: hoverLabel.implicitHeight + Tokens.padding.small * 2
        radius: Tokens.rounding.medium
        color: Colours.colours.inverseSurface

        Text {
            id: hoverLabel

            anchors.centerIn: parent
            width: Math.min(implicitWidth, hoverTip.width - Tokens.padding.medium * 2)
            horizontalAlignment: Text.AlignHCenter
            text: root.hoverText
            color: Colours.colours.inverseOnSurface
            font: Tokens.font.label.small
            wrapMode: Text.Wrap
        }
    }
}
