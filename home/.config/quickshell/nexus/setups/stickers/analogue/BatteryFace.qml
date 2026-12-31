// From impasto (github.com/andreumassanet/impasto), desktop/faces/analogue/BatteryFace.qml. GPL-3.0.
import QtQuick

import "../theme"
import "../services"
import "../components"

Instrument {
    id: face

    line: BatteryService.available ? `${BatteryService.percent}% · ${BatteryService.stateWord}` : Tr.t("No battery")
    reading: BatteryService.available ? `${BatteryService.percent}%` : "—"
    note: BatteryService.available
        ? BatteryService.line : Tr.t("nothing to read")

    BatteryCell {
        anchors.centerIn: parent
        ink: face.ink
        size: Math.min(parent.width, parent.height / 0.48)
        fraction: BatteryService.percent / 100
        charging: BatteryService.charging || BatteryService.full && BatteryService.plugged
        fill: BatteryService.low ? BatteryService.tint : face.ink.text
    }
}
