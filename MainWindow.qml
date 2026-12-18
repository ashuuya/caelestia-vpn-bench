// SPDX-License-Identifier: GPL-3.0-or-later
//
// Main window: navigation rail on the left, a scrollable page on the right,
// Caelestia Nexus chrome and a flat close button.

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Caelestia.Blobs
import Caelestia.Config

FloatingWindow {
    id: win

    readonly property color blobColour: win.fullscreen
        ? Colours.colours.surfaceContainerLow
        : Colours.layer(Colours.colours.surfaceContainerLow, 1)
    readonly property int railWidth: Math.min(Tokens.sizes.nexus.maxNavWidth, Math.round(win.width / 3))
    readonly property string pageTitle: App.page === "bench" ? I18n.t("Проверка")
        : App.page === "stats" ? I18n.t("Статистика")
        : I18n.t("Настройки")
    readonly property string pageSubtitle: App.page === "bench" ? I18n.t("Проверка скорости и качества VPN-подключений")
        : App.page === "stats" ? I18n.t("Сравнение каналов, рейтинг и история")
        : I18n.t("Параметры замера и приложения")
    signal quitRequested()

    title: "Caelestia VPN Bench"
    Config.screen: win.screen ? win.screen.name : ""
    Tokens.screen: win.screen ? win.screen.name : ""
    readonly property int naturalHeight: Math.round((win.screen ? win.screen.height : 1440) * Tokens.sizes.nexus.heightMult)
    readonly property int naturalWidth: Math.round(win.naturalHeight * Tokens.sizes.nexus.ratio)
    implicitWidth: win.naturalWidth
    implicitHeight: win.naturalHeight
    minimumSize: Qt.size(Tokens.sizes.nexus.minWidth, Tokens.sizes.nexus.minHeight)
    color: !Colours.ready ? "transparent"
        : win.fullscreen ? Colours.colours.surface
        : Colours.layer(Colours.colours.surface, 0)
    visible: true

    // Fullscreen behaves like a terminal: no window translucency or rounded cutouts.
    Rectangle {
        anchors.fill: parent
        visible: win.fullscreen
        color: Colours.colours.surface
        z: -1
    }

    function showWindow(): void {
        win.visible = true;
    }

    function hideWindow(): void {
        win.visible = false;
    }

    function toggleWindow(): void {
        win.visible = !win.visible;
    }

    onClosed: win.hideWindow()

    Shortcut {
        sequence: "Ctrl+Q"
        context: Qt.WindowShortcut
        onActivated: win.quitRequested()
    }

    Shortcut {
        sequence: "Ctrl+R"
        context: Qt.WindowShortcut
        onActivated: App.refreshEnvironment()
    }

    BlobGroup {
        id: blobGroup

        Tokens.screen: win.screen ? win.screen.name : ""
        smoothing: Tokens.rounding.medium
        color: win.blobColour
    }

    BlobInvertedRect {
        anchors.fill: parent
        group: blobGroup
        opacity: win.blobColour.a
        radius: Tokens.rounding.large
        borderLeft: rail.width + rail.anchors.margins * 2
        borderRight: Tokens.padding.medium
        borderTop: Tokens.padding.medium
        borderBottom: Tokens.padding.medium
    }

    Rail {
        id: rail

        anchors.left: parent.left
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.margins: Tokens.padding.large
        width: win.railWidth
        current: App.page
        onSelected: id => App.page = id
    }

    // Close button in its own blob cutout, as in the Caelestia Nexus window.
    BlobRect {
        id: closeBlob

        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 0
        group: blobGroup
        opacity: win.blobColour.a
        radius: Tokens.rounding.medium
        implicitWidth: closeButton.implicitWidth + Tokens.padding.extraSmall * 2
        implicitHeight: closeButton.implicitHeight + Tokens.padding.extraSmall
    }

    Item {
        id: closeButton

        anchors.centerIn: closeBlob
        readonly property real iconPadding: Tokens.padding.extraSmall / 2
        readonly property real naturalSize: closeIcon.implicitHeight + iconPadding * 2
        implicitWidth: naturalSize % 2 === 0 ? naturalSize : naturalSize + 1
        implicitHeight: implicitWidth

        CsStateLayer {
            id: closeArea

            anchors.fill: parent
            radius: Tokens.rounding.full
            stateOpacity: 0
            color: closeArea.containsMouse ? Colours.colours.error : Colours.colours.onSurfaceVariant
            onClicked: win.hideWindow()
        }

        CsIcon {
            id: closeIcon

            anchors.centerIn: parent
            text: "close"
            fill: 0
            color: closeArea.containsMouse ? Colours.colours.error : Colours.colours.onSurfaceVariant
            scale: closeArea.pressed ? 0.8 : 1

            Behavior on scale {
                NumberAnimation {
                    duration: Tokens.anim.durations.expressiveFastEffects
                    easing: Tokens.anim.standard
                }
            }
        }
    }

    ColumnLayout {
        anchors.left: rail.right
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.leftMargin: rail.anchors.margins + anchors.margins
        anchors.margins: Tokens.padding.extraLarge
        spacing: Tokens.spacing.medium

        RowLayout {
            Layout.fillWidth: true
            Layout.rightMargin: closeBlob.implicitWidth + Tokens.padding.small
            spacing: Tokens.spacing.medium

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0

                Text {
                    Layout.fillWidth: true
                    text: win.pageTitle
                    color: Colours.colours.onSurface
                    font: Tokens.font.title.large
                    wrapMode: Text.Wrap
                }

                Text {
                    Layout.fillWidth: true
                    text: win.pageSubtitle
                    color: Colours.colours.onSurfaceVariant
                    font: Tokens.font.body.small
                    wrapMode: Text.Wrap
                }
            }

            CsButton {
                id: refreshButton

                Layout.alignment: Qt.AlignVCenter
                icon: "refresh"
                flat: true
                enabled: !App.running && !App.switching
                onClicked: App.refreshEnvironment()

                ToolTip {
                    id: refreshTip

                    visible: refreshButton.hovered && refreshButton.enabled
                    delay: 450
                    text: I18n.t("Обновить список VPN-профилей и состояние сети (Ctrl+R)")
                    background: Rectangle {
                        color: Colours.colours.inverseSurface
                        radius: Tokens.rounding.medium
                    }
                    contentItem: Text {
                        text: refreshTip.text
                        color: Colours.colours.inverseOnSurface
                        font: Tokens.font.label.small
                        wrapMode: Text.Wrap
                    }
                }
            }
        }

        Rectangle {
            id: errorBanner

            visible: App.runError !== "" && App.page !== "bench"
            Layout.fillWidth: true
            implicitHeight: errorRow.implicitHeight + Tokens.padding.medium * 2
            radius: Tokens.rounding.large
            color: Colours.layer(Colours.colours.errorContainer, 1)

            RowLayout {
                id: errorRow
                anchors.fill: parent
                anchors.leftMargin: Tokens.padding.medium
                anchors.rightMargin: Tokens.padding.medium
                spacing: Tokens.spacing.small

                CsIcon {
                    text: "error"
                    color: Colours.colours.onErrorContainer
                    fontStyle: Tokens.font.icon.small
                }

                Text {
                    Layout.fillWidth: true
                    text: App.runError
                    color: Colours.colours.onErrorContainer
                    font: Tokens.font.body.small
                    wrapMode: Text.Wrap
                }
            }
        }

        Loader {
            id: pageLoader

            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            sourceComponent: App.page === "bench" ? benchPage
                : App.page === "stats" ? statsPage
                : settingsPage
        }
    }

    // Toast.
    Rectangle {
        id: toast

        readonly property bool shown: App.toastText !== ""
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Tokens.padding.extraLarge
        width: Math.min(parent.width - Tokens.padding.extraLarge * 2, toastText.implicitWidth + Tokens.padding.large * 2)
        implicitHeight: toastText.implicitHeight + Tokens.padding.medium * 2
        radius: Tokens.rounding.medium
        color: App.toastError ? Colours.colours.errorContainer : Colours.colours.inverseSurface
        visible: opacity > 0
        opacity: toast.shown ? 1 : 0
        z: 200

        Behavior on opacity {
            NumberAnimation {
                duration: Tokens.anim.durations.normal
                easing: Tokens.anim.standard
            }
        }

        Text {
            id: toastText
            anchors.centerIn: parent
            width: Math.min(implicitWidth, toast.width - Tokens.padding.large * 2)
            text: App.toastText
            color: App.toastError ? Colours.colours.onErrorContainer : Colours.colours.inverseOnSurface
            font: Tokens.font.body.medium
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
        }
    }

    Component {
        id: benchPage
        PageBench {}
    }

    Component {
        id: statsPage
        PageStatistics {}
    }

    Component {
        id: settingsPage
        PageSettings {}
    }
}
