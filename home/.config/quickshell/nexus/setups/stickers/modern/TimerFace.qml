// From impasto (github.com/andreumassanet/impasto), desktop/faces/{Squares,Wides,Larges}.qml. GPL-3.0.
import QtQuick

import "../theme"
import "../services"
import "../components"

WidgetFace {
    id: face

    label: Tr.t("Timer")
    reading: TimerService.display
    note: TimerService.state
    tint: TimerService.running ? face.ink.text : face.ink.muted
    extraShare: face.family === "4x2" ? 0.42 : 0

    RingIndicator {
        anchors.fill: parent
        thickness: 3
        progress: TimerService.progress
        trackColor: face.ink.dim
        fillColor: Theme.indicatorTimer

        Text {
            anchors.centerIn: parent
            text: "󱎫"
            font.family: Theme.fontMono
            font.pixelSize: 16
            color: face.ink.text
        }
    }

    extra: [
        Row {
            visible: face.family === "4x2"
            anchors.bottom: parent.bottom
            anchors.right: parent.right
            spacing: 6

            PillButton {
                text: TimerService.action
                implicitHeight: 30
                ink: face.ink
                onClicked: TimerService.toggle()
            }

            IconButton {
                iconColor: face.ink.text
                icon: "󰅖"
                name: Tr.t("Cancel")
                enabled: TimerService.running
                opacity: TimerService.running ? 1 : 0.35
                onClicked: TimerService.cancel()
            }
        }
    ]
}
