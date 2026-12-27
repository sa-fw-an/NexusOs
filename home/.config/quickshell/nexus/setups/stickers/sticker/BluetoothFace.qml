// From impasto (github.com/andreumassanet/impasto), desktop/faces/sticker/BluetoothFace.qml. GPL-3.0.
import QtQuick

import "../theme"
import "../services"

Spread {
    id: face
    seed: "bluetooth"

    readonly property int connected: BluetoothService.connectedDevices.length
    readonly property color tint: BluetoothService.enabled ? face.ink.blue : face.ink.muted

    hue: face.tint
    reading: BluetoothService.summary
    note: BluetoothService.stateLine

    Tone { id: tone; hue: face.tint }

    Cut {
        id: plate

        anchors.fill: parent
        shape: "cookie"
        lobes: 6
        depth: 0.08
        seed: face.seed
        fill: tone.fill

        Text {
            anchors.centerIn: parent
            text: BluetoothService.enabled ? "󰂯" : "󰂲"
            font.family: Theme.fontMono
            font.pixelSize: Math.round(plate.side * 0.4)
            color: tone.deep
        }
    }

    Dot {
        visible: face.connected > 0
        live: false
        x: parent.width * 0.66
        y: parent.height * 0.02
        width: parent.width * 0.34
        height: width
        seed: face.seed + "count"
        hue: face.ink.accent
        glyph: `${face.connected}`
    }
}
