pragma Singleton
import QtQuick
import Quickshell.Bluetooth
import qs.services as Nexus
import "../theme"

QtObject {
    id: root
    readonly property bool available: Nexus.BluetoothStatus.available
    readonly property bool enabled: Nexus.BluetoothStatus.enabled
    readonly property bool scanning: Bluetooth.defaultAdapter?.discovering ?? false
    readonly property var connectedDevices: Nexus.BluetoothStatus.connectedDevices
    readonly property var devices: [...root.connectedDevices, ...Nexus.BluetoothStatus.pairedButNotConnectedDevices]
    readonly property string icon: !root.enabled ? "󰂲" : root.connectedDevices.length > 0 ? "󰂱" : "󰂯"
    readonly property string summary: !root.available ? Tr.t("No adapter") : !root.enabled ? Tr.t("Off")
        : root.connectedDevices.length === 0 ? Tr.t("No devices")
        : root.connectedDevices.length === 1 ? root.connectedDevices[0].name : Tr.t("%1 devices").arg(root.connectedDevices.length)
    readonly property string stateLine: !root.available ? Tr.t("no adapter") : !root.enabled ? Tr.t("switched off")
        : root.connectedDevices.length === 0 ? Tr.t("nothing connected") : Tr.t("connected")
    function batteryOf(device: var): int { return Nexus.BluetoothStatus.batteryOf(device) }
    function toggle(): void { if (Bluetooth.defaultAdapter) Bluetooth.defaultAdapter.enabled = !root.enabled }
    function press(device: var): void { if (device.connected) device.disconnect(); else device.connect() }
    function glyphOf(device: var): string {
        const icon = device?.icon ?? ""
        if (icon.includes("headset") || icon.includes("headphones")) return "󰋋"
        if (icon.includes("audio")) return "󰓃"
        if (icon.includes("mouse")) return "󰍽"
        if (icon.includes("keyboard")) return "󰌌"
        if (icon.includes("phone")) return "󰄜"
        if (icon.includes("computer")) return "󰟀"
        return "󰂯"
    }
}
