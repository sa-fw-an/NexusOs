import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.SystemTray
import qs.modules.ii.bar
import "../theme"

// Every program that asks for a place in the tray, in a capsule of its own.
Capsule {
    id: root

    property var menu: null
    readonly property bool busy: grab.active

    visible: SystemTray.items.values.length > 0
    pad: 10

    HyprlandFocusGrab {
        id: grab
        windows: [root.menu]
        onCleared: {
            root.menu?.close()
            root.menu = null
        }
    }

    Row {
        spacing: 12
        height: parent.height

        Repeater {
            model: ScriptModel { values: SystemTray.items.values }

            SysTrayItem {
                required property SystemTrayItem modelData
                item: modelData
                implicitWidth: 16
                implicitHeight: 16
                anchors.verticalCenter: parent.verticalCenter
                onMenuOpened: window => {
                    if (root.menu && root.menu !== window) root.menu.close()
                    root.menu = window
                    grab.active = true
                }
                onMenuClosed: grab.active = false
            }
        }
    }
}
