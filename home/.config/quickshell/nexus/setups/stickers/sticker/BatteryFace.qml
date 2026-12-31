// From impasto (github.com/andreumassanet/impasto), desktop/faces/sticker/BatteryFace.qml. GPL-3.0.
import QtQuick
import Quickshell.Widgets

import "../theme"
import "../services"

Spread {
    id: face
    seed: "battery"

    readonly property color tint: BatteryService.low ? BatteryService.tint : face.ink.green

    hue: face.tint
    reading: BatteryService.available ? `${BatteryService.percent}%` : Tr.t("No battery")
    note: BatteryService.available ? BatteryService.line : Tr.t("nothing to read")

    Tone { id: tone; hue: face.tint }

    Cut {
        id: cell

        anchors.centerIn: parent
        width: parent.width * 0.52
        height: parent.height
        shape: "pill"
        seed: face.seed
        fill: tone.fill

        ClippingRectangle {
            anchors.fill: parent
            anchors.margins: cell.edge + cell.width * 0.1
            visible: BatteryService.available
            radius: width / 2
            color: "transparent"

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: parent.height * BatteryService.percent / 100
                color: tone.hue
            }
        }

        Column {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: cell.height * 0.1

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: BatteryService.charging || !BatteryService.available
                text: BatteryService.available ? "󱐋" : "󰂑"
                font.family: Theme.fontMono
                font.pixelSize: Math.round(cell.width * 0.3)
                color: tone.deep
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: BatteryService.available
                text: BatteryService.percent
                font.family: Theme.fontFamily
                font.pixelSize: Math.round(cell.width * 0.36)
                font.weight: Font.Bold
                color: tone.deep
            }
        }
    }
}
