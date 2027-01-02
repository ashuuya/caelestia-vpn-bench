// SPDX-License-Identifier: GPL-3.0-or-later
//
// Caelestia VPN Bench entry point. Run with: qs -p <this directory>

import QtQuick
import Quickshell
import Quickshell.Io
import Caelestia.Palette

ShellRoot {
    id: root

    readonly property var palette: CaelestiaPalette
    property bool _quitting: false

    Connections {
        target: root.palette

        function onErrorChanged(): void {
            if (root.palette.error !== "")
                console.error("caelestia-palette:", root.palette.error);
        }
    }

    Loader {
        id: paletteErrorLoader

        active: root.palette.error !== "" && !root.palette.ready
        sourceComponent: paletteErrorComponent
    }

    // The window is built only after the palette and saved language are ready,
    // so no binding ever evaluates against an empty colour set and no frame
    // flashes in the default language before the saved one applies.
    Loader {
        id: windowLoader
        active: root.palette.ready && App.bootSettingsLoaded
        sourceComponent: windowComponent
    }

    Component {
        id: paletteErrorComponent
        PaletteError {}
    }

    Component {
        id: windowComponent

        MainWindow {
            onQuitRequested: root.quitApp()
        }
    }

    IpcHandler {
        target: "caelestia-vpn-bench-2"

        function show(): void {
            if (!root._quitting && windowLoader.item)
                windowLoader.item.showWindow();
        }

        function hide(): void {
            if (windowLoader.item)
                windowLoader.item.hideWindow();
        }

        function toggle(): void {
            if (!root._quitting && windowLoader.item)
                windowLoader.item.toggleWindow();
        }

        function quit(): void {
            root.quitApp();
        }
    }

    function quitApp(): void {
        if (root._quitting)
            return;
        root._quitting = true;
        // Hide at once: a visible window waiting for process exit reads as hung.
        if (windowLoader.item)
            windowLoader.item.visible = false;
        Quickshell.execDetached(["kill", "-TERM", String(Quickshell.processId)]);
    }
}
