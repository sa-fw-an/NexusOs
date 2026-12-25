pragma Singleton

import qs
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Keys pressed for the on-screen keyboard. ydotoold goes on holding a key after the shell has gone, and the window system
 * adds a held Shift, Ctrl or Alt to what is typed on every other keyboard. So `held` is the only place that says what is
 * down, and everything is let go when the screen locks, when the board closes and when a shell starts.
 */
Singleton {
    id: root
    property int shiftMode: 0 // 0: off, 1: on, 2: lock
    property list<int> shiftKeys: [42, 54] // Keycodes for Shift keys (left and right)
    property list<int> held: []
    property list<string> waiting: []

    // one after the other: two programs started together may arrive in the wrong order, and a key would stay down
    function send(events) {
        root.waiting = [...root.waiting, ...events];
        root.next();
    }

    function next() {
        if (sender.running || root.waiting.length === 0) return;
        sender.command = ["ydotool", "key", "--key-delay", "0", ...root.waiting];
        root.waiting = [];
        sender.running = true;
    }

    Process {
        id: sender
        onRunningChanged: if (!running) root.next()
    }

    function load() {} // wakes the service at the start of the shell

    // what the shell before this one left pressed
    Component.onCompleted: root.releaseAllKeys()

    Connections {
        target: GlobalStates
        function onScreenLockedChanged() {
            if (GlobalStates.screenLocked) root.releaseAllKeys();
        }
    }

    function releaseAllKeys() {
        root.waiting = [];
        root.held = [];
        root.shiftMode = 0; // Reset shift mode
        root.send(Array.from(Array(249).keys()).map(keycode => `${keycode}:0`));
    }

    function releaseShiftKeys() {
        root.held = root.held.filter(keycode => !root.shiftKeys.includes(keycode));
        root.shiftMode = 0; // Reset shift mode
        root.send(root.shiftKeys.map(keycode => `${keycode}:0`));
    }

    function press(keycode) {
        if (GlobalStates.screenLocked) return; // nothing could let it go again
        if (!root.held.includes(keycode)) root.held = [...root.held, keycode];
        root.send([`${keycode}:1`]);
    }

    function release(keycode) {
        root.held = root.held.filter(held => held !== keycode);
        root.send([`${keycode}:0`]);
    }
}
