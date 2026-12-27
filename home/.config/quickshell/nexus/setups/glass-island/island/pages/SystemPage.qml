import QtQuick
import qs.services
import qs.services.core
import "../.."
import "../../widgets"

// Load and battery, with the last minutes as a line.
Page {
    id: root
    implicitHeight: 212
    ServiceRef { service: ResourceUsage; active: root.live }
    component Meter: Rectangle {
        id: meter
        property string title
        property string value
        property string note
        property var history: []
        width: (root.width - 10) / 2; height: 101; radius: 16
        color: root.look.quiet
        Label { look: root.look; x: 14; y: 10; text: meter.title; size: 12.5; color: root.look.second }
        Label { look: root.look; x: 14; y: 25; text: meter.value; size: 26; font.weight: Font.DemiBold }
        Label { look: root.look; anchors { right: parent.right; rightMargin: 14 } y: 10; text: meter.note; size: 11.5; color: root.look.third }
        Area {
            look: root.look
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 14; bottomMargin: 10 }
            height: 28
            levels: Array.from(meter.history).slice(-40)
        }
    }
    Grid {
        columns: 2
        spacing: 10
        Meter { title: Translation.tr("Processor"); value: ResourceUsage.cpuText; history: ResourceUsage.cpuUsageHistory }
        Meter { title: Translation.tr("Memory"); value: ResourceUsage.memoryText; note: ResourceUsage.ready ? ResourceUsage.maxAvailableMemoryString : ""; history: ResourceUsage.memoryUsageHistory }
        Meter { title: Translation.tr("Swap"); value: ResourceUsage.ready ? `${Math.round(ResourceUsage.swapUsedPercentage * 100)}%` : "--"; note: ResourceUsage.ready ? ResourceUsage.maxAvailableSwapString : ""; history: ResourceUsage.swapUsageHistory }
        Rectangle {
            width: (root.width - 10) / 2; height: 101; radius: 16
            color: root.look.quiet
            Label { look: root.look; x: 14; y: 10; text: Translation.tr("Battery"); size: 12.5; color: root.look.second }
            Label { look: root.look; x: 14; y: 25; text: Battery.available ? `${Math.round(Battery.percentage * 100)}%` : "--"; size: 26; font.weight: Font.DemiBold }
            Label { look: root.look; x: 14; anchors { bottom: parent.bottom; bottomMargin: 26 } text: !Battery.available ? Translation.tr("No battery") : Battery.isCharging ? Translation.tr("Charging") : Battery.onAc ? Translation.tr("Plugged in") : Translation.tr("On battery"); size: 12; color: root.look.second }
            Rectangle {
                visible: Battery.available
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 14 }
                height: 5; radius: 3; color: root.look.fill
                Rectangle { width: Math.max(5, parent.width * Battery.percentage); height: 5; radius: 3; color: Battery.isLowAndNotCharging ? root.look.danger : root.look.accent }
            }
        }
    }
}
