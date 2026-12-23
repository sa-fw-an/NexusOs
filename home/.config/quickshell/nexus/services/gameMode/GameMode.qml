pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

/**
 * Game mode for the Dashboard tile: window animations, blur and shadows off until it is turned off again.
 * The old GameModeToggle.qml (end-4) writes shellOverrides/main.lua and counts on Hyprland's config auto-reload, which is
 * off here (misc:disable_autoreload), so it did nothing. This one applies live like LowPower.qml: the previous
 * values are kept in $XDG_RUNTIME_DIR/nexus-gamemode.prev (the file existing = on, so a shell reload keeps the state).
 */
Singleton {
    id: root
    property bool on: false

    readonly property string dir: Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"
    readonly property string prevFile: `${root.dir}/nexus-gamemode.prev`
    // while "Lighter effects on battery" is active the live values are already off: take the ones it saved
    readonly property string applyCmd: `f='${root.prevFile}'; lp='${root.dir}/nexus-lowpower.prev'
[ -f "$f" ] || { if [ -s "$lp" ]; then cat "$lp"; else for k in decoration:blur:enabled decoration:shadow:enabled animations:enabled; do hyprctl getoption -j "$k" | jq -r 'if .bool == null then (.int // 1) elif .bool then 1 else 0 end'; done | tr '\\n' ' '; fi > "$f.tmp" && mv -f "$f.tmp" "$f"; }
hyprctl eval 'hl.config({ decoration = { blur = { enabled = false }, shadow = { enabled = false } }, animations = { enabled = false } })' >/dev/null`
    readonly property string restoreCmd: `f='${root.prevFile}'
[ -f "$f" ] || exit 0
read -r b s a < "$f"; t() { [ "$1" = 0 ] && echo false || echo true; }
hyprctl eval "hl.config({ decoration = { blur = { enabled = $(t $b) }, shadow = { enabled = $(t $s) } }, animations = { enabled = $(t $a) } })" >/dev/null && rm -f "$f"`

    function toggle() {
        root.on = !root.on;
        run.command = ["bash", "-c", root.on ? root.applyCmd : root.restoreCmd];
        run.running = true;
    }
    Process {
        id: run
        onExited: if (!root.on && LowPower.active) LowPower.sync() // on battery: its lighter effects stay
    }
    Process {
        running: true
        command: ["test", "-f", root.prevFile]
        onExited: code => root.on = code === 0
    }
}
