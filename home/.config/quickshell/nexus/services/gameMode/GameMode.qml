pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

/**
 * Game mode for the Dashboard tile: window animations, blur and shadows off until it is turned off again.
 * Hyprland's config auto-reload is off (misc:disable_autoreload), so it applies live like LowPower.qml: the previous
 * values are kept in $XDG_RUNTIME_DIR/nexus-gamemode.prev (the file existing = on, so a shell reload keeps the state).
 */
Singleton {
    id: root
    property bool on: false

    readonly property string prevFile: `${Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"}/nexus-gamemode.prev`

    function toggle() {
        if (run.running) return; // a second click before the first has landed
        root.on = !root.on;
        run.command = [Quickshell.shellPath("scripts/hyprland/effects.sh"), "gamemode", root.on ? "on" : "off"];
        run.running = true;
    }
    Process { id: run }
    Process {
        running: true
        command: ["test", "-f", root.prevFile]
        onExited: code => root.on = code === 0
    }
}
