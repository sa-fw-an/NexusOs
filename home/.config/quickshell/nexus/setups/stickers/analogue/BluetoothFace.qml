// From impasto (github.com/andreumassanet/impasto), desktop/faces/analogue/BluetoothFace.qml. GPL-3.0.
import QtQuick

import "../theme"
import "../services"
import "../components"

Instrument {
    id: face

    readonly property int connected: BluetoothService.connectedDevices.length

    line: BluetoothService.summary
    reading: BluetoothService.summary
    note: BluetoothService.stateLine

    Item {
        id: plate

        anchors.fill: parent

        readonly property real side: Math.min(width, height)

        Repeater {
            model: [0.62, 0.9]

            Rectangle {
                required property int index
                required property real modelData

                anchors.centerIn: parent
                width: plate.side * modelData
                height: width
                radius: width / 2
                color: "transparent"
                border.color: face.connected > 0 ? face.ink.accent : face.ink.dim
                border.width: index === 0 ? 2 : 1
                opacity: index === 0 ? 1 : 0.6
            }
        }

        Text {
            anchors.centerIn: parent
            text: "󰂯"
            font.family: Theme.fontMono
            font.pixelSize: Math.round(plate.side * 0.4)
            color: BluetoothService.enabled ? face.ink.text : face.ink.muted
        }
    }
}
