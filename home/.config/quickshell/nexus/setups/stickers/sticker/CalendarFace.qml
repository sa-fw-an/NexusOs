// From impasto (github.com/andreumassanet/impasto), desktop/faces/sticker/CalendarFace.qml. GPL-3.0.
import QtQuick
import qs.modules.common.widgets.events

import qs.services as Nexus
import "../theme"
import "../services"

Item {
    id: root

    property string size: "m"
    property bool live: true
    readonly property string family: root.size === "s" ? "2x2" : root.size === "l" ? "4x4" : "4x2"
    property var ink: Theme.stickerInk
    readonly property string seed: "calendar"

    readonly property date today: Nexus.DateTime.now
    readonly property real side: Math.min(root.width, root.height)

    Tone { id: tone; hue: root.ink.red }

    Loader {
        anchors.fill: parent
        sourceComponent: root.family === "4x4" ? month : room
    }

    Component {
        id: room

        Spread {
            size: root.size
            ink: root.ink
            seed: root.seed
            hue: root.ink.red
            reading: Tr.date(root.today, "MMMM")
            note: TasksService.line

            Cut {
                id: day

                anchors.centerIn: parent
                width: parent.width * 0.92
                height: parent.height
                shape: "soft"
                seed: root.seed
                fill: tone.fill

                Column {
                    anchors.centerIn: parent
                    spacing: -day.side * 0.04

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: Math.min(implicitWidth, day.width * 0.86)
                        text: Tr.date(root.today, "dddd").toUpperCase()
                        fontSizeMode: Text.HorizontalFit
                        minimumPixelSize: 9
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeLabel + 1
                        font.weight: Font.Bold
                        font.letterSpacing: 1.6
                        color: tone.deep
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: `${root.today.getDate()}`
                        font.family: Theme.fontFamily
                        font.pixelSize: Math.round(day.side * 0.5)
                        font.weight: Font.Bold
                        color: tone.deep
                    }
                }
            }

            Dot {
                visible: TasksService.pending > 0
                live: false
                x: parent.width * 0.7
                y: parent.height * 0.7 // above, it lies on the name of the day
                width: parent.width * 0.32
                height: width
                seed: root.seed + "due"
                hue: root.ink.accent
                glyph: `${Math.min(99, TasksService.pending)}`
            }
        }
    }

    Component {
        id: month

        Cut {
            id: sheet

            readonly property var cells: Tr.cells(root.today)

            anchors.fill: parent
            anchors.margins: root.side * 0.03
            shape: "soft"
            lean: Theme.stickerLean * 0.3
            seed: root.seed
            fill: root.ink.paper

            Text {
                id: title
                x: sheet.side * 0.09
                y: sheet.side * 0.06
                text: Tr.date(root.today, "MMMM")
                font.family: Theme.fontFamily
                font.pixelSize: Math.round(sheet.side * 0.09)
                font.weight: Font.Bold
                color: tone.deep
            }

            Tag {
                visible: TasksService.pending > 0
                anchors.verticalCenter: title.verticalCenter
                x: sheet.width - width - sheet.side * 0.07
                seed: root.seed + "due"
                hue: root.ink.red
                reading: TasksService.line
                size: 0.72
                shadow: false
            }

            Grid {
                id: grid

                readonly property real cellWidth: width / 7
                readonly property real cellHeight: height / (1 + sheet.cells.length / 7)

                x: sheet.side * 0.06
                y: title.y + title.height + sheet.side * 0.02
                width: sheet.width - 2 * x
                height: sheet.height - y - sheet.side * 0.06
                columns: 7

                Repeater {
                    model: Tr.weekdays

                    Item {
                        required property var modelData

                        width: grid.cellWidth
                        height: grid.cellHeight

                        Text {
                            anchors.centerIn: parent
                            text: parent.modelData
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeLabel
                            font.weight: Font.Bold
                            color: Theme.paperInkMuted
                        }
                    }
                }

                Repeater {
                    model: sheet.cells

                    Item {
                        id: cell

                        required property int modelData

                        readonly property bool today: cell.modelData === root.today.getDate()

                        width: grid.cellWidth
                        height: grid.cellHeight

                        Cut {
                            anchors.centerIn: parent
                            visible: cell.today
                            width: Math.min(parent.width, parent.height) * 1.1
                            height: width
                            shape: "cookie"
                            lobes: 10
                            depth: 0.08
                            seed: root.seed + "today"
                            fill: tone.hue
                            shadow: false
                        }

                        Text {
                            anchors.centerIn: parent
                            visible: cell.modelData > 0
                            text: `${cell.modelData}`
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeRegular
                            font.weight: cell.today ? Font.Bold : Font.Medium
                            color: cell.today ? tone.deep : Theme.paperInk
                        }

                        EventDots {
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.bottom: parent.bottom
                            date: new Date(root.today.getFullYear(), root.today.getMonth(), cell.modelData, 12) // noon: a day can lack its midnight
                            shown: cell.modelData > 0 && !cell.today
                            dot: 3
                            ink: tone.hue
                        }
                    }
                }
            }
        }
    }
}
