// From impasto (github.com/andreumassanet/impasto), bar/modules/BatteryModule.qml. GPL-3.0.
import QtQuick
import QtQuick.Layouts
import "../theme"
import "../services"
import "../components"

Page {
    pageWidth: 316

    RowLayout {
        Layout.fillWidth: true
        spacing: 13

        RingIndicator {
            implicitWidth: Theme.cardMark
            implicitHeight: Theme.cardMark
            thickness: 3
            progress: BatteryService.percent / 100
            trackColor: Theme.indicatorDim
            fillColor: BatteryService.tint

            Text {
                anchors.centerIn: parent
                text: BatteryService.icon
                font.family: Theme.fontMono
                font.pixelSize: 18
                color: Theme.text
            }
        }
        Words {
            title: `${BatteryService.percent}%`
            line: BatteryService.line
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 16

        Fact {
            name: Tr.t("Power")
            value: BatteryService.watts > 0 ? `${BatteryService.watts.toFixed(1)} W` : "—"
            note: BatteryService.watts <= 0 ? Tr.t("resting") : BatteryService.charging ? Tr.t("going in") : Tr.t("coming out")
        }
        Fact {
            name: Tr.t("Charge")
            value: BatteryService.capacity > 0 ? `${BatteryService.energy.toFixed(1)} Wh` : "—"
            note: BatteryService.capacity <= 0 ? "" : BatteryService.health > 0 ? Tr.t("of %1 Wh · health %2%").arg(BatteryService.capacity.toFixed(1)).arg(BatteryService.health)
                : Tr.t("of %1 Wh full").arg(BatteryService.capacity.toFixed(1))
        }
    }
}
