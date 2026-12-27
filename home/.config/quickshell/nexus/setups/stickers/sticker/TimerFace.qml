// From impasto (github.com/andreumassanet/impasto), desktop/faces/sticker/TimerFace.qml. GPL-3.0.
import QtQuick

import "../theme"
import "../services"

Spread {
    id: face
    seed: "timer"

    readonly property bool on: TimerService.running
    readonly property color tint: face.on ? face.ink.red : face.ink.muted

    hue: face.tint
    reading: face.on ? TimerService.display : Tr.t("Timer")
    note: TimerService.state
    filled: true

    Tone { id: tone; hue: face.tint }

    Cut {
        id: plate

        anchors.fill: parent
        shape: "cookie"
        lobes: 7
        depth: 0.07
        seed: face.seed
        fill: tone.fill

        Ring {
            anchors.centerIn: parent
            width: plate.side * 0.66
            height: width
            thickness: plate.side * 0.075
            fraction: TimerService.progress
            color: tone.deep
            track: tone.track
        }

        Text {
            anchors.centerIn: parent
            text: face.on ? TimerService.display : "󱎫"
            font.family: face.on ? Theme.fontFamily : Theme.fontMono
            font.pixelSize: Math.round(plate.side * (face.on ? 0.15 : 0.26))
            font.weight: Font.Bold
            color: tone.deep
        }
    }

    extra: [
        Row {
            spacing: 6
            x: face.large ? (parent.width - width) / 2 : 0

            Dot {
                width: Math.min(parent.parent.height, 56)
                height: width
                seed: face.seed + "go"
                hue: face.ink.green
                glyph: TimerService.running && !TimerService.paused ? "󰏤" : "󰐊"
                onClicked: TimerService.toggle()
            }

            Dot {
                width: Math.min(parent.parent.height, 56)
                height: width
                visible: TimerService.running
                seed: face.seed + "stop"
                hue: face.ink.paper
                glyph: "󰅖"
                onClicked: TimerService.cancel()
            }
        }
    ]
}
