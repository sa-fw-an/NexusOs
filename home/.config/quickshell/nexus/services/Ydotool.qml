pragma Singleton

import qs
import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common.act

/**
 * Keys pressed for the on-screen keyboard. ydotoold goes on holding a key after the shell has gone, and the window system
 * adds a held Shift, Ctrl or Alt to what is typed on every other keyboard. So `held` is the only place that says what is
 * down, and everything is let go when the screen locks, when the board closes and when a shell starts.
 * Locked capitals (shiftMode 2) hold no key by themselves: Shift goes down with each key of the board and up with it.
 */
Singleton {
    id: root
    property int shiftMode: 0 // 0: off, 1: on, 2: lock
    property list<int> shiftKeys: [42, 54] // Keycodes for Shift keys (left and right)
    property list<int> held: []
    property list<int> raised: [] // the keys that are down with a Shift of their own
    property list<string> waiting: []

    // one after the other: two programs started together may arrive in the wrong order, and a key would stay down
    function send(events) {
        root.waiting = [...root.waiting, ...events];
        root.next();
    }

    function next() {
        if (sender.running || root.waiting.length === 0) return;
        sender.code = -1;
        sender.command = ["ydotool", "key", "--key-delay", "0", ...root.waiting];
        root.waiting = [];
        sender.running = true;
    }

    Process {
        id: sender
        property int code: -1 // stays when ydotool could not be started
        onExited: exitCode => sender.code = exitCode
        onRunningChanged: {
            if (running) return;
            if (sender.code === 0) root.told = false;
            else if (root.pressed && !root.told) {
                root.told = true;
                Act.say(Translation.tr("The on-screen keyboard can't type"), Translation.tr("ydotool did not take the key. Is its service (ydotoold) running?"));
            }
            root.next();
        }
    }
    property bool pressed: false // somebody types; what is let go at the start of the shell is no reason for a message
    property bool told: false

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
        root.raised = [];
        root.shiftMode = 0; // Reset shift mode
        root.send(Array.from(Array(249).keys()).map(keycode => `${keycode}:0`));
    }

    function releaseShiftKeys() {
        root.held = root.held.filter(keycode => !root.shiftKeys.includes(keycode));
        root.raised = [];
        root.shiftMode = 0; // Reset shift mode
        root.send(root.shiftKeys.map(keycode => `${keycode}:0`));
    }

    function lockShift() {
        root.releaseShiftKeys();
        root.shiftMode = 2;
    }

    function press(keycode, capital = false) {
        if (GlobalStates.screenLocked) return; // nothing could let it go again
        root.pressed = true;
        const down = capital ? [root.shiftKeys[0], keycode] : [keycode];
        if (capital) root.raised = [...root.raised.filter(k => k !== keycode), keycode];
        root.held = [...root.held.filter(k => !down.includes(k)), ...down];
        root.send(down.map(k => `${k}:1`));
    }

    function release(keycode) {
        const up = [keycode], last = root.raised.length === 1 && root.raised[0] === keycode;
        if (last) up.push(root.shiftKeys[0]);
        root.raised = root.raised.filter(k => k !== keycode);
        root.held = root.held.filter(k => !up.includes(k));
        root.send(up.map(k => `${k}:0`));
    }
}
