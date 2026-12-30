// From impasto (github.com/andreumassanet/impasto), bar/island/OsdLayer.qml. GPL-3.0.
import QtQuick
import qs.modules.common.widgets
import "../theme"
import "../components"

// Volume and brightness while they are being turned.
Item {
    id: root

    property var event: null

    Row {
        anchors.centerIn: parent
        anchors.verticalCenterOffset: 4
        spacing: 14

        MaterialSymbol {
            anchors.verticalCenter: parent.verticalCenter
            text: root.event?.icon ?? ""
            fill: 1
            iconSize: 20
            color: Theme.text
        }
        UsageBar {
            anchors.verticalCenter: parent.verticalCenter
            implicitWidth: 146
            progress: root.event?.value ?? 0
            fillColor: root.event?.accent === "error" ? Theme.textMuted : Theme.accent
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(38, implicitWidth)
            horizontalAlignment: Text.AlignRight
            text: root.event?.subtitle ?? ""
            textFormat: Text.PlainText
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
            color: Theme.text
        }
    }
}
