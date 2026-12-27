// From impasto (github.com/andreumassanet/impasto), desktop/faces/{Squares,Wides,Larges}.qml. GPL-3.0.
import QtQuick

import "../theme"
import "../services"
import "../components"

WidgetFace {
    id: face

    label: Tr.t("Battery")
    reading: BatteryService.available ? `${BatteryService.percent}%` : "—"
    note: !BatteryService.available ? Tr.t("no battery") : face.family === "2x2" ? (BatteryService.estimate || BatteryService.stateWord) : BatteryService.line
    extraShare: face.family === "4x2" ? 0.42 : 0

    BatteryRing { size: 40; glyphColor: face.ink.text; track: face.ink.dim }

    extra: [
        Column {
            visible: face.family === "4x2" && BatteryService.available
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            spacing: 8

            UsageBar {
                width: parent.width
                progress: BatteryService.percent / 100
                fillColor: BatteryService.tint
                trackColor: face.ink.raised
            }

            Text {
                width: parent.width
                text: [BatteryService.watts > 0.05 ? `${BatteryService.watts.toFixed(1)} W` : "", BatteryService.energy > 0 ? `${BatteryService.energy.toFixed(1)} Wh` : ""].filter(part => part !== "").join(" · ")
                horizontalAlignment: Text.AlignRight
                elide: Text.ElideRight
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                color: face.ink.muted
            }
        }
    ]
}
