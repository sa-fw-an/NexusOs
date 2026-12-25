import QtQuick
import qs.services

// Finds out that the screen is on again although nothing told us (Hyprland has no event for it, and a plain
// `hyprctl dispatch` writes no file): while the screens count as off, this window asks for a frame. A dark screen does not
// deliver one, so nothing runs then; the first frame of a lit screen makes HyprlandData look.
Item {
    id: root
    visible: false
    readonly property bool waiting: !HyprlandData.screensOn
    readonly property var win: root.Window.window
    function look() { if (root.waiting && root.win?.visible) { HyprlandData.lookAgain(); again.restart(); } }
    onWaitingChanged: if (waiting) again.restart(); else again.stop()
    onWinChanged: root.look() // the bar was made anew or shown again (after the lock screen): somebody looks at it
    Connections {
        target: root.waiting ? root.win : null
        function onVisibleChanged() { root.look(); }
        function onAfterAnimating() { // on the main thread, unlike frameSwapped (see FrameTap)
            root.look();
        }
    }
    Timer { id: again; interval: 1100; onTriggered: root.win?.update() } // once after each frame, not repeating
}
