// From impasto (github.com/andreumassanet/impasto), bar/widgets/BarZone.qml. GPL-3.0.
import QtQuick
import Quickshell
import qs.modules.common.widgets
import "../theme"
import "../services"
import "../components"

// Brightness and the processor as small rings, side by side.
Capsule {
    id: root

    required property var bar

    pad: 3

    Uses { stats: true }

    Gauge {
        visible: BrightnessService.available
        glyph: BrightnessService.icon
        progress: BrightnessService.percent / 100
        tip: Tr.t("Brightness %1%").arg(BrightnessService.percent)
        page: "brightness"
        onTurned: steps => BrightnessService.setPercent(BrightnessService.percent + steps * 5)
    }
    Gauge {
        glyph: "󰓅"
        progress: StatsService.cpu / 100
        fill: StatsService.cpu >= 90 ? Theme.indicatorBad : StatsService.cpu >= 70 ? Theme.indicatorWarn : Theme.indicator
        tip: Tr.t("Processor %1").arg(StatsService.cpuText)
        page: "system"
    }

    component Gauge: Item {
        id: gauge
        property string glyph: ""
        property real progress: 0
        property color fill: Theme.indicator
        property string tip: ""
        property string page: ""
        signal turned(int steps)

        implicitWidth: 28
        implicitHeight: Theme.capsuleHeight
        Accessible.role: Accessible.Button
        Accessible.name: gauge.tip
        Accessible.onPressAction: root.bar.toggle(gauge.page)

        RingIndicator {
            anchors.centerIn: parent
            width: 22
            height: 22
            thickness: 2
            progress: gauge.progress
            trackColor: mouse.containsMouse || root.bar.page === gauge.page ? "#6b6b6b" : Theme.indicatorDim
            fillColor: gauge.fill

            Text {
                anchors.centerIn: parent
                text: gauge.glyph
                font.family: Theme.fontMono
                font.pixelSize: 12
                color: Theme.text
            }
        }
        MouseArea {
            id: mouse
            property real travel: 0
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.bar.toggle(gauge.page)
            onWheel: event => {
                travel += event.angleDelta.y
                const steps = Math.trunc(travel / 120)
                travel -= steps * 120
                if (steps !== 0) gauge.turned(steps)
            }
        }
        PopupToolTip {
            extraVisibleCondition: mouse.containsMouse && root.bar.page !== gauge.page
            anchorEdges: Edges.Bottom
            text: gauge.tip
        }
    }
}
