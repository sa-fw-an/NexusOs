pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import qs.modules.common
import qs.services.island

/**
 * Does a program get the picture of the screen right now?
 * After DankMaterialShell PrivacyService.qml (MIT, Avenge Media LLC); holding messages meanwhile: KDE Plasma "Do not
 * disturb while screen sharing", the sign with Stop in the bar: GNOME Shell remoteAccess.js.
 *
 * Counted is only what goes through the desktop portal (calls in a browser, OBS): xdg-desktop-portal-hyprland makes one
 * PipeWire source named "xdg-desktop-portal-hyprland" for each. Our recorder (wf-recorder), screenshots and our remote desktop take the
 * picture from Hyprland directly and make no such source. The source goes away with the program, also when it crashes.
 */
Singleton {
    id: root

    readonly property var links: Pipewire.linkGroups.values.filter(g => g?.source?.name === "xdg-desktop-portal-hyprland")
    readonly property bool active: (root.links?.length ?? 0) > 0
    readonly property var apps: [...new Set((root.links ?? []).map(g => root.appOf(g.target)))]
    function appOf(node) {
        const p = node?.properties ?? {};
        const id = p["application.name"] || node?.name || "";
        return DesktopEntries.heuristicLookup(id)?.name || id;
    }
    PwObjectTracker { objects: (root.links ?? []).map(g => g.target) }

    // A reload in the middle of a call: PipeWire answers a moment later, until then what was true before stays true.
    // The same second bridges a change of the picture's size, when the source is let go and taken again.
    property bool shown: false
    PersistentProperties {
        id: kept
        reloadableId: "screenShare"
        property bool shown: false
        onLoaded: { root.shown = kept.shown || root.active; settle.restart(); }
    }
    onActiveChanged: if (root.active) root.shown = true; else settle.restart()
    onShownChanged: kept.shown = root.shown
    Timer { id: settle; interval: 1500; onTriggered: root.shown = root.active }

    readonly property bool hold: root.shown && (Config.options?.notifications?.holdWhileSharing ?? true)

    readonly property string line: {
        const names = (root.apps ?? []).filter(a => a !== "");
        if (names.length === 0) return Translation.tr("A program is sharing your screen");
        if (names.length === 1) return Translation.tr("%1 is sharing your screen").arg(names[0]);
        return Translation.tr("%1 are sharing your screen").arg(names.join(", "));
    }
    function say(title, subtitle, action) {
        if (Config.options.bar.vertical) { DynamicIsland.card(title, subtitle, "video-display-symbolic", action, true); return; }
        // 90: shown over a running media capsule too, it answers a click
        DynamicIsland.post({ kind: "screen-share", priority: 90, duration: 6000, accent: "error", icon: "screen_share", title: title, subtitle: subtitle, wide: true, action: action });
    }
    function ask() {
        root.say(root.line, root.hold ? Translation.tr("Messages wait in the list meanwhile") : "",
            { label: Translation.tr("Stop"), cmd: ["qs", "-c", "nexus", "ipc", "call", "screenShare", "stop"] });
    }
    // Takes the picture away at its source, so the program cannot go on; then looks whether it is really gone.
    function stop() {
        const ids = [...new Set(root.links.map(g => g.source.id))];
        if (ids.length === 0) { root.say(Translation.tr("The screen is not shared any more"), "", null); return; }
        Quickshell.execDetached(["sh", "-c", 'for i; do pw-cli destroy "$i"; done', "sh", ...ids.map(String)]);
        stopped.restart();
    }
    Timer {
        id: stopped
        interval: 2500
        onTriggered: root.active ? root.say(Translation.tr("The screen is still shared"), Translation.tr("Please stop it in the program itself"), null)
                                 : root.say(Translation.tr("Your screen is no longer sent"), Translation.tr("Also end it in the program: its last picture stays"), null) // browsers do not notice (tried: Chromium)
    }

    // for tests: qs -c nexus ipc call screenShare state
    IpcHandler {
        target: "screenShare"
        function stop(): void { root.stop(); }
        function ask(): void { root.ask(); }
        function state(): string { return JSON.stringify({ active: root.active, shown: root.shown, hold: root.hold, apps: root.apps }); }
    }
}
