// After TaskRow of impasto (github.com/andreumassanet/impasto), components/TaskRow.qml. GPL-3.0.
import QtQuick
import Quickshell

import "../theme"
import "../services"

// What is open on the board: a line that says how much, and the first cards. A click on the circle finishes one.
Column {
    id: root

    property var ink: Theme.ink
    property int most: 2

    spacing: 5

    Text {
        width: parent.width
        text: `${Tr.t("Today")} · ${TasksService.line}`
        elide: Text.ElideRight
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeLabel
        font.weight: Font.DemiBold
        color: root.ink.muted
    }

    Repeater {
        model: ScriptModel {
            values: TasksService.open.slice(0, root.most).map(card => card.id) // ids: with new objects ScriptModel gives rows each other's card
        }

        Item {
            id: row

            required property string modelData

            width: root.width
            height: 18

            Rectangle {
                id: box
                anchors.verticalCenter: parent.verticalCenter
                width: 14
                height: 14
                radius: 7
                color: press.containsMouse ? root.ink.accent : "transparent"
                border.color: press.containsMouse ? root.ink.accent : root.ink.muted
                border.width: 1.5

                Text {
                    anchors.centerIn: parent
                    visible: press.containsMouse
                    text: "󰄬"
                    font.family: Theme.fontMono
                    font.pixelSize: 10
                    color: root.ink.accentText
                }

                MouseArea {
                    id: press
                    anchors.fill: parent
                    anchors.margins: -4
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: TasksService.finish(row.modelData)
                }
            }

            Text {
                anchors.left: box.right
                anchors.leftMargin: 8
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: TasksService.open.find(card => card.id === row.modelData)?.text ?? ""
                elide: Text.ElideRight
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                color: root.ink.text
            }
        }
    }
}
