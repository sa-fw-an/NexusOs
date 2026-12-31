import QtQuick
import Quickshell.Wayland

// The picture of a window, for the dock, Mission Control, the window switcher and Snap: a ScreencopyView that never asks
// while windows are closing (see WindowClosings). Without a recent close it asks at once.
// Identical copies in mission/ and nexus/modules/common/widgets/.
ScreencopyView {
    id: root
    property var window: null       // a Toplevel, or null
    property bool follow: false     // a moving picture, not one (see WindowClosings.mayFollow)
    property int delay: 0           // ms before the first picture
    property var asked: null
    property real askedAt: 0

    function ask(): void {
        root.askedAt = Date.now();
        // a closed window stays an object without a handle: only what is in the list has a picture
        root.asked = root.window && ToplevelManager.toplevels.values.includes(root.window) ? root.window : null;
    }
    function again(): void {        // Hyprland can refuse a picture (a window that is being resized)
        if (WindowClosings.recent) return;
        if (Math.abs(Date.now() - root.askedAt) < 300) { // the answer may still be on its way
            if (root.hasContent) later.restart(); // it has come, and is of the size before: once more in a moment
            return;
        }
        root.asked = null;
        listen.restart();
    }
    function soon(): void {
        if (root.delay > 0) first.restart();
        else listen.restart();
    }
    onWindowChanged: {
        root.asked = null;
        root.soon();
    }
    Component.onCompleted: if (!root.asked) root.soon()
    onFollowChanged: if (root.follow && !WindowClosings.mayFollow) fresh.restart() // chosen: one new picture, unless this one is new
    Timer {
        id: later
        interval: 300
        onTriggered: root.again()
    }
    Timer {
        id: fresh
        interval: 60 // running over a row of cards asks only for the one that is left
        onTriggered: if (root.follow && root.hasContent && !WindowClosings.recent && Math.abs(Date.now() - root.askedAt) > 1000) { root.askedAt = Date.now(); root.captureFrame(); }
    }
    Timer {
        id: first
        interval: root.delay
        onTriggered: listen.restart()
    }
    // Building a card or an animation holds the shell up, and a window that closed meanwhile is still in our list: first
    // read what has arrived, then ask.
    Timer {
        id: listen
        interval: 25
        onTriggered: if (!WindowClosings.recent) root.ask()
    }
    // `live` would ask for the next picture the moment one arrives; ten a second look alive at this size.
    Timer {
        interval: 100
        repeat: true
        running: root.follow && WindowClosings.mayFollow && root.hasContent && !WindowClosings.recent
        onTriggered: root.captureFrame()
    }
    Connections {
        target: WindowClosings
        function onRecentChanged(): void { if (!WindowClosings.recent && !root.asked && !first.running) listen.restart(); }
    }
    captureSource: root.asked
    live: false
}
