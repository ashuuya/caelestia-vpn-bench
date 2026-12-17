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
            return Qt.rgba(root.colours.onSurface.r, root.colours.onSurface.g, root.colours.onSurface.b, empty || 0.07);
        let level = 5;
        for (let i = 0; i < bounds.length; ++i) {
            if (value <= bounds[i]) {
                level = i + 1;
                break;
            }
        }
        const alphas = [0.22, 0.40, 0.60, 0.80, 1.0];
        return Qt.rgba(root.colours.primary.r, root.colours.primary.g, root.colours.primary.b, alphas[level - 1]);
    }
}
