pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

/**
 * Caps Lock / Num Lock state from the keyboard LEDs (/sys/class/leds/input*::capslock|numlock).
 * Adapted from noctalia Services/Keyboard/LockKeysService.qml (MIT): FolderListModel over /sys/class/leds,
 * one FileView per LED, the first read only syncs (no *Changed signal, so nothing flashes at start).
 * sysfs sends no change notification, so instead of noctalia's always-on 200 ms poll:
 *   - while a consumer holds a ref (`ServiceRef { service: LockKeys; active: ... }`: the lock screen's
 *     password field) the LEDs are read every 250 ms;
 *   - otherwise only on demand: Hyprland binds Caps_Lock / Num_Lock (transparent) to the global shortcut
 *     `quickshell:lockKeysChanged`, which reads the LEDs until one has changed. Once is not enough: Caps Lock goes on
 *     with the press, but off only when the key is let go.
 * Signals `lockKeyChanged(kind, on)` feed the Dynamic Island / OSD feedback.
 */
Singleton {
    id: root
    property int refCount: 0
    property bool capsLock: false
    property bool numLock: false
    signal lockKeyChanged(string kind, bool on)

    property int looksLeft: 0
    function poke() { root.looksLeft = 20; pokeTimer.restart(); }
    onLockKeyChanged: root.looksLeft = 0
    Timer {
        id: pokeTimer
        interval: 50
        repeat: true
        running: root.looksLeft > 0
        onTriggered: { root.looksLeft--; root.readAll(); }
    }
    Timer {
        interval: 250
        repeat: true
        running: root.refCount > 0
        onTriggered: root.readAll()
    }
    // Every keyboard has a light of its own, and one that was just plugged in may still be dark: on is what one of them shows.
    function follow(led) {
        const prop = led.kind === "capslock" ? "capsLock" : led.kind === "numlock" ? "numLock" : "";
        if (!prop) return;
        let on = led.lit;
        for (let i = 0; i < leds.count; i++) {
            const o = leds.objectAt(i);
            if (o?.wanted && o.kind === led.kind && o.lit) on = true;
        }
        const told = led.initialDone;
        led.initialDone = true;
        if (root[prop] === on) return;
        root[prop] = on;
        if (told) root.lockKeyChanged(led.kind, on);
    }
    function readAll() {
        for (let i = 0; i < leds.count; i++) {
            const o = leds.objectAt(i);
            if (o?.wanted) o.reload();
        }
    }

    Instantiator {
        id: leds
        model: FolderListModel {
            folder: "file:///sys/class/leds"
            showFiles: false
            showDirs: true
            showDotAndDotDot: false
            showOnlyReadable: true
        }
        delegate: FileView {
            id: led
            required property string fileName
            required property string filePath
            readonly property string kind: led.fileName.split("::")[1] ?? ""
            // FolderListModel name filters do not apply to directories: keep only keyboard lock LEDs
            readonly property bool wanted: led.fileName.startsWith("input") && (led.kind === "capslock" || led.kind === "numlock")
            path: led.wanted ? led.filePath + "/brightness" : ""
            printErrors: false
            property bool initialDone: false
            property bool lit: false
            onLoaded: {
                const t = led.text().trim();
                if (!/^[0-9]+$/.test(t)) return;
                led.lit = parseInt(t, 10) !== 0;
                root.follow(led);
            }
            onLoadFailed: if (led.lit) { led.lit = false; root.follow(led); } // unplugged
        }
    }

    GlobalShortcut {
        name: "lockKeysChanged"
        description: "Caps Lock / Num Lock pressed (bound transparently in Hyprland): read the LEDs"
        onPressed: root.poke()
        onReleased: root.poke() // however long it was held
    }
    IpcHandler {
        target: "lockKeys"
        function state(): string { return JSON.stringify({ capsLock: root.capsLock, numLock: root.numLock, refCount: root.refCount, leds: leds.count }); }
        function poke(): void { root.poke(); }
    }
}
