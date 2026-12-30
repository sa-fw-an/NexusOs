import qs.services
import qs.modules.common
import qs.modules.common.act
import qs.modules.common.widgets
import qs
import QtQuick
import Quickshell

QuickToggleButton {
    toggled: Network.wifiEnabled
    buttonIcon: Network.offAsked ? "warning" : Network.materialSymbol
    onClicked: Network.toggleWifi()
    altAction: () => {
        Act.shell(Network.ethernet ? Config.options.apps.networkEthernet : Config.options.apps.network, Translation.tr("Couldn't open the network settings"))
        GlobalStates.sidebarRightOpen = false
    }
    StyledToolTip {
        text: Network.offAsked ? Translation.tr("Press again to turn off. SSH and Remote Desktop will drop.") : Translation.tr("%1 | Right-click to configure").arg(Network.statusText)
    }
}
