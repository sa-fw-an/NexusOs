import QtQuick
import qs.modules.common

// One row of a table: the keys or the name at the left, what it does at the right.
Rectangle {
    id: root
    required property var modelData
    required property int index
    property var ring: null
    property bool marked: false // the row that a search led to
    property bool first: root.index === 0
    property real nameWidth: 0
    readonly property bool isKeys: !!(root.modelData.marks.bind || root.modelData.marks.chord)
    readonly property bool stacked: root.width < Appearance.room(430)
    readonly property real side: Appearance.spacing.m

    implicitHeight: (root.stacked ? name.height + Appearance.spacing.xs + text.height : Math.max(name.height, text.height)) + 2 * Appearance.spacing.s
    radius: Appearance.rounding.verysmall
    color: root.marked ? Appearance.colors.colCurrent : "transparent"
    Behavior on color {
        ColorAnimation { duration: Appearance.animation.motion.effect(Appearance.animation.motion.fastEffects) }
    }

    Rectangle {
        visible: !root.first
        x: root.side
        width: parent.width - 2 * root.side
        height: 1
        color: Appearance.colors.colHairline
    }
    Item {
        id: name
        x: root.side
        y: root.stacked ? Appearance.spacing.s : (parent.height - height) / 2
        width: root.stacked ? root.width - 2 * root.side : root.nameWidth
        height: root.isKeys ? caps.implicitHeight : words.implicitHeight
        GuideCaps {
            id: caps
            visible: root.isKeys
            combos: root.isKeys ? root.ring.row(root.modelData.marks, root.modelData.cells[0]) : []
        }
        GuideText {
            id: words
            visible: !root.isKeys
            width: parent.width
            segs: root.isKeys ? [] : root.modelData.cells[0]
            ring: root.ring
            color: root.marked ? Appearance.colors.colOnCurrent : Appearance.colors.colOnLayer0
            strong: color
        }
    }
    GuideText {
        id: text
        x: root.stacked ? root.side : 2 * root.side + root.nameWidth
        y: root.stacked ? name.y + name.height + Appearance.spacing.xs : (parent.height - height) / 2
        width: root.width - x - root.side
        height: implicitHeight
        segs: root.modelData.cells[1] ?? []
        ring: root.ring
        color: root.marked ? Appearance.colors.colOnCurrent : Appearance.colors.colOnLayer1
        strong: color
    }
}
