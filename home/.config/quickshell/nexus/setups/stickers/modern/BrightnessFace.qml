// From impasto (github.com/andreumassanet/impasto), desktop/faces/{Squares,Wides,Larges}.qml. GPL-3.0.
import QtQuick

import "../theme"
import "../services"
import "../components"

WidgetFace {
    id: face

    label: Tr.t("Brightness")
    reading: BrightnessService.available ? `${BrightnessService.percent}%` : "—"
    note: BrightnessService.available ? Tr.t("backlight") : Tr.t("no backlight")
    extraShare: face.family === "4x2" ? 0.42 : 0

    RingIndicator {
        anchors.fill: parent
        thickness: 3
        progress: BrightnessService.percent / 100
        trackColor: face.ink.dim
        fillColor: face.ink.text

        Text {
            anchors.centerIn: parent
            text: BrightnessService.icon
            font.family: Theme.fontMono
            font.pixelSize: 16
            color: face.ink.text
        }
    }

    extra: [
        UsageBar {
            visible: face.family === "4x2"
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            progress: BrightnessService.percent / 100
            fillColor: face.ink.text
            trackColor: face.ink.raised
        }
    ]
}
