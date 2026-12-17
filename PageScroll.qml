// SPDX-License-Identifier: GPL-3.0-or-later
pragma ComponentBehavior: Bound
//
// Scrollable page body, capped to the same reading width as Caelestia Nexus.

import QtQuick
import QtQuick.Layouts
import Caelestia.Config

Flickable {
    id: root

    default property alias content: column.data

    property bool doneFakeFlick: false

    property real topFadeOpacity: fadeShouldBeActive(true) ? 0 : 1
    property real bottomFadeOpacity: fadeShouldBeActive(false) ? 0 : 1

    function fadeShouldBeActive(isStart: bool): bool {
        // When content is smaller than flickable size, hide fade when rebound starts.
        if (contentHeight + topMargin + bottomMargin < height && rebound.running && ((isStart ? verticalOvershoot > 0 : verticalOvershoot < 0)))
            return false;
        if (isStart)
            return visibleArea.yPosition > 0;
        return visibleArea.yPosition + visibleArea.heightRatio < 1;
    }

    clip: true
    contentWidth: width
    contentHeight: column.implicitHeight
    topMargin: Tokens.padding.large
    bottomMargin: Tokens.padding.extraLarge
    maximumFlickVelocity: 3000
    flickableDirection: Flickable.VerticalFlick
    boundsBehavior: Flickable.DragAndOvershootBounds

    // Same rebound as Caelestia's StyledFlickable: one extra fling makes the
    // spring settle with the system motion instead of snapping back.
    rebound: Transition {
        NumberAnimation {
            properties: "x,y"
            duration: Tokens.anim.durations.expressiveDefaultSpatial
            easing: Tokens.anim.expressiveDefaultSpatial
        }

        onRunningChanged: {
            if (!running && !root.doneFakeFlick) {
                root.doneFakeFlick = true;
                root.flick(1, 1);
                root.flick(-1, -1);
                Qt.callLater(() => root.cancelFlick());
            }
        }
    }

    TapHandler {
        onTapped: root.focus = true
    }

    Timer {
        running: root.doneFakeFlick
        interval: 10
        onTriggered: root.doneFakeFlick = false
    }

    layer.enabled: true
    layer.effect: CsFadeMask {
        topOpacity: root.topFadeOpacity
        bottomOpacity: root.bottomFadeOpacity
    }

    ColumnLayout {
        id: column

        x: Math.max(0, (root.width - Math.min(root.width, Tokens.sizes.nexus.maxContentWidth)) / 2)
        width: Math.min(root.width, Tokens.sizes.nexus.maxContentWidth)
        spacing: Tokens.spacing.extraLargeIncreased
    }
}
