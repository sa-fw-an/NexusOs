pragma ComponentBehavior: Bound
import QtQuick
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.widgets.surface
import "actions.js" as Actions

// One topic of a chapter: a card with its heading, its text and the buttons that open what it is about.
Card {
    id: root
    required property var modelData
    required property int index
    property var ring: null
    property bool marked: false
    property var markedBlock: ({ block: -1, row: -1 })
    readonly property var tries: root.modelData.tries.filter(t => Object.prototype.hasOwnProperty.call(Actions.LIST, t))
    signal tried(string action)
    signal reached(Item item)
    function rowAt(block: int, row: int): Item { return blocks.itemAt(block)?.rowAt(row) ?? null }

    implicitHeight: column.implicitHeight + 2 * Appearance.spacing.l
    border.color: root.marked ? Appearance.colors.colFocus : Appearance.colors.colCardBorder

    Column {
        id: column
        x: Appearance.spacing.l
        y: Appearance.spacing.l
        width: parent.width - 2 * x
        spacing: Appearance.spacing.s

        StyledText {
            visible: text !== ""
            width: parent.width
            bottomPadding: Appearance.spacing.xs
            text: root.modelData.title
            wrapMode: Text.Wrap
            font.family: Appearance.font.family.title
            font.pixelSize: Appearance.font.pixelSize.large
            font.weight: Font.Medium
            color: Appearance.colors.colOnLayer0
            Accessible.role: Accessible.Heading
            Accessible.name: text
        }
        Repeater {
            id: blocks
            model: root.modelData.blocks
            delegate: GuideBlock {
                width: column.width
                ring: root.ring
                markedRow: root.markedBlock.block === index ? root.markedBlock.row : -1
            }
        }
        Flow {
            visible: root.tries.length > 0
            width: parent.width
            topPadding: Appearance.spacing.xs
            spacing: Appearance.spacing.s
            Repeater {
                model: root.tries
                delegate: SettingsButton {
                    id: button
                    required property string modelData
                    label: Translation.tr(Actions.LIST[button.modelData].label)
                    onClicked: root.tried(button.modelData)
                    onActiveFocusChanged: if (button.activeFocus) root.reached(button)
                }
            }
        }
    }
}
