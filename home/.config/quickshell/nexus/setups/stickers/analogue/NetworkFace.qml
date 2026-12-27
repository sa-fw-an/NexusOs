// From impasto (github.com/andreumassanet/impasto), desktop/faces/analogue/NetworkFace.qml. GPL-3.0.
import QtQuick

import "../theme"
import "../services"
import "../components"

Instrument {
    id: face

    line: NetworkService.connectionName
    reading: NetworkService.connectionName
    note: NetworkService.stateLine

    Arcs {
        anchors.centerIn: parent
        ink: face.ink
        size: Math.min(parent.width, parent.height)
        strength: NetworkService.strength
        connected: NetworkService.wifiConnected
        wired: NetworkService.wiredConnected
    }
}
