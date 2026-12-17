// SPDX-License-Identifier: GPL-3.0-or-later
//
// Section label above a Nexus segmented list.

import QtQuick
import QtQuick.Layouts
import Caelestia.Config

Text {
    id: root

    property bool first: true

    Layout.fillWidth: true
    Layout.topMargin: root.first ? 0 : Tokens.spacing.largeIncreased
    Layout.bottomMargin: Tokens.spacing.extraSmall
    Layout.leftMargin: Tokens.padding.small
    color: Colours.colours.onSurfaceVariant
    font: Tokens.font.label.medium
    wrapMode: Text.Wrap
    renderType: Text.NativeRendering
}
