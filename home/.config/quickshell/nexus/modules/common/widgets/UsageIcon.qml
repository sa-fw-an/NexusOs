import QtQuick
import qs.services
import qs.modules.common

// The icon of an app by its id, or a plain sign for one that has none
Item {
    id: root
    property string app: ""
    property real implicitSize: 32
    readonly property string icon: root.app !== "" ? ScreenTime.iconOf(root.app) : ""
    implicitWidth: root.implicitSize
    implicitHeight: root.implicitSize

    AppIcon {
        anchors.fill: parent
        visible: root.icon !== ""
        implicitSize: root.implicitSize
        source: root.icon
    }
    MaterialSymbol {
        anchors.centerIn: parent
        visible: root.app !== "" && root.icon === ""
        text: root.app === "org.quickshell" ? "settings" : "web_asset"
        iconSize: Math.round(root.implicitSize * 0.8)
        color: Appearance.colors.colSubtext
    }
}
