// From impasto (github.com/andreumassanet/impasto), desktop/faces/{Squares,Wides,Larges}.qml. GPL-3.0.
import QtQuick
import Quickshell

import "../theme"
import "../services"
import "../components"

Card {
    id: face

    readonly property date today: clock.date

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    WidgetFace {
        anchors.fill: parent
        visible: face.family !== "4x4"
        plain: true
        size: face.size
        ink: face.ink
        label: Tr.date(face.today, "MMMM")
        reading: `${face.today.getDate()}`
        note: face.family === "4x2" || TasksService.pending === 0 ? Tr.date(face.today, "dddd") : `${Tr.date(face.today, "ddd")} · ${TasksService.line}`
        extraShare: face.family === "4x2" ? 0.62 : 0

        Text {
            anchors.centerIn: parent
            text: "󰃭"
            font.family: Theme.fontMono
            font.pixelSize: 30
            color: face.ink.text
        }

        extra: [
            Column {
                visible: face.family === "4x2"
                anchors.fill: parent
                anchors.topMargin: 8
                spacing: 10

                Row {
                    width: parent.width

                    Repeater {
                        model: 7

                        Column {
                            id: day

                            required property int index

                            readonly property date date: {
                                const base = new Date(face.today)
                                base.setDate(base.getDate() - (base.getDay() + 6) % 7 + day.index)
                                return base
                            }
                            readonly property bool today: day.date.toDateString() === face.today.toDateString()

                            width: parent.width / 7
                            spacing: 4

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: Tr.initial(day.date)
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeLabel
                                color: face.ink.muted
                            }

                            Rectangle {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: 24
                                height: 24
                                radius: 12
                                color: day.today ? face.ink.accent : "transparent"

                                Text {
                                    anchors.centerIn: parent
                                    text: `${day.date.getDate()}`
                                    font.family: Theme.fontFamily
                                    font.pixelSize: Theme.fontSizeSmall
                                    font.weight: day.today ? Font.DemiBold : Font.Normal
                                    color: day.today ? face.ink.accentText : face.ink.text
                                }
                            }
                        }
                    }
                }

                Text {
                    width: parent.width
                    text: TasksService.line
                    horizontalAlignment: Text.AlignRight
                    elide: Text.ElideRight
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    color: face.ink.muted
                }
            }
        ]
    }

    Loader {
        anchors.fill: parent
        anchors.margins: 18
        active: face.family === "4x4"
        sourceComponent: Item {
            Text {
                id: name
                text: Tr.date(face.today, "MMMM")
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeLarge
                font.weight: Font.DemiBold
                color: face.ink.text
            }

            Text {
                anchors.right: parent.right
                anchors.baseline: name.baseline
                text: Tr.date(face.today, "yyyy")
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                color: face.ink.muted
            }

            MonthGrid {
                y: name.height + 6
                width: parent.width
                height: agenda.y - y - 16
                ink: face.ink
                today: face.today
            }

            Rectangle {
                y: agenda.y - 9
                width: parent.width
                height: 1
                color: face.ink.dim
                opacity: 0.5
            }

            TaskLines {
                id: agenda
                y: parent.height - height
                width: parent.width
                ink: face.ink
            }
        }
    }
}
