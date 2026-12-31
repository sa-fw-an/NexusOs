// The month of impasto (github.com/andreumassanet/impasto), desktop/faces/Larges.qml. GPL-3.0.
import QtQuick
import qs.modules.common.widgets.events

import "../theme"

Grid {
    id: root

    property var ink: Theme.ink
    property date today: new Date()
    property date month: root.today
    readonly property var cells: Tr.cells(root.month)
    readonly property bool current: root.month.getMonth() === root.today.getMonth() && root.month.getFullYear() === root.today.getFullYear()

    readonly property real cellWidth: width / 7
    readonly property real cellHeight: height / (1 + root.cells.length / 7)

    columns: 7

    Repeater {
        model: Tr.weekdays

        Item {
            required property var modelData

            width: root.cellWidth
            height: root.cellHeight

            Text {
                anchors.centerIn: parent
                text: parent.modelData
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeLabel
                font.weight: Font.DemiBold
                color: root.ink.muted
            }
        }
    }

    Repeater {
        model: root.cells

        Item {
            id: cell

            required property int modelData
            readonly property bool today: root.current && cell.modelData === root.today.getDate()

            width: root.cellWidth
            height: root.cellHeight

            Rectangle {
                anchors.centerIn: parent
                width: Math.min(parent.width, parent.height) - 2
                height: width
                radius: width / 2
                visible: cell.today
                color: root.ink.accent
            }

            Text {
                anchors.centerIn: parent
                visible: cell.modelData > 0
                text: `${cell.modelData}`
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.weight: cell.today ? Font.DemiBold : Font.Normal
                color: cell.today ? root.ink.accentText : root.ink.text
            }

            EventDots {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 1
                date: new Date(root.month.getFullYear(), root.month.getMonth(), cell.modelData, 12) // noon: a day can lack its midnight
                shown: root.visible && cell.modelData > 0 && !cell.today
                dot: 3
                ink: root.ink.text
            }
        }
    }
}
