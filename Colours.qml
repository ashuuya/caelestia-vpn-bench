// SPDX-License-Identifier: GPL-3.0-or-later
//
// The live Caelestia palette. No fallback: when the palette is not readable the
// app shows the error instead of inventing colours.

pragma Singleton

import QtQuick
import Quickshell
import "extern/caelestia-palette"

Singleton {
    id: root

    readonly property bool ready: CaelestiaPalette.ready
    readonly property var colours: CaelestiaPalette.colours
    readonly property string mode: CaelestiaPalette.mode
    readonly property string error: CaelestiaPalette.error
    readonly property bool light: root.mode === "light"

    // Palette colour values arrive as "#rrggbb" strings; Canvas/JS need real
    // components. Accept both hex strings and QColor values.
    function parts(c) {
        if (typeof c === "string") {
            const h = c.replace("#", "");
            if (h.length >= 6) {
                return [
                    parseInt(h.slice(0, 2), 16) / 255,
                    parseInt(h.slice(2, 4), 16) / 255,
                    parseInt(h.slice(4, 6), 16) / 255
                ];
            }
        } else if (c && c.r !== undefined) {
            return [c.r, c.g, c.b];
        }
        return [0, 0, 0];
    }

    function alpha(c, a) {
        const p = root.parts(c);
        return Qt.rgba(p[0], p[1], p[2], a === undefined ? 1 : a);
    }

    function css(c, a) {
        const p = root.parts(c);
        let alphaValue = a;
        if (alphaValue === undefined)
            alphaValue = (c && typeof c === "object" && c.a !== undefined) ? c.a : 1;
        return `rgba(${Math.round(p[0] * 255)},${Math.round(p[1] * 255)},${Math.round(p[2] * 255)},${alphaValue.toFixed(3)})`;
    }

    function layer(c: color, layer: var): color {
        return CaelestiaPalette.layer(c, layer);
    }

    function alterColour(c: color, alter: var, layer: var): color {
        return CaelestiaPalette.alterColour(c, alter, layer);
    }

    function on(c: color): color {
        return CaelestiaPalette.on(c);
    }

    function heat(value, bounds, empty) {
        if (!root.ready || value === null || value === undefined || !bounds || bounds.length === 0)
            return root.alpha(root.colours.onSurface, empty === undefined ? 0.12 : empty);
        let level = 5;
        for (let i = 0; i < bounds.length; ++i) {
            if (value <= bounds[i]) {
                level = i + 1;
                break;
            }
        }
        const alphas = [0.30, 0.48, 0.66, 0.83, 1.0];
        return root.alpha(root.colours.primary, alphas[level - 1]);
    }
}
