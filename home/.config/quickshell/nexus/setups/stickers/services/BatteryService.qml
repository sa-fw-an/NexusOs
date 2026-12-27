pragma Singleton
import QtQuick
import qs.services as Nexus
import "../theme"

QtObject {
    id: root
    readonly property bool available: Nexus.Battery.available
    readonly property int percent: Math.round(Nexus.Battery.percentage * 100)
    readonly property bool charging: root.available && Nexus.Battery.isCharging
    readonly property bool plugged: Nexus.Battery.onAc
    readonly property bool full: root.available && root.percent >= 100
    readonly property bool low: Nexus.Battery.isLowAndNotCharging
    readonly property real watts: Math.abs(Nexus.Battery.energyRate)
    readonly property real capacity: Nexus.Battery.fullEnergy
    readonly property real energy: root.capacity * Nexus.Battery.percentage
    readonly property int health: Math.round(Nexus.Battery.health)
    readonly property color tint: root.low ? (Nexus.Battery.isCritical ? Theme.indicatorBad : Theme.indicatorWarn) : Theme.indicatorGood
    readonly property string stateWord: root.full ? Tr.t("Full") : root.charging ? Tr.t("Charging") : root.plugged ? Tr.t("Plugged in") : Tr.t("On battery")
    // hours and minutes to the end, once the system has worked them out
    readonly property string estimate: {
        const seconds = root.charging ? Nexus.Battery.timeToFull : root.plugged ? 0 : Nexus.Battery.timeToEmpty
        if (root.full) return Tr.t("Fully charged")
        if (!(seconds > 60)) return ""
        const time = Nexus.DateTime.formatDuration(seconds)
        return root.charging ? Tr.t("%1 to full").arg(time) : Tr.t("%1 left").arg(time)
    }
    readonly property string line: root.full || root.estimate === "" ? root.stateWord : `${root.stateWord} · ${root.estimate}`
    readonly property var levelIcons: ["󰂎", "󰁺", "󰁻", "󰁼", "󰁽", "󰁾", "󰁿", "󰂀", "󰂁", "󰂂", "󰁹"]
    readonly property string icon: !root.available ? "󰂑" : root.charging ? "󰂄" : root.low ? "󰂃"
        : root.levelIcons[Math.max(0, Math.min(10, Math.round(root.percent / 10)))]
}
