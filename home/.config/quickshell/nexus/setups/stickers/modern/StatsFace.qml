// From impasto (github.com/andreumassanet/impasto), desktop/faces/{Squares,Wides,Larges}.qml. GPL-3.0.
import QtQuick

import "../theme"
import "../services"
import "../components"

WidgetFace {
    id: face

    stats: true
    label: Tr.t("System")
    reading: StatsService.cpuText
    note: `RAM ${StatsService.memoryText}` + (face.family === "2x2" ? "" : ` · ${Tr.t("load")} ${StatsService.load.toFixed(2)}`)
    extraShare: face.family === "4x2" ? 0.45 : 0

    Text {
        anchors.centerIn: parent
        text: "󰻠"
        font.family: Theme.fontMono
        font.pixelSize: 30
        color: face.ink.text
    }

    extra: [
        Sparkline {
            visible: face.family === "4x2"
            anchors.bottom: parent.bottom
            width: parent.width
            height: 48
            values: StatsService.cpuHistory
            stroke: face.ink.accent
        }
    ]

    body: [
        Column {
            anchors.fill: parent
            visible: face.family === "4x4"
            spacing: 12

            Repeater {
                model: [
                    { title: Tr.t("Processor"), reading: StatsService.cpuText, series: StatsService.cpuHistory },
                    { title: Tr.t("Memory"), reading: `${StatsService.memoryUsed} / ${StatsService.memoryTotal}`, series: StatsService.memoryHistory }
                ]

                Item {
                    id: trace

                    required property var modelData

                    width: parent.width
                    height: (parent.height - 12) / 2

                    Text {
                        id: traceTitle
                        text: trace.modelData.title
                        font.family: Theme.fontFamily
                        font.pixelSize: Theme.fontSizeLabel
                        color: face.ink.muted
                    }

                    Text {
                        anchors.right: parent.right
                        text: trace.modelData.reading
                        font.family: Theme.fontMono
                        font.pixelSize: Theme.fontSizeLabel
                        color: face.ink.text
                    }

                    Sparkline {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: traceTitle.bottom
                        anchors.bottom: parent.bottom
                        anchors.topMargin: 4
                        values: trace.modelData.series
                        stroke: face.ink.accent
                    }
                }
            }
        }
    ]
}
