import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs

// For a panel that covers the screen and keeps the keyboard: a window that opens on this desktop, or Settings that is
// asked for again, would stay unseen behind it. `asked` then says that the panel should close.
Scope {
    id: root
    property bool active: false
    signal asked()

    Connections {
        target: Hyprland
        enabled: root.active
        function onRawEvent(ev) { // openwindow>>ADDRESS,WORKSPACE,CLASS,TITLE
            if (ev.name === "openwindow" && ev.data.split(",")[1] === Hyprland.focusedWorkspace?.name) root.asked();
        }
    }
    Connections {
        target: GlobalStates
        enabled: root.active
        function onSettingsShown() { root.asked(); }
    }
}
