pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Services.UPower
import qs.modules.common

/**
 * Low-power effects. On battery or in the Power Saver profile the compositor drops its
 * GPU-heavy effects (blur, shadows); they come back on AC / another profile. Animations stay: without them windows
 * and desktop swipes jump, and they cost nothing while nothing moves. Only Reduced motion and Game mode stop them.
 * Patterns: DMS Services/DgopService.qml (powerSaver-aware), Omarchy omarchy-toggle-animations + battery service
 * (acts on UPower.onBattery), GameModeToggle.qml (same Hyprland keys). Applied live with `hyprctl eval`, never
 * persisted: the previous values are saved in $XDG_RUNTIME_DIR/nexus-lowpower.prev and restored from there, so
 * Game mode or Settings values are never overwritten (rules and every order: scripts/hyprland/effects.sh). Settings → Power → "Lighter effects on battery".
 */
Singleton {
    id: root

    readonly property bool enabled: Config.options?.battery?.lowPowerEffects ?? true
    readonly property bool onBattery: UPower.onBattery
    readonly property bool powerSaver: PowerProfiles.profile === PowerProfile.PowerSaver
    readonly property bool active: Config.ready && enabled && (onBattery || powerSaver)

    function load() {} // referenced from shell.qml so the singleton exists from startup

    function sync() {
        Quickshell.execDetached([Quickshell.shellPath("scripts/hyprland/effects.sh"), "lowpower", root.active ? "on" : "off"]);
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
