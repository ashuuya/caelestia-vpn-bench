// SPDX-License-Identifier: GPL-3.0-or-later
//
// Nexus segmented list container: rows are direct children, 2 px apart, with
// no background of its own.

import QtQuick
import QtQuick.Layouts
import Caelestia.Config

ColumnLayout {
    id: root

    Layout.fillWidth: true
    spacing: Tokens.spacing.extraSmall / 2
}
