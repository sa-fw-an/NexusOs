pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.services.core

/**
 * "the screen the user is on" — one place for every popup, OSD and menu that is not tied
 * to a particular screen. It is Hyprland's focused monitor (laptop panel, external display or a
 * Remote Desktop output such as RDP-1), null-safe: while Hyprland briefly reports no focused
 * monitor (hotplug, lock, an RDP output coming or going) the last focused one is kept, and if that
 * one is gone, a Remote Desktop screen wins over the built-in panel (if a remote session is
 * connected, that is where the user is), then the first screen.
 */
Singleton {
    id: root

    property string lastName: ""
    readonly property string focusedName: Hyprland.focusedMonitor?.name ?? ""
    onFocusedNameChanged: if (focusedName !== "") lastName = focusedName

    readonly property ShellScreen screen: {
        const screens = Screens.screens; // never Qt's stand-in for "no screen"
        const want = root.focusedName || root.lastName;
        return screens.find(s => s.name === want)
            ?? screens.find(s => root.isRemote(s.name))
            ?? screens[0]
            ?? null;
    }
    readonly property string name: root.screen?.name ?? ""
    // the user is looking at a Remote Desktop output (no backlight, not the laptop panel)
    readonly property bool remote: root.isRemote(root.name)

    // Lua (for a `function() ... end` dispatch) that brings a window's desktop to the user's screen
    // before it is focused, when the window is on a screen the user can't see from here: one side
    // is a Remote Desktop output. Between two physical displays focus simply moves (both are visible).
    function bringLua(address) {
        const w = HyprlandData.windowByAddress[address];
        const wsId = w?.workspace?.id ?? 0;
        if (wsId <= 0) return "";
        const mon = HyprlandData.monitors.find(m => m.id === w.monitor)?.name ?? "";
        const here = root.name;
        if (!mon || !here || mon === here || !(root.isRemote(here) || root.isRemote(mon))) return "";
        return `hl.dispatch(hl.dsp.focus({ workspace = ${wsId}, on_current_monitor = true })); `;
    }

    function isRemote(name) {
        return /^RDP-\d+$/.test(name ?? "");
    }
    function isInternal(name) {
        return /^(eDP|LVDS|DSI)/.test(name ?? "");
    }
}
