pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "../modules/ii/guide/guide.js" as Guide

/**
 * What the buttons of a window are called and which shortcut does the same: for the labels under the title bars
 * (modules/ii/barTips) and the header of Settings. The shortcuts are read from those in force, as in the guide book, when
 * somebody asks: refresh(), then `answered`. Buttons: minimize, maximize, restore, close.
 */
Singleton {
    id: root
    property var binds: []
    property var clients: []
    property var monitors: []
    property string bindsText: ""
    signal answered()

    // descriptions of the shortcuts, the first one that is set counts
    readonly property var does: ({
        minimize: ["Minimize window"],
        maximize: ["Window: Maximize", "Window: Snap Up"],
        restore: ["Window: Maximize", "Window: Snap Down"],
        close: ["Window: Close"]
    })
    readonly property var words: ({ "←": "Left", "→": "Right", "↑": "Up", "↓": "Down" })

    function name(button: string): string {
        switch (button) {
        case "minimize": return Translation.tr("Minimise");
        case "maximize": return Translation.tr("Maximise");
        case "restore": return Translation.tr("Restore");
        case "close": return Translation.tr("Close");
        }
        return "";
    }

    // "Super + Up", or "" when nothing is set. A shortcut acts on the window with the focus, and the pointer alone does not
    // give it: for another window, "" as well. address: of the window, without one the active window
    function keys(button: string, address = "", barHeight = 0): string {
        if (address !== "" && root.clients.find(c => c.address === address)?.focusHistoryID !== 0) return "";
        for (const what of root.does[button] ?? []) {
            if (what === "Window: Snap Up" && root.inCorner(address, barHeight)) continue;
            const caps = Guide.combos(root.binds, what)[0];
            if (caps) return caps.map(c => root.words[c] ?? c).join(" + ");
        }
        return "";
    }

    // Snap Up maximises a window, but takes one that is snapped to a half or a quarter to another zone. Every such zone
    // reaches into a corner of the free area; a window that lies there without being snapped gets no shortcut either.
    function inCorner(address: string, barHeight: real): bool {
        const w = root.clients.find(c => address !== "" ? c.address === address : c.focusHistoryID === 0);
        const m = w ? root.monitors.find(m => m.id === w.monitor) : null;
        if (!m) return false;
        const turned = m.transform % 2 === 1, r = m.reserved ?? [0, 0, 0, 0], near = 16;
        const right = m.x + (turned ? m.height : m.width) / m.scale - r[2], bottom = m.y + (turned ? m.width : m.height) / m.scale - r[3];
        return (w.at[0] - m.x - r[0] < near || right - w.at[0] - w.size[0] < near)
            && (w.at[1] - barHeight - m.y - r[1] < near || bottom - w.at[1] - w.size[1] < near);
    }

    function refresh() { reader.running = true; }

    Process {
        id: reader
        command: ["hyprctl", "-j", "--batch", "binds;clients;monitors"]
        stdout: StdioCollector { id: said }
        onExited: code => {
            const parts = code === 0 ? said.text.split("\n\n\n") : [];
            try {
                if (parts[0] !== root.bindsText) root.binds = JSON.parse(parts[0]);
                root.bindsText = parts[0];
                root.clients = JSON.parse(parts[1]);
                root.monitors = JSON.parse(parts[2]);
            } catch (e) { // no shortcut rather than a wrong one
                root.binds = [];
                root.bindsText = "";
            }
            root.answered();
        }
    }
}
