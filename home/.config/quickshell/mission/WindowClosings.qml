pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Wayland

// When was a window closed? Asking Hyprland 0.57.2 for a picture of a window that has just gone ends the whole shell
// ("invalid object", quickshell#1123, #1481; repaired in Hyprland after 0.57.2), and our lists hear of it a moment later.
// WindowShot asks for nothing new while `recent`. Identical copies in mission/ and nexus/modules/common/widgets/.
Singleton {
    id: root
    readonly property bool recent: quiet.running
    // Moving pictures (WindowShot.follow) ask all the time, and even 10 requests a second can meet a closing window and end the shell. Can be true again with a Hyprland newer than 0.57.2 (it needs f60ccba).
    readonly property bool mayFollow: false
    // the shell itself is about to close a window: it may take a while (it may also ask to save first)
    function expect(): void {
        quiet.interval = 1500;
        quiet.restart();
    }
    Timer {
        id: quiet
        interval: 150
        onTriggered: interval = 150
    }
    Connections {
        target: ToplevelManager.toplevels
        function onObjectRemovedPre(): void { quiet.restart(); }
    }
}
