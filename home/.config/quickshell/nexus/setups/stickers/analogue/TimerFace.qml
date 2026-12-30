// From impasto (github.com/andreumassanet/impasto), desktop/faces/analogue/TimerFace.qml. GPL-3.0.
import QtQuick

import "../theme"
import "../services"
import "../components"

Instrument {
    id: face

    readonly property bool on: TimerService.running

    line: face.on ? `${TimerService.display} · ${TimerService.label}` : Tr.t("Ready to focus")
    reading: TimerService.display
    note: TimerService.state
    tint: face.on ? face.ink.text : face.ink.muted
    filled: true

    Hourglass {
        anchors.centerIn: parent
        ink: face.ink
        size: Math.min(parent.height, parent.width / 0.72)
        fraction: face.on ? TimerService.progress : 1
        running: TimerService.going
    }

    extra: [
        Row {
            anchors.left: parent.left
            anchors.top: parent.top
            spacing: 10

            PillButton {
                ink: face.ink
                text: TimerService.action
                implicitHeight: 30
                onClicked: TimerService.toggle()
            }

            IconButton {
                anchors.verticalCenter: parent.verticalCenter
                iconColor: face.ink.text
                icon: "󰅖"
                name: Tr.t("Cancel")
                iconSize: 13
                enabled: TimerService.running
                opacity: TimerService.running ? 1 : 0.35
                onClicked: TimerService.cancel()
            }
        }
    ]
}
