// From impasto (github.com/andreumassanet/impasto), desktop/faces/sticker/VolumeFace.qml. GPL-3.0.
import QtQuick

import "../theme"
import "../services"

Spread {
    id: face
    seed: "volume"

    readonly property color tint: AudioService.muted || !AudioService.available ? face.ink.muted : face.ink.blue

    hue: face.tint
    reading: !AudioService.available ? Tr.t("No sound") : AudioService.muted ? Tr.t("Muted") : `${AudioService.volume}%`
    note: AudioService.available ? AudioService.device : Tr.t("no output")

    Tone { id: tone; hue: face.tint }

    Cut {
        id: plate

        anchors.fill: parent
        shape: "cookie"
        lobes: 4
        depth: 0.06
        turn: Math.PI / 4
        seed: face.seed
        fill: tone.fill

        Ring {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: plate.side * 0.04
            width: plate.side * 0.64
            height: width
            thickness: plate.side * 0.085
            start: 150
            sweep: 240
            fraction: AudioService.muted ? 0 : AudioService.volume / 100
            color: tone.deep
            track: tone.track
        }

        Text {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: plate.side * 0.05
            text: AudioService.icon
            font.family: Theme.fontMono
            font.pixelSize: Math.round(plate.side * 0.2)
            color: tone.deep
        }
    }
}
