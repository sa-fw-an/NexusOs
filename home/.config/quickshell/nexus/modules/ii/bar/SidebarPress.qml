import qs
import qs.services
import qs.services.dashboard

// PanelPress for a sidebar. While that sidebar is off the Dashboard stands in for it, on the screen of the bar.
PanelPress {
    id: root
    property bool left: false
    property string screenName: ""
    readonly property bool own: root.left ? Dashboard.leftSidebarOn : Dashboard.rightSidebarOn
    function put(on: bool): void { if (root.left) GlobalStates.sidebarLeftOpen = on; else GlobalStates.sidebarRightOpen = on; }
    open: root.own ? (root.left ? GlobalStates.sidebarLeftOpen : GlobalStates.sidebarRightOpen)
        : Dashboard.open && Dashboard.screenName === (root.screenName || ActiveScreen.name)
    onShow: if (root.own) root.put(true); else Dashboard.show(root.screenName || ActiveScreen.name)
    onHide: if (root.own) root.put(false); else Dashboard.hide()
}
