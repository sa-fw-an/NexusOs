pragma ComponentBehavior: Bound

import QtQuick
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.background.widgets.kit

// Screen time in the clock's language: a cookie whose 24 marks are the hours of the day, longer where more was used.
// Midnight is at the top. The sum of the day stands in the middle.
Item {
    id: root
    required property var usage
    property bool on: true
    property bool live: true
    property real grown: 1
    readonly property int minutes: Math.floor(usage.total / 60)
    readonly property real most: ScreenTime.ceiling(Math.max(...usage.bars), false)
    implicitWidth: 236
    implicitHeight: 236

    function enter() { grow.restart(); }
    NumberAnimation { id: grow; target: root; property: "grown"; from: 0; to: 1; duration: Appearance.animation.motion.scaled(420); easing.type: Easing.OutCubic }

    MaterialShape {
        id: plate
        anchors.centerIn: parent
        implicitSize: 224
        shape: MaterialShape.Shape.Cookie12Sided
        color: Kit.c.colSecondaryContainer
        visible: false
    }
    StyledDropShadow { target: plate }
    Repeater {
        model: 24
        Item {
            id: mark
            required property int index
            readonly property real part: root.on ? Math.min(1, root.usage.bars[index] / root.most) : 0
            anchors.centerIn: parent
            width: 7
            height: 188
            rotation: index * 15
            Rectangle {
                y: 28 - height
                width: parent.width
                height: 7 + 21 * mark.part * root.grown
                radius: width / 2
                color: mark.part > 0 ? Kit.c.colPrimary : Qt.alpha(Kit.c.colOnSecondaryContainer, 0.18)
            }
        }
    }
    Column {
        anchors.centerIn: parent
        spacing: -4
        KitIcon {
            visible: !root.on
            anchors.horizontalCenter: parent.horizontalCenter
            text: "hourglass_disabled"
            iconSize: 44
            color: Kit.c.colOnSecondaryContainer
        }
        MorphText {
            visible: root.on
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.minutes >= 60 ? `${Math.floor(root.minutes / 60)} ${Translation.tr("h")}` : `${root.minutes}`
            font.family: Appearance.font.family.expressive
            font.pixelSize: 40
            font.weight: Font.Black
            color: Kit.c.colOnSecondaryContainer
        }
        MorphText {
            visible: root.on
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.minutes >= 60 ? Translation.tr("%1 min").arg(root.minutes % 60) : Translation.tr("min")
            font.family: Appearance.font.family.expressive
            font.pixelSize: 18
            font.weight: Font.Bold
            color: Kit.c.colOnSecondaryContainer
        }
    }
}
