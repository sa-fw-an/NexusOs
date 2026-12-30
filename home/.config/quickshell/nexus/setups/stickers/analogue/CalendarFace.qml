// From impasto (github.com/andreumassanet/impasto), desktop/faces/analogue/CalendarFace.qml. GPL-3.0.
import QtQuick
import Quickshell

import "../theme"
import "../services"
import "../components"

Card {
    id: root

    readonly property date today: clock.date
    readonly property var paperInk: ({
        text: Theme.paperInk, muted: Theme.paperInkMuted, accent: root.ink.accent, accentText: root.ink.accentText
    })

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    Loader {
        anchors.fill: parent
        sourceComponent: root.family === "2x2" ? square : root.family === "4x4" ? month : week
    }

    Component {
        id: square

        Item {
            Leaf {
                anchors.centerIn: parent
                anchors.verticalCenterOffset: 3
                ink: root.ink
                height: parent.height - 34
                width: height * 0.84
                band: 26
                month: Tr.date(root.today, "MMMM").toUpperCase()
                day: `${root.today.getDate()}`
                weekday: Tr.date(root.today, "dddd")
            }
        }
    }

    Component {
        id: week

        Item {
            id: strip

            Leaf {
                id: leaf
                x: 16
                y: 20
                width: 96
                height: parent.height - 36
                band: 26
                ink: root.ink
                month: Tr.date(root.today, "MMMM").toUpperCase()
                day: `${root.today.getDate()}`
                weekday: Tr.date(root.today, "ddd")
            }

            Row {
                id: days

                x: leaf.x + leaf.width + 14
                y: 20
                width: strip.width - x - 14
                height: 58
                spacing: 4

                Repeater {
                    model: 7

                    Leaf {
                        id: day
                        radius: 5

                        required property int index

                        readonly property date date: {
                            const base = new Date(root.today)
                            base.setDate(base.getDate() - (base.getDay() + 6) % 7 + day.index)
                            return base
                        }

                        width: (days.width - 6 * days.spacing) / 7
                        height: days.height
                        ink: root.ink
                        rings: false
                        band: 16
                        today: day.date.toDateString() === root.today.toDateString()
                        month: Tr.initial(day.date)
                        figure: 14
                        day: `${day.date.getDate()}`
                    }
                }
            }

            Text {
                x: days.x
                y: days.y + days.height + 12
                width: days.width
                text: TasksService.line
                elide: Text.ElideRight
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.weight: Font.DemiBold
                color: root.ink.muted
            }

            Text {
                x: days.x
                y: days.y + days.height + 30
                width: days.width
                visible: TasksService.pending > 0
                text: TasksService.open[0]?.text ?? ""
                textFormat: Text.PlainText
                elide: Text.ElideRight
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeRegular
                color: root.ink.text
            }
        }
    }

    Component {
        id: month

        Item {
            Leaf {
                id: sheet

                anchors.fill: parent
                anchors.margins: 16
                anchors.topMargin: 20
                ink: root.ink
                band: 32
                month: Tr.date(root.today, "MMMM yyyy").toUpperCase()

                MonthGrid {
                    x: 12
                    y: sheet.band + 6
                    width: parent.width - 24
                    height: agenda.y - y - 14
                    ink: root.paperInk
                    today: root.today
                }

                Rectangle {
                    x: 14
                    y: agenda.y - 9
                    width: parent.width - 28
                    height: 1
                    color: "#401c1c1e"
                }

                TaskLines {
                    id: agenda
                    x: 14
                    y: parent.height - height - 10
                    width: parent.width - 28
                    ink: root.paperInk
                }
            }
        }
    }
}
