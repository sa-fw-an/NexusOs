// From impasto (github.com/andreumassanet/impasto), desktop/faces/{Squares,Wides,Larges}.qml. GPL-3.0.
import QtQuick
import Quickshell

import "../theme"
import "../services"
import "../components"

WidgetFace {
    id: face

    label: "Bluetooth"
    reading: BluetoothService.summary
    note: BluetoothService.stateLine
    extraShare: face.family === "4x2" ? 0.36 : 0

    Text {
        anchors.centerIn: parent
        text: BluetoothService.icon
        font.family: Theme.fontMono
        font.pixelSize: 30
        color: BluetoothService.enabled ? face.ink.text : face.ink.muted
    }

    extra: [
        Column {
            visible: face.family === "4x2" && BluetoothService.connectedDevices.length > 1
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            spacing: 3

            Repeater {
                model: ScriptModel {
                    values: BluetoothService.connectedDevices.slice(0, 3)
                }

                Text {
                    required property var modelData

                    width: parent.width
                    textFormat: Text.PlainText
                    text: modelData.name
                    horizontalAlignment: Text.AlignRight
                    elide: Text.ElideRight
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeLabel
                    color: face.ink.muted
                }
            }
        }
    ]
}
