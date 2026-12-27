// From impasto (github.com/andreumassanet/impasto), desktop/faces/analogue/VolumeFace.qml. GPL-3.0.
import QtQuick

import "../theme"
import "../services"
import "../components"

Instrument {
    id: face

    line: !AudioService.available ? Tr.t("No sound") : AudioService.muted ? Tr.t("Muted") : `${AudioService.volume}%`
    reading: !AudioService.available ? Tr.t("No sound") : AudioService.muted ? Tr.t("Muted") : `${AudioService.volume}%`
    note: AudioService.available ? AudioService.device : Tr.t("no output")
    tint: AudioService.muted ? face.ink.muted : face.ink.text
    filled: true

    Knob {
        anchors.centerIn: parent
        ink: face.ink
        size: Math.min(parent.width, parent.height)
        fraction: AudioService.volume / 100
        muted: AudioService.muted
    }

    extra: [
        UsageBar {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            progress: AudioService.muted ? 0 : AudioService.volume / 100
            fillColor: face.ink.accent
            trackColor: face.ink.raised
        }
    ]
}
