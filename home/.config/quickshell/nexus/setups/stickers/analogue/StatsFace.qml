// From impasto (github.com/andreumassanet/impasto), desktop/faces/analogue/StatsFace.qml. GPL-3.0.
import QtQuick

import "../theme"
import "../services"
import "../components"

Card {
    id: root

    stats: true

    Loader {
        anchors.fill: parent
        sourceComponent: root.family === "2x2" ? square : wide
    }

    Component {
        id: square

        Instrument {
            plain: true
            size: root.size
            ink: root.ink
            line: Tr.t("memory %1").arg(StatsService.memoryText)

            Gauge {
                anchors.centerIn: parent
                ink: root.ink
                size: Math.min(parent.width, parent.height)
                fraction: StatsService.cpu / 100
                label: "cpu"
                value: StatsService.cpuText
            }
        }
    }

    Component {
        id: wide

        Item {
            id: panel

            readonly property bool large: root.family === "4x4"
            readonly property real upper: panel.large ? panel.height / 2 : panel.height
            readonly property real gauge: 116

            Gauge {
                x: 18
                y: (panel.upper - panel.gauge) / 2
                ink: root.ink
                size: panel.gauge
                fraction: StatsService.cpu / 100
                label: "cpu"
                value: StatsService.cpuText
            }

            Gauge {
                x: 18 + panel.gauge + 4
                y: (panel.upper - panel.gauge) / 2
                ink: root.ink
                size: panel.gauge
                fraction: StatsService.memoryFraction
                label: Tr.t("memory")
                value: StatsService.memoryUsed
            }

            Column {
                x: 18 + 2 * panel.gauge + 16
                y: panel.upper / 2 - height / 2
                width: panel.width - x - 12
                spacing: 10

                Repeater {
                    model: [
                        { figure: StatsService.load.toFixed(2), word: Tr.t("load") },
                        { figure: StatsService.uptime, word: Tr.t("up") }
                    ]

                    Column {
                        required property var modelData

                        width: parent.width
                        spacing: 1

                        Text {
                            width: parent.width
                            text: parent.modelData.figure
                            fontSizeMode: Text.HorizontalFit
                            minimumPixelSize: Theme.fontSizeLabel
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeLarge
                            font.weight: Font.DemiBold
                            color: root.ink.text
                        }

                        Text {
                            text: parent.modelData.word
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeLabel
                            font.letterSpacing: 1
                            color: root.ink.muted
                        }
                    }
                }
            }

            Column {
                visible: panel.large
                x: 18
                y: panel.upper
                width: panel.width - 36
                height: panel.upper - 18
                spacing: 10

                Repeater {
                    model: [
                        { title: Tr.t("Processor"), reading: StatsService.cpuText,
                          series: StatsService.cpuHistory },
                        { title: Tr.t("Memory"), reading: StatsService.memoryUsed,
                          series: StatsService.memoryHistory }
                    ]

                    Item {
                        id: trace

                        required property var modelData

                        width: parent.width
                        height: (parent.height - 10) / 2

                        Text {
                            id: traceTitle

                            anchors.left: parent.left
                            anchors.top: parent.top
                            text: trace.modelData.title
                            font.family: Theme.fontFamily
                            font.pixelSize: Theme.fontSizeLabel
                            color: root.ink.muted
                        }

                        Text {
                            anchors.right: parent.right
                            anchors.top: parent.top
                            text: trace.modelData.reading
                            font.family: Theme.fontMono
                            font.pixelSize: Theme.fontSizeLabel
                            color: root.ink.text
                        }

                        Sparkline {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.top: traceTitle.bottom
                            anchors.bottom: parent.bottom
                            anchors.topMargin: 2
                            values: trace.modelData.series
                            stroke: root.ink.accent
                        }
                    }
                }
            }
        }
    }
}
