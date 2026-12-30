pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.services
import qs.modules.common

/**
 * The Dashboard's quick toggles: every tile there is, and the user's own choice and order (dashboard.tiles in
 * config.json). Idea: DMS (MIT) Modules/ControlCenter/Components/CcTileGrid.qml; a plain saved list instead of its
 * drag grid. Power mode is not offered (its segments are right below the tiles), nor toggles that can't work here
 * (Cloudflare WARP and EasyEffects are programs that NexusOS does not install; Anti-flashbang needs Hyprland's config auto-reload).
 */
Singleton {
    id: root
    readonly property var all: [
        { id: "wifi", icon: "wifi", name: "Wi-Fi" },
        { id: "bluetooth", icon: "bluetooth", name: "Bluetooth" },
        { id: "night", icon: "nightlight", name: Translation.tr("Night light") },
        { id: "awake", icon: "coffee", name: Translation.tr("Awake") },
        { id: "dark", icon: "contrast", name: Translation.tr("Dark mode") },
        { id: "dnd", icon: "notifications_off", name: Translation.tr("Do not disturb") },
        { id: "sound", icon: "volume_up", name: Translation.tr("Sound") },
        { id: "mic", icon: "mic", name: Translation.tr("Microphone") },
        { id: "game", icon: "gamepad", name: Translation.tr("Game mode") },
        { id: "project", icon: "screen_share", name: Translation.tr("Project") },
        { id: "snip", icon: "screenshot_region", name: Translation.tr("Screen snip") },
        { id: "picker", icon: "colorize", name: Translation.tr("Colour picker") },
        { id: "music", icon: "music_note", name: Translation.tr("Identify music") },
        { id: "keyboard", icon: "keyboard", name: Translation.tr("On-screen keyboard") }
    ]
    readonly property var defaults: ["wifi", "bluetooth", "night", "awake", "dark", "snip"]
    // unknown or repeated names in a hand-edited config are skipped, not shown as empty tiles
    readonly property var ids: [...new Set(Config.options.dashboard.tiles)].filter(id => root.all.some(t => t.id === id))
    readonly property var hiddenIds: root.all.map(t => t.id).filter(id => !root.ids.includes(id))
    function info(id) { return root.all.find(t => t.id === id) ?? null; }
    function save(list) { Config.options.dashboard.tiles = list; }
    function setShown(id, on) {
        const l = root.ids.filter(x => x !== id);
        root.save(on ? l.concat([id]) : l);
    }
    function move(id, step) {
        const l = root.ids.slice(), i = l.indexOf(id), j = i + step;
        if (i < 0 || j < 0 || j >= l.length) return;
        l.splice(i, 1);
        l.splice(j, 0, id);
        root.save(l);
    }
}
