// SPDX-License-Identifier: GPL-3.0-or-later
//
// Row inside a ConnectedRect group: square inner corners, round outer ends.

import QtQuick
import QtQuick.Layouts
import Caelestia.Config

Rectangle {
    id: root

    property bool first: false
    property bool last: false

    Layout.fillWidth: true
    radius: Tokens.rounding.extraLarge
    color: Colours.layer(Colours.colours.surfaceContainerLow, 1)
    topLeftRadius: root.first ? Tokens.rounding.extraLarge : Tokens.rounding.extraSmall
    topRightRadius: root.first ? Tokens.rounding.extraLarge : Tokens.rounding.extraSmall
    bottomLeftRadius: root.last ? Tokens.rounding.extraLarge : Tokens.rounding.extraSmall
    bottomRightRadius: root.last ? Tokens.rounding.extraLarge : Tokens.rounding.extraSmall
}
