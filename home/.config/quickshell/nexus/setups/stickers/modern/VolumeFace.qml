// From impasto (github.com/andreumassanet/impasto), desktop/faces/{Squares,Wides,Larges}.qml. GPL-3.0.
import QtQuick

import "../theme"
import "../services"
import "../components"

WidgetFace {
    id: face

    label: Tr.t("Volume")
    reading: !AudioService.available ? "—" : AudioService.muted ? Tr.t("Muted") : `${AudioService.volume}%`
    note: AudioService.available ? AudioService.device : Tr.t("no output")
    tint: AudioService.muted || !AudioService.available ? face.ink.muted : face.ink.text
    extraShare: face.family === "4x2" ? 0.42 : 0

    RingIndicator {
        anchors.fill: parent
        thickness: 3
        progress: AudioService.muted ? 0 : AudioService.volume / 100
        trackColor: face.ink.dim
        fillColor: face.ink.text

        Text {
            anchors.centerIn: parent
            text: AudioService.icon
            font.family: Theme.fontMono
            font.pixelSize: 16
            color: AudioService.muted ? face.ink.muted : face.ink.text
        }
    }

    extra: [
        UsageBar {
            visible: face.family === "4x2"
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            progress: AudioService.muted ? 0 : AudioService.volume / 100
            fillColor: face.ink.text
            trackColor: face.ink.raised
        }
    ]
}
