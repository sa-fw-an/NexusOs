// From iNiR by snowarch (https://github.com/snowarch/inir), GPL-3.0-only
// (families/ansi/modules/BatteryPane.qml).
import QtQuick
import qs.services
import ".."

Pane {
    id: root
    title: Tui.say(Translation.tr("Battery"))
    status: cols > 20 ? Tui.say(Battery.isCharging ? Translation.tr("Charging") : Battery.onAc ? Translation.tr("Plugged in") : Translation.tr("On battery")) : ""
    empty: Battery.available ? "" : Tui.say(Translation.tr("No battery"))
    Column {
        anchors.centerIn: parent
        spacing: Math.round(Tui.ch / 2)
        Big { anchors.horizontalCenter: parent.horizontalCenter; text: Math.round(Battery.percentage * 100) + "%"; scale: Math.min(1, root.cols * Tui.cw / width); tone: Battery.isLowAndNotCharging ? Tui.red : Tui.accent }
        Gauge { anchors.horizontalCenter: parent.horizontalCenter; width: Math.min(root.cols, 30) * Tui.cw; value: Battery.percentage; tone: Battery.isLowAndNotCharging ? Tui.red : Tui.green }
    }
}
