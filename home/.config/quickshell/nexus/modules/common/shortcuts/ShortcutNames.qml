pragma Singleton
import QtQuick
import Quickshell
import qs.services

// One human name per keyboard shortcut, shared by the Cheatsheet and Settings > Keyboard shortcuts, so both
// surfaces say the same thing and neither shows config keys ("sidebar.left.enable") or ">>" shorthand.
// Keys are the Hyprland bind descriptions (hyprland/keybinds.lua + custom/keybinds.lua); anything not listed
// just loses its "Category:" prefix. label() returns the translated string.
// (GNOME Settings > Keyboard Shortcuts: one label per action, the same strings as gnome-shell's overlay help.)
Singleton {
    id: root
    readonly property var titles: ({
        "Workspace: Focus": "Go to desktop", "Window: Send to workspace": "Send window to desktop",
        "Window: Focus": "Focus window", "Window: Snap": "Snap window", "Window: Move": "Move window",
        "Window: Resize": "Resize window", "Window: Close": "Close window",
        "Project: laptop / duplicate / extend / second screen": "Display mode (laptop, duplicate, extend, second)",
        // human labels for upstream descriptions that carry config keys or ">>" shorthand (never show config keys)
        "Shell: Dashboard (left sidebar if sidebar.left.enable)": "Dashboard",
        "Shell: Dashboard notifications (right sidebar if sidebar.right.enable)": "Notifications",
        "Shell: Toggle media controls": "Media player",
        "Shell: Toggle session menu": "Power menu",
        "Shell: Toggle widget overlay": "Widget overlay",
        "Shell: Toggle on-screen keyboard": "On-screen keyboard",
        "Shell: Toggle cheatsheet": "Keyboard shortcuts",
        "Shell: Toggle light/dark mode": "Light / dark mode",
        "Shell: Restart widgets": "Restart the shell widgets",
        "Utilities: Character recognition >> clipboard": "Copy text from the screen",
        "Utilities: Emoji >> clipboard": "Emoji picker",
        "Utilities: Generate AI summary for selected text": "Summarise selected text (AI)",
        "Utilities: Pick color #RRGGBB >> clipboard": "Pick a colour from the screen",
        "Utilities: Record region (no sound)": "Record a region",
        "Utilities: Record screen (with sound)": "Record the screen with sound",
        "Utilities: Screenshot >> clipboard": "Screenshot to clipboard",
        "Utilities: Screenshot >> clipboard & file": "Screenshot to clipboard and file",
        "Utilities: Translate screen content": "Translate the screen",
        "Window: Forcefully zap a window": "Force-close a window",
        "Window: Fullscreen spoof": "Tell the app it is fullscreen",
        "Window: Send to scratchpad": "Send window to scratchpad",
        "Workspace: Toggle scratchpad": "Show scratchpad",
        "Clipboard history (Spotlight)": "Clipboard history",
        "Switch windows (back)": "Switch windows backwards",
        "Switch windows of the same app (back)": "Switch windows of the same app backwards",
        "Spotlight: all apps": "All apps",
        "Media: Play/pause media": "Play / pause"
    })
    function label(description) {
        const d = (description ?? "").trim();
        // the numbered / left-right variants say "desktop" like Mission Control, the bar and the Cheatsheet
        // (GNOME: "Switch to workspace on the left")
        const ws = /^(Workspace: Focus|Window: Send to workspace) (\d+|left|right)$/i.exec(d);
        if (ws) {
            const go = ws[1].startsWith("Workspace");
            const n = ws[2].toLowerCase();
            if (n === "left" || n === "right")
                return go ? (n === "left" ? Translation.tr("Go to the desktop on the left") : Translation.tr("Go to the desktop on the right"))
                    : (n === "left" ? Translation.tr("Send window to the desktop on the left") : Translation.tr("Send window to the desktop on the right"));
            return (go ? Translation.tr("Go to desktop %1") : Translation.tr("Send window to desktop %1")).arg(n);
        }
        const t = root.titles[d] ?? d.replace(/^(Window|Workspace|Shell|Utilities|Media|Screen|Session|App|Project):\s*/, "")
            .replace(/\s*\([^)]*\b[a-z]+\.[a-z]+[a-zA-Z.]*[^)]*\)/g, "") // drop "(... sidebar.left.enable)": config keys
            .replace(/\s*>>\s*/g, " → ");
        return Translation.tr(t);
    }
}
