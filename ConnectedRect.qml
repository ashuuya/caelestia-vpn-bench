// SPDX-License-Identifier: GPL-3.0-or-later
//
// Segmented list row from Caelestia Nexus: outer corners extraLarge only at
// the first/last row, inner corners extraSmall, surfaceContainer background.

import QtQuick
import QtQuick.Layouts
import Caelestia.Config

Rectangle {
    id: root

    property bool first: false
    property bool last: false

    Layout.fillWidth: true
    radius: Tokens.rounding.extraLarge
    color: Colours.layer(Colours.colours.surfaceContainer, 1)
    topLeftRadius: root.first ? Tokens.rounding.extraLarge : Tokens.rounding.extraSmall
    topRightRadius: root.first ? Tokens.rounding.extraLarge : Tokens.rounding.extraSmall
    bottomLeftRadius: root.last ? Tokens.rounding.extraLarge : Tokens.rounding.extraSmall
    bottomRightRadius: root.last ? Tokens.rounding.extraLarge : Tokens.rounding.extraSmall
}
