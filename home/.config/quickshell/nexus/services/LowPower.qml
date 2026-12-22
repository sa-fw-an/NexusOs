pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Services.UPower
import qs.modules.common

/**
 * NexusOS low-power effects (Pass 1 L5-08). On battery or in the Power Saver profile the compositor drops its
 * GPU-heavy effects (blur, shadows, window animations); they come back on AC / another profile.
 * Patterns: DMS Services/DgopService.qml (powerSaver-aware), Omarchy omarchy-toggle-animations + battery service
 * (acts on UPower.onBattery), GameModeToggle.qml (same Hyprland keys). Applied live with `hyprctl eval`, never
 * persisted: the previous values are saved in $XDG_RUNTIME_DIR/nexus-lowpower.prev and restored from there, so
 * Game mode or Settings values are never overwritten. Settings → Power → "Lighter effects on battery".
 */
Singleton {
    id: root

    readonly property bool enabled: Config.options?.battery?.lowPowerEffects ?? true
    readonly property bool onBattery: UPower.onBattery
    readonly property bool powerSaver: PowerProfiles.profile === PowerProfile.PowerSaver
    readonly property bool active: Config.ready && enabled && (onBattery || powerSaver)

    function load() {} // referenced from shell.qml so the singleton exists from startup

    readonly property string prevFile: `${Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"}/nexus-lowpower.prev`
    readonly property string applyCmd: `f='${prevFile}'
[ -f "$f" ] || { for k in decoration:blur:enabled decoration:shadow:enabled animations:enabled; do hyprctl getoption -j "$k" | jq -r 'if .bool == null then (.int // 1) elif .bool then 1 else 0 end'; done | tr '\\n' ' ' > "$f.tmp" && mv -f "$f.tmp" "$f"; }
hyprctl eval 'hl.config({ decoration = { blur = { enabled = false }, shadow = { enabled = false } }, animations = { enabled = false } })' >/dev/null`
    readonly property string restoreCmd: `f='${prevFile}'
[ -f "$f" ] || exit 0
read -r b s a < "$f"; t() { [ "$1" = 0 ] && echo false || echo true; }
hyprctl eval "hl.config({ decoration = { blur = { enabled = $(t $b) }, shadow = { enabled = $(t $s) } }, animations = { enabled = $(t $a) } })" >/dev/null && rm -f "$f"`

    function sync() {
        Quickshell.execDetached(["bash", "-c", root.active ? root.applyCmd : root.restoreCmd]);
    }
    onActiveChanged: syncTimer.restart()
    // debounce: plugging in / out flickers onBattery for a moment
    Timer {
        id: syncTimer
        interval: 1500
        onTriggered: root.sync()
    }
    Component.onCompleted: syncTimer.restart()
}
