// From impasto (github.com/andreumassanet/impasto), desktop/faces/{Squares,Wides,Larges}.qml. GPL-3.0.
import QtQuick

import "../theme"
import "../services"
import "../components"

WidgetFace {
    id: face

    readonly property bool known: WeatherService.available

    weather: true
    label: WeatherService.place !== "" ? WeatherService.place : Tr.t("Weather")
    reading: face.known ? `${WeatherService.temperature}°` : "--°"
    note: !face.known ? Tr.t("no forecast") : face.family === "2x2" ? WeatherService.description
        : [WeatherService.description, face.family === "4x4" ? Tr.t("feels %1°").arg(WeatherService.feelsLike) : "", WeatherService.range].filter(part => part !== "").join(" · ")
    extraShare: face.family === "4x2" ? 0.45 : 0

    Text {
        anchors.centerIn: parent
        text: WeatherService.glyph
        font.family: Theme.fontMono
        font.pixelSize: 34
        color: face.ink.text
    }

    extra: [
        Loader {
            anchors.fill: parent
            active: face.family === "4x2"
            sourceComponent: Row {
                anchors.fill: parent

                Repeater {
                    model: WeatherService.ahead.slice(0, 3)

                    Item {
                        id: block

                        required property var modelData

                        width: parent.width / Math.max(1, WeatherService.ahead.slice(0, 3).length)
                        height: parent.height

                        Column {
                            anchors.centerIn: parent
                            spacing: 3

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: block.modelData.hour + (block.modelData.tomorrow ? "⁺" : block.modelData.unit)
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.fontSizeLabel
                                color: face.ink.muted
                            }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: block.modelData.glyph
                                font.family: Theme.fontMono
                                font.pixelSize: 20
                                color: face.ink.text
                            }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: `${block.modelData.temperature}°`
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSmall
                                color: face.ink.text
                            }
                        }
                    }
                }
            }
        }
    ]

    body: [
        Loader {
            anchors.fill: parent
            active: face.family === "4x4"
            sourceComponent: Row {
                anchors.fill: parent

                Repeater {
                    model: WeatherService.ahead.slice(0, 5)

                    Item {
                        id: block

                        required property var modelData

                        width: parent.width / Math.max(1, WeatherService.ahead.slice(0, 5).length)
                        height: parent.height

                        Column {
                            anchors.centerIn: parent
                            spacing: 8

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: block.modelData.hour + (block.modelData.tomorrow ? "⁺" : block.modelData.unit)
                                font.family: Theme.fontMono
                                font.pixelSize: Theme.fontSizeLabel
                                color: face.ink.muted
                            }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: block.modelData.glyph
                                font.family: Theme.fontMono
                                font.pixelSize: 26
                                color: face.ink.text
                            }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: `${block.modelData.temperature}°`
                                font.family: Theme.fontFamily
                                font.pixelSize: Theme.fontSizeSmall
                                color: face.ink.text
                            }
                        }
                    }
                }
            }
        }
    ]
}
