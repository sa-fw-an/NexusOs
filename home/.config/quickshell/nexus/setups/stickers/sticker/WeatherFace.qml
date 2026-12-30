// From impasto (github.com/andreumassanet/impasto), desktop/faces/sticker/WeatherFace.qml. GPL-3.0.
import QtQuick
import Quickshell

import "../theme"
import "../services"

Spread {
    id: face
    seed: "weather"

    readonly property bool known: WeatherService.available
    readonly property string glyph: WeatherService.glyph
    readonly property string sky: WeatherService.sky
    readonly property color tint: !face.known ? face.ink.muted
        : face.sky === "sun" ? face.ink.yellow : face.ink.blue

    readonly property var ahead: WeatherService.ahead.slice(0, face.large ? 4 : 3)

    Uses { active: face.live; weather: true }

    line: face.known ? WeatherService.place : ""
    hue: face.tint
    reading: face.known ? WeatherService.description : Tr.t("No forecast")
    note: face.known ? [WeatherService.place, WeatherService.range].filter(part => part !== "").join(" · ")
        : Tr.t("no reading yet")
    filled: face.ahead.length > 0

    Tone { id: tone; hue: face.tint }

    Cut {
        id: plate

        anchors.fill: parent
        shape: face.sky === "night" ? "circle" : "cookie"
        lobes: face.sky === "sun" ? 9 : 5
        depth: face.sky === "sun" ? 0.12 : 0.08
        seed: face.seed
        fill: tone.fill

        Column {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: -plate.side * 0.02

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: face.glyph
                font.family: Theme.fontMono
                font.pixelSize: Math.round(plate.side * 0.15)
                color: tone.deep
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: face.known ? `${WeatherService.temperature}°` : "—"
                font.family: Theme.fontFamily
                font.pixelSize: Math.round(plate.side * 0.27)
                font.weight: Font.Bold
                color: tone.deep
            }
        }
    }

    extra: [
        Row {
            id: hours

            readonly property real side: Math.min(parent.height, 74,
                (parent.width - (face.ahead.length - 1) * spacing) / Math.max(1, face.ahead.length))

            spacing: 4
            x: face.large ? (parent.width - width) / 2 : 0

            Repeater {
                model: ScriptModel {
                    values: face.ahead
                }

                Cut {
                    id: hour

                    required property var modelData
                    required property int index

                    Tone { id: hourTone; hue: face.tint }

                    width: hours.side
                    height: hours.side
                    shape: "circle"
                    lean: Theme.stickerLean * 0.6
                    seed: face.seed + "hour" + hour.index
                    fill: hourTone.fill

                    Column {
                        anchors.centerIn: parent

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: hour.modelData.hour + (hour.modelData.tomorrow ? "⁺" : hour.modelData.unit)
                            font.family: Theme.fontMono
                            font.pixelSize: Math.max(10, Math.round(hour.side * 0.18))
                            color: hourTone.deep
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: `${hour.modelData.temperature}°`
                            font.family: Theme.fontFamily
                            font.pixelSize: Math.max(12, Math.round(hour.side * 0.28))
                            font.weight: Font.Bold
                            color: hourTone.deep
                        }
                    }
                }
            }
        }
    ]
}
