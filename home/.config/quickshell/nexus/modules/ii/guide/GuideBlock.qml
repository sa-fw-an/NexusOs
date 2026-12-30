pragma ComponentBehavior: Bound
import QtQuick
import qs.modules.common
import qs.modules.common.widgets
import "guide.js" as Book

// One block of a topic: a paragraph, a point of a list, a step, a table or lines to type.
Item {
    id: root
    required property var modelData
    required property int index
    property var ring: null
    property int markedRow: -1
    readonly property string kind: root.modelData.kind
    readonly property bool listed: root.kind === "li" || root.kind === "step"
    readonly property real inset: root.listed ? Appearance.room(22) + root.modelData.depth * Appearance.room(18) : 0
    implicitHeight: content.item?.implicitHeight ?? 0
    function rowAt(i: int): Item { return root.kind === "table" ? content.item.rowAt(i) : null }

    StyledText {
        visible: root.listed
        x: root.inset - Appearance.room(18)
        height: content.item?.mixed ? content.item.lineHeight : implicitHeight
        text: root.kind === "step" ? root.modelData.number + "." : "•"
        shouldUseNumberFont: false
        color: Appearance.colors.colSubtext
    }
    Loader {
        id: content
        x: root.kind === "table" ? -Appearance.spacing.m : root.inset // the row that a search found has a margin around it
        width: root.width - x + (root.kind === "table" ? Appearance.spacing.m : 0)
        sourceComponent: root.kind === "table" ? table : root.kind === "code" ? code : words
    }
    Component {
        id: words
        GuideText { segs: root.modelData.segs; ring: root.ring }
    }
    Component {
        id: code
        Rectangle {
            implicitHeight: lines.implicitHeight + 2 * Appearance.spacing.s
            radius: Appearance.rounding.verysmall
            color: Appearance.colors.colLayer2
            StyledText {
                id: lines
                x: Appearance.spacing.m
                y: Appearance.spacing.s
                width: parent.width - 2 * x
                text: root.modelData.text
                textFormat: Text.PlainText
                wrapMode: Text.WrapAnywhere
                font.family: Appearance.font.family.monospace
                font.variableAxes: ({})
                font.pixelSize: Appearance.font.pixelSize.smallie
                color: Appearance.colors.colOnLayer1
            }
        }
    }
    Component {
        id: table
        Column {
            id: rows
            readonly property bool wideKeys: root.modelData.rows.some(r => r.marks.bind || r.marks.chord)
            function rowAt(i: int): Item { return each.itemAt(i) }
            Repeater {
                id: each
                model: root.modelData.rows
                delegate: GuideRow {
                    width: rows.width
                    ring: root.ring
                    marked: root.markedRow === index
                    nameWidth: rows.wideKeys ? Appearance.room(232) : Math.min(Appearance.room(Math.max(96, Math.min(270, 24 + 8 * Book.longest(root.modelData.rows)))), rows.width * 0.48)
                }
            }
        }
    }
}
