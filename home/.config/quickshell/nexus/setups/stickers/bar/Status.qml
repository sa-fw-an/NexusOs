// From impasto (github.com/andreumassanet/impasto), bar/widgets/BarZone.qml. GPL-3.0.
import QtQuick
import qs.services as Nexus
import qs.services.dashboard
import "../theme"
import "../services"

Capsule {
    id: root

    required property var bar

    Chip {
        glyph: Nexus.Notifications.silent ? "󰂛" : "󰂚"
        dot: !Nexus.Notifications.silent && Nexus.Notifications.unread > 0
        tint: Nexus.Notifications.silent ? Theme.textMuted : Theme.text
        tip: Nexus.Notifications.silent ? Nexus.Notifications.dndText
            : Nexus.Notifications.unread > 0 ? Tr.t("%1 unread").arg(Nexus.Notifications.unread) : Tr.t("Notifications")
        onClicked: Dashboard.showNotifications(root.bar.name)
    }
    Chip {
        glyph: NetworkService.icon
        tint: NetworkService.online ? Theme.text : Theme.textMuted
        tip: Nexus.Network.statusText
        open: root.bar.page === "wifi"
        onClicked: root.bar.toggle("wifi")
    }
    Chip {
        visible: BluetoothService.available
        glyph: BluetoothService.icon
        tint: BluetoothService.enabled ? Theme.text : Theme.textMuted
        tip: `Bluetooth · ${BluetoothService.summary}`
        open: root.bar.page === "bluetooth"
        onClicked: root.bar.toggle("bluetooth")
    }
    Chip {
        glyph: AudioService.icon
        tint: AudioService.available && !AudioService.muted ? Theme.text : Theme.textMuted
        tip: !AudioService.available ? Tr.t("No output") : AudioService.muted ? Tr.t("Sound muted") : Tr.t("Volume %1%").arg(AudioService.volume)
        open: root.bar.page === "volume"
        onClicked: root.bar.toggle("volume")
        onSecondary: AudioService.toggleMute()
        onTurned: steps => AudioService.setVolume(AudioService.volume + steps * 5)
    }
    Chip {
        visible: BatteryService.available
        glyph: BatteryService.icon
        figure: `${BatteryService.percent}%`
        tint: BatteryService.low ? BatteryService.tint : BatteryService.charging ? Theme.indicatorGood : Theme.text
        tip: BatteryService.line
        open: root.bar.page === "battery"
        onClicked: root.bar.toggle("battery")
    }
}
