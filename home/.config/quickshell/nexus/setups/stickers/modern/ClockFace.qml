// From impasto (github.com/andreumassanet/impasto), desktop/faces/{Squares,Wides,Larges}.qml. GPL-3.0.
import QtQuick

import qs.services as Nexus
import "../theme"
import "../services"
import "../components"

WidgetFace {
    id: face

    label: Tr.date(Nexus.DateTime.now, face.family === "2x2" ? "ddd" : "dddd")
    reading: Tr.date(Nexus.DateTime.now, SettingsService.clockFormat)
    readingSize: face.family === "4x4" ? 76 : Theme.fontSizeWidget
    note: Tr.date(Nexus.DateTime.now, face.family === "2x2" ? "d MMMM" : "d MMMM yyyy")

    Text {
        anchors.centerIn: parent
        text: "󰥔"
        font.family: Theme.fontMono
        font.pixelSize: 30
        color: face.ink.text
    }
}
