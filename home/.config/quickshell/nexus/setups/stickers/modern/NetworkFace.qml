// From impasto (github.com/andreumassanet/impasto), desktop/faces/{Squares,Wides,Larges}.qml. GPL-3.0.
import QtQuick

import "../theme"
import "../services"
import "../components"

WidgetFace {
    id: face

    label: NetworkService.wiredConnected ? Tr.t("Network") : "Wi-Fi"
    reading: NetworkService.connectionName
    note: NetworkService.stateLine

    Text {
        anchors.centerIn: parent
        text: NetworkService.icon
        font.family: Theme.fontMono
        font.pixelSize: 30
        color: NetworkService.online ? face.ink.text : face.ink.muted
    }
}
