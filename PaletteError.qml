// SPDX-License-Identifier: GPL-3.0-or-later
//
// Shown only while the Caelestia palette is unavailable. Uses the system
// colours instead of inventing a fallback palette.

import QtQuick
import Quickshell
import Caelestia.Config

FloatingWindow {
    id: root

    SystemPalette {
        id: sys
        colorGroup: SystemPalette.Active
    }

    title: "Caelestia VPN Bench — " + I18n.t("Ошибка палитры")
    Config.screen: root.screen ? root.screen.name : ""
    Tokens.screen: root.screen ? root.screen.name : ""
    readonly property int naturalHeight: Math.round((root.screen ? root.screen.height : 1440) * Tokens.sizes.nexus.heightMult)
    readonly property int naturalWidth: Math.round(root.naturalHeight * Tokens.sizes.nexus.ratio)
    implicitWidth: root.naturalWidth
    implicitHeight: root.naturalHeight
    minimumSize: Qt.size(Tokens.sizes.nexus.minWidth, Tokens.sizes.nexus.minHeight)
    color: sys.window
    visible: true

    onClosed: Quickshell.execDetached(["kill", "-TERM", String(Quickshell.processId)])

    Shortcut {
        sequence: "Ctrl+Q"
        context: Qt.WindowShortcut
        onActivated: Quickshell.execDetached(["kill", "-TERM", String(Quickshell.processId)])
    }

    Column {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: Tokens.padding.extraLarge
        spacing: Tokens.spacing.medium

        Text {
            width: parent.width
            text: I18n.t("Ошибка палитры")
            color: sys.windowText
            font: Tokens.font.title.medium
            wrapMode: Text.Wrap
        }

        Text {
            width: parent.width
            text: I18n.t("Палитра Caelestia не загружена")
            color: sys.windowText
            font: Tokens.font.body.large
            wrapMode: Text.Wrap
        }

        Text {
            width: parent.width
            text: I18n.t("Проверьте ~/.local/state/caelestia/scheme.json и перезапустите приложение.")
            color: sys.windowText
            opacity: 0.8
            font: Tokens.font.body.medium
            wrapMode: Text.Wrap
        }

        Text {
            width: parent.width
            text: Colours.error
            color: sys.windowText
            opacity: 0.8
            font: Tokens.font.label.medium
            wrapMode: Text.Wrap
        }
    }
}
