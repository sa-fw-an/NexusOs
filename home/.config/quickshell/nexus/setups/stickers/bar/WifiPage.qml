// From impasto (github.com/andreumassanet/impasto), bar/island/NetworkDetail.qml. GPL-3.0.
import QtQuick
import qs.services
import "../theme"
import "../services"

Listing {
    id: root

    title: "Wi-Fi"
    // switching off can cut off whoever is connected from afar: the shell asks for a second press then
    line: Network.offAsked ? Tr.t("Press again to switch off. %1").arg(Network.dropText) : NetworkService.radioOn ? (NetworkService.scanning ? Tr.t("Scanning…") : NetworkService.connectionName) : Tr.t("Switched off")
    lineColor: Network.offAsked ? Theme.indicatorWarn : Theme.textMuted
    on: NetworkService.radioOn
    scan: NetworkService.scanning ? "" : Tr.t("Rescan")
    empty: !NetworkService.radioOn ? Tr.t("Turn Wi-Fi on to see what is around") : NetworkService.scanning ? Tr.t("Looking for networks…") : Tr.t("Nothing in range")
    model: NetworkService.radioOn ? NetworkService.networks : []
    key: "ssid"
    onScanned: Network.rescanWifi()
    onToggled: Network.toggleWifi()
    Component.onCompleted: if (NetworkService.radioOn) Network.rescanWifi()

    row: Entry {
        id: entry
        required property var modelData
        readonly property bool busy: Network.wifiConnectTarget === entry.modelData
        glyph: NetworkService.strengthIcon(entry.modelData.strength)
        name: entry.modelData.ssid
        note: entry.busy ? Tr.t("Connecting…") : entry.modelData.active ? Tr.t("Connected") : entry.asking ? Tr.t("Password needed")
            : [`${entry.modelData.strength}%`, entry.modelData.isSecure ? Tr.t("secured") : ""].filter(part => part !== "").join(" · ")
        trailing: entry.modelData.isSecure ? "󰌾" : ""
        chosen: entry.modelData.active
        asking: entry.modelData.askingPassword
        onClicked: {
            if (entry.asking) entry.modelData.askingPassword = false
            else if (!entry.modelData.active) Network.connectToWifiNetwork(entry.modelData)
        }
        onAnswered: password => Network.joinWifi(entry.modelData, password)
    }
}
