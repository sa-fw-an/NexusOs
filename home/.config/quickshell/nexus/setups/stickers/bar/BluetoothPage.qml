// From impasto (github.com/andreumassanet/impasto), bar/island/BluetoothDetail.qml. GPL-3.0.
import QtQuick
import Quickshell.Bluetooth
import qs.services as Nexus
import "../theme"
import "../services"

Listing {
    id: root

    readonly property var around: BluetoothService.scanning ? Nexus.BluetoothStatus.unpairedDevices : []

    title: "Bluetooth"
    line: BluetoothService.scanning ? Tr.t("Searching…") : BluetoothService.summary
    on: BluetoothService.enabled
    scan: BluetoothService.scanning ? Tr.t("Stop") : Tr.t("Search")
    empty: !BluetoothService.enabled ? Tr.t("Turn Bluetooth on to see your devices") : BluetoothService.scanning ? Tr.t("Looking for devices…") : Tr.t("No devices yet. Search to add one.")
    model: BluetoothService.enabled ? [...BluetoothService.devices, ...root.around] : []
    key: "address"
    onScanned: Bluetooth.defaultAdapter.discovering = !BluetoothService.scanning
    onToggled: BluetoothService.toggle()
    Component.onDestruction: if (Bluetooth.defaultAdapter?.discovering) Bluetooth.defaultAdapter.discovering = false

    row: Entry {
        id: entry
        required property var modelData
        readonly property bool busy: entry.modelData.pairing || entry.modelData.state === BluetoothDeviceState.Connecting || entry.modelData.state === BluetoothDeviceState.Disconnecting
        readonly property int charge: BluetoothService.batteryOf(entry.modelData)
        glyph: BluetoothService.glyphOf(entry.modelData)
        name: entry.modelData.name
        chosen: entry.modelData.connected
        note: entry.busy ? Tr.t("Working…") : entry.modelData.connected ? [Tr.t("Connected"), entry.charge >= 0 ? Tr.t("battery %1%").arg(entry.charge) : ""].filter(part => part !== "").join(" · ")
            : entry.modelData.paired ? Tr.t("Paired") : Tr.t("New")
        onClicked: entry.modelData.paired ? BluetoothService.press(entry.modelData) : Nexus.BluetoothStatus.pair(entry.modelData)
    }
}
