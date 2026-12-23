pragma Singleton

import Quickshell

/**
 * the screens per-screen windows (Variants) are created on. Skips Qt's FALLBACK screen,
 * zero-size and unnamed screens: when every output disappears (lid + DPMS, RDP output going away,
 * some resumes) Qt invents a FALLBACK screen and Quickshell can wedge at ~1 core with dead IPC
 * (quickshell#919, #107). Centralised like Caelestia services/Screens.qml (GPL-3.0).
 */
Singleton {
    readonly property list<ShellScreen> screens: Quickshell.screens.filter(s => s && s.name && s.name !== "FALLBACK" && s.width > 0 && s.height > 0)
    function has(name) { return screens.some(s => s.name === name); }
}
