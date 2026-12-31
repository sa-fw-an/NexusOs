pragma Singleton
import QtQuick
import qs.services as Nexus
import "../theme"

QtObject {
    id: root
    readonly property bool radioOn: Nexus.Network.wifiEnabled
    readonly property bool wiredConnected: Nexus.Network.ethernet
    readonly property bool wifiConnected: !root.wiredConnected && Nexus.Network.wifiLinked
    readonly property bool online: (root.wiredConnected || root.wifiConnected) && !Nexus.Network.noInternet
    readonly property int signalStrength: Nexus.Network.networkStrength
    readonly property real strength: root.signalStrength / 100
    readonly property string connectionName: root.wiredConnected ? Tr.t("Wired") : root.wifiConnected && Nexus.Network.networkName !== "" ? Nexus.Network.networkName
        : root.radioOn ? Tr.t("Offline") : Tr.t("Wi-Fi off")
    readonly property string stateLine: Nexus.Network.noInternet ? Tr.t("no internet") : root.wiredConnected ? Tr.t("connected by cable") : root.wifiConnected ? Tr.t("signal %1%").arg(root.signalStrength)
        : root.radioOn ? Tr.t("no network") : Tr.t("switched off")
    readonly property string icon: root.wiredConnected ? "󰈁" : !root.radioOn ? "󰤮" : root.wifiConnected ? root.strengthIcon(root.signalStrength) : "󰤯"
    readonly property var networks: Nexus.Network.friendlyWifiNetworks
    readonly property bool scanning: Nexus.Network.wifiScanning
    function strengthIcon(percent: int): string { return percent > 80 ? "󰤨" : percent > 55 ? "󰤥" : percent > 30 ? "󰤢" : "󰤟" }
}
