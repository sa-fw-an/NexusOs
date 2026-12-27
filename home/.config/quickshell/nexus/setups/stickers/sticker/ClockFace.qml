// From impasto (github.com/andreumassanet/impasto), desktop/faces/sticker/ClockFace.qml. GPL-3.0.
import QtQuick
import Quickshell

import "../theme"
import "../services"

Item {
    id: root

    property string size: "m"
    property bool live: true
    readonly property string family: root.size === "s" ? "2x2" : root.size === "l" ? "4x4" : "4x2"
    property var ink: Theme.stickerInk
    readonly property string seed: "clock"

    readonly property bool dial: root.family === "2x2" || root.family === "4x4"
    readonly property real side: Math.min(root.width, root.height)

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    Loader {
        anchors.fill: parent
        sourceComponent: root.dial ? dialFace : figures
    }

    Component {
        id: dialFace

        Item {
            Tone { id: tone; hue: root.ink.accent }

            Cut {
                id: plate

                readonly property real middle: plate.width / 2
                readonly property real hours: clock.date.getHours() % 12 + clock.date.getMinutes() / 60
                readonly property real minutes: clock.date.getMinutes()

                anchors.centerIn: parent
                anchors.verticalCenterOffset: root.family === "4x4" ? -root.side * 0.05 : 0
                width: root.side * (root.family === "4x4" ? 0.88 : 1)
                height: width
                shape: "cookie"
                lobes: 12
                seed: root.seed
                fill: tone.fill

                Repeater {
                    model: 12

                    Rectangle {
                        required property int index

                        readonly property real angle: index / 12 * 2 * Math.PI

                        width: plate.width * (index % 3 === 0 ? 0.055 : 0.034)
                        height: width
                        radius: width / 2
                        color: tone.deep
                        opacity: 0.8
                        x: plate.middle + plate.width * 0.35 * Math.cos(angle) - width / 2
                        y: plate.middle + plate.width * 0.35 * Math.sin(angle) - height / 2
                    }
                }

                Rectangle {
                    x: plate.middle - width / 2
                    y: plate.middle - height + width / 2
                    width: plate.width * 0.08
                    height: plate.width * 0.27
                    radius: width / 2
                    color: tone.deep
                    transform: Rotation {
                        origin.x: plate.width * 0.04
                        origin.y: plate.width * 0.27 - plate.width * 0.04
                        angle: plate.hours * 30
                    }
                }

                Rectangle {
                    x: plate.middle - width / 2
                    y: plate.middle - height + width / 2
                    width: plate.width * 0.055
                    height: plate.width * 0.36
                    radius: width / 2
                    color: root.ink.red
                    transform: Rotation {
                        origin.x: plate.width * 0.0275
                        origin.y: plate.width * 0.36 - plate.width * 0.0275
                        angle: plate.minutes * 6
                    }
                }

                Rectangle {
                    anchors.centerIn: parent
                    width: plate.width * 0.09
                    height: width
                    radius: width / 2
                    color: root.ink.paper
                }
            }

            Tag {
                visible: root.family === "4x4"
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.horizontalCenterOffset: root.side * 0.12
                y: plate.y + plate.height - height * 0.35
                seed: root.seed + "date"
                hue: root.ink.red
                reading: Tr.date(clock.date, "dddd")
                note: Tr.date(clock.date, "d MMMM yyyy")
                size: 1.3
                room: root.width * 0.8
            }
        }
    }

    Component {
        id: figures

        Item {
            readonly property string stamp: Tr.date(clock.date, SettingsService.clockFormat)
            readonly property var parts: stamp.split(" ")[0].split("")
            readonly property var hues: [root.ink.accent, root.ink.red, root.ink.yellow,
                                         root.ink.green, root.ink.blue]
            readonly property real tall: Math.min(root.height * 0.82, (root.width * 0.96 + 4 * root.height * 0.08) / 3.4)

            Row {
                id: time

                x: (parent.width - width) / 2
                anchors.verticalCenter: parent.verticalCenter
                spacing: -root.height * 0.08

                Repeater {
                    model: time.parent.parts

                    Cut {
                        id: figure

                        required property string modelData
                        required property int index

                        readonly property bool colon: figure.modelData === ":"

                        Tone { id: tone; hue: time.parent.hues[figure.index % 5] }

                        anchors.verticalCenter: parent.verticalCenter
                        width: time.parent.tall * (figure.colon ? 0.36 : 0.76)
                        height: time.parent.tall * (figure.colon ? 0.58 : 1)
                        shape: "soft"
                        seed: root.seed + figure.index
                        fill: tone.fill

                        Text {
                            anchors.centerIn: parent
                            text: figure.modelData
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.round(time.parent.tall * (figure.colon ? 0.4 : 0.66))
                            font.weight: Font.Bold
                            color: tone.deep
                        }
                    }
                }
            }

            Tag {
                visible: time.parent.stamp.indexOf(" ") > 0
                x: time.x + time.width - width * 0.6
                y: parent.height - height - root.height * 0.02
                seed: root.seed + "date"
                hue: root.ink.paper
                reading: time.parent.stamp.split(" ")[1] ?? ""
                size: 0.8
                room: root.height
            }
        }
    }
}
