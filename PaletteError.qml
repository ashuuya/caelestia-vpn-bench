// SPDX-License-Identifier: GPL-3.0-or-later
//
// Shown only while the Caelestia palette is unavailable. Uses the system
// colours instead of inventing a fallback palette.

import QtQuick
import QtQuick.Controls
import Quickshell
import Caelestia.Config

Window {
    id: root

    SystemPalette {
        id: sys
        colorGroup: SystemPalette.Active
    }

    title: "Caelestia VPN Bench — " + I18n.t("Ошибка палитры")
    width: Math.round(Tokens.font.body.medium.pointSize * 46)
    height: Math.round(Tokens.font.body.medium.pointSize * 16)
    color: sys.window
    visible: true

    Shortcut {
        sequence: "Ctrl+Q"
        onActivated: Quickshell.execDetached(["kill", "-TERM", String(Quickshell.processId)])
    }

    Column {
        anchors.fill: parent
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
