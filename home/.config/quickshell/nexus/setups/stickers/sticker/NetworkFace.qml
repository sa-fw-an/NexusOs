// From impasto (github.com/andreumassanet/impasto), desktop/faces/sticker/NetworkFace.qml. GPL-3.0.
import QtQuick

import "../theme"
import "../services"

Spread {
    id: face
    seed: "network"

    readonly property bool on: NetworkService.wifiConnected || NetworkService.wiredConnected
    readonly property color tint: face.on ? face.ink.accent : face.ink.muted

    line: NetworkService.connectionName
    hue: face.tint
    reading: NetworkService.connectionName
    note: NetworkService.stateLine

    Tone { id: tone; hue: face.tint }

    Cut {
        id: plate

        anchors.centerIn: parent
        width: parent.width * 0.96
        height: width
        shape: "circle"
        seed: face.seed
        fill: tone.fill

        Text {
            anchors.centerIn: parent
            text: NetworkService.icon
            font.family: Theme.fontMono
            font.pixelSize: Math.round(plate.side * 0.42)
            color: tone.deep
        }
    }
}
