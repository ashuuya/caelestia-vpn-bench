// SPDX-License-Identifier: GPL-3.0-or-later
//
// MD3 connected button group with single-select: the segments share one row
// with a 2 dp gap, the outer ends are pills and the inner corners stay square
// (m3.material.io/components/button-groups). The selected segment morphs into
// a pill; the group hugs its labels.

import QtQuick
pragma ComponentBehavior: Bound
import QtQuick.Layouts
import Caelestia.Config

Item {
    id: root

    readonly property var pal: Colours
    readonly property bool ready: root.pal.ready
    readonly property real gap: Tokens.padding.extraSmall / 2
    readonly property int duration: Tokens.anim.durations.expressiveFastEffects
    readonly property int count: Math.max(1, root.options.length)

    // [{ value, text, icon }]
    property var options: []
    property string value: ""
    property string shownValue: ""
    property bool animateIn: false
    property int focusIndex: Math.max(0, root.options.findIndex(o => o.value === root.value))

    signal selected(string value)

    onValueChanged: {
        if (root.animateIn)
            root.shownValue = root.value;
    }

    Component.onCompleted: {
        root.shownValue = "";
        root.animateIn = true;
        Qt.callLater(() => {
            if (root.animateIn)
                root.shownValue = root.value;
        });
    }

    property bool fillWidth: true
    readonly property real segmentHeight: Tokens.padding.extraLarge + Tokens.padding.largeIncreased
    readonly property real naturalWidth: {
        let w = 0;
        let n = 0;
        for (let i = 0; i < flow.children.length; ++i) {
            const c = flow.children[i];
            if (c && c.width > 0) {
                w += c.width;
                n++;
            }
        }
        return w + Math.max(0, n - 1) * root.gap;
    }
    implicitWidth: naturalWidth
    implicitHeight: flow.height
    width: implicitWidth
    height: implicitHeight
    opacity: enabled ? 1 : 0.4
    activeFocusOnTab: root.visible && root.enabled

    Keys.onPressed: event => {
        const n = root.options.length;
        if (n === 0)
            return;
        if (event.key === Qt.Key_Left || event.key === Qt.Key_Up) {
            root.focusIndex = (root.focusIndex - 1 + n) % n;
            event.accepted = true;
        } else if (event.key === Qt.Key_Right || event.key === Qt.Key_Down) {
            root.focusIndex = (root.focusIndex + 1) % n;
            event.accepted = true;
        } else if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            root.shownValue = root.options[root.focusIndex].value;
            root.selected(root.options[root.focusIndex].value);
            event.accepted = true;
        }
    }

    Flow {
        id: flow

        width: root.width
        spacing: root.gap
        height: childrenRect.height

        Repeater {
            model: root.options

            delegate: Rectangle {
                id: segment

                required property var modelData
                required property int index

                readonly property bool current: root.shownValue === segment.modelData.value
                readonly property bool first: segment.index === 0
                readonly property bool last: segment.index === root.count - 1
                // Connected groups keep the outer ends round and the inner corners
                // square; only the selected segment becomes a full pill.
                readonly property real outer: segment.height / 2
                readonly property real inner: Tokens.rounding.small
                property real corner: segment.current ? segment.outer : segment.inner
                readonly property color content: !root.ready ? "transparent" : segment.current ? root.pal.colours.onSecondaryContainer : root.pal.colours.onSurfaceVariant

                width: labelRow.implicitWidth + Tokens.padding.small * 2
                height: root.segmentHeight
                radius: segment.corner
                topLeftRadius: segment.first ? segment.outer : segment.corner
                topRightRadius: segment.last ? segment.outer : segment.corner
                bottomLeftRadius: segment.first ? segment.outer : segment.corner
                bottomRightRadius: segment.last ? segment.outer : segment.corner
                color: !root.ready ? "transparent" : segment.current ? root.pal.colours.secondaryContainer : root.pal.layer(root.pal.colours.surfaceContainerHigh, 1)

                Behavior on corner {
                    NumberAnimation {
                        duration: root.duration
                        easing: Tokens.anim.expressiveFastSpatial
                    }
                }

                Behavior on color {
                    ColorAnimation {
                        duration: root.duration
                        easing: Tokens.anim.standard
                    }
                }

                CsStateLayer {
                    id: stateLayer

                    anchors.fill: parent
                    radius: segment.corner
                    topLeftRadius: segment.topLeftRadius
                    topRightRadius: segment.topRightRadius
                    bottomLeftRadius: segment.bottomLeftRadius
                    bottomRightRadius: segment.bottomRightRadius
                    color: segment.content
                    onClicked: {
                        root.focusIndex = segment.index;
                        root.forceActiveFocus();
                        root.shownValue = segment.modelData.value;
                        root.selected(segment.modelData.value);
                    }
                }

                RowLayout {
                    id: labelRow

                    anchors.centerIn: parent
                    spacing: Tokens.spacing.small

                    CsIcon {
                        Layout.alignment: Qt.AlignVCenter
                        visible: segment.modelData.icon !== undefined && segment.modelData.icon !== ""
                        text: segment.modelData.icon ?? ""
                        color: segment.content

                        Behavior on color {
                            ColorAnimation {
                                duration: root.duration
                                easing: Tokens.anim.standard
                            }
                        }
                    }

                    Text {
                        Layout.alignment: Qt.AlignVCenter
                        text: segment.modelData.text
                        font: Tokens.font.label.medium
                        color: segment.content

                        Behavior on color {
                            ColorAnimation {
                                duration: root.duration
                                easing: Tokens.anim.standard
                            }
                        }
                    }
                }
            }
            opacity: root.ready ? 1 : 0
            visible: opacity > 0

            Behavior on opacity {
                NumberAnimation {
                    duration: root.duration
                    easing: Tokens.anim.expressiveFastEffects
                }
            }
        }
    }
}
