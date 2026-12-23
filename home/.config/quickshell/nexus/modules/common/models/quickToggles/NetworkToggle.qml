import QtQuick
import qs.services

QuickToggleModel {
    name: Translation.tr("Internet")
    statusText: Network.offAsked ? Translation.tr("Press again to turn off. SSH and Remote Desktop will drop.") : Network.networkName
    tooltipText: Network.offAsked ? statusText : Translation.tr("%1 | Right-click to configure").arg(Network.networkName)
    icon: Network.materialSymbol

    toggled: Network.wifiStatus !== "disabled"
    mainAction: () => Network.toggleWifi()
    hasMenu: true
}
