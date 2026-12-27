// From impasto (github.com/andreumassanet/impasto), bar/widgets/BatteryWidget.qml. GPL-3.0.
import QtQuick

import "../theme"
import "../services"

RingIndicator {
    id: root

    property real size: Theme.capsuleHeight

    property color glyphColor: Theme.indicator
    property color track: Theme.indicatorDim

    implicitWidth: root.size
    implicitHeight: root.size

    visible: BatteryService.available
    progress: BatteryService.percent / 100
    thickness: 2.5

    trackColor: root.track
    fillColor: BatteryService.tint

    Behavior on fillColor { ColorAnimation { duration: Theme.durationMedium } }

    Text {
        anchors.centerIn: parent
        text: BatteryService.icon
        font.family: Theme.fontMono
        font.pixelSize: Math.round(root.size * 0.38)
        color: root.glyphColor
    }
}
