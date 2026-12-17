// SPDX-License-Identifier: GPL-3.0-or-later
//
// Segmented list container, like Caelestia Nexus settings: connected rows
// separated by half an extra-small spacing step.

import QtQuick
import QtQuick.Layouts
import Caelestia.Config

ColumnLayout {
    id: root

    Layout.fillWidth: true
    spacing: Tokens.spacing.extraSmall / 2
}
