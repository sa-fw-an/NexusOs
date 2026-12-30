pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import qs.services
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

/**
 * Provides access to some Hyprland data not available in Quickshell.Hyprland.
 *
 * How it stays quick, see ~/.config/nexusos/CREDITS.md:
 *  - Event routing: each socket2 event marks only the data it can change dirty (clients, workspaces,
 *    monitors, layers). Routing table adapted from Caelestia services/Hypr.qml (GPL-3.0) and the fix
 *    proposed in end-4/dots-hyprland#3564.
 *  - Coalescing: one single-shot Timer (50 ms; 250 ms when only window titles changed) per burst.
 *  - Transport: one batched request on Hyprland's request socket ([[BATCH]]j/clients;j/monitors;...)
 *    instead of up to five `hyprctl` processes, as Mission Control does (qs -c mission).
 *    Falls back to `hyprctl` processes if the socket fails.
 *  - Unchanged replies are not re-assigned, so bindings over windowList/monitors don't re-run.
 *  - Per-workspace maps (clients, biggest window) are computed once per update.
 * Public API unchanged.
 */
Singleton {
    id: root
    property var windowList: []
    property var addresses: []
    property var windowByAddress: ({})
    property var workspaces: []
    property var workspaceIds: []
    property var workspaceById: ({})
    property var activeWorkspace: null
    property var monitors: []
    property var layers: ({})
    // Spotlight is its own qs process; its layer surface (namespace "spotlight") is how the shell knows it is up. It stays
    // mapped: on the background ("0") while it rests, above everything while it is shown. Hyprland does not tell when a surface
    // changes its layer: whoever needs to know asks with lookLayers() first.
    readonly property bool spotlightOpen: {
        const L = root.layers ?? {};
        for (const m in L) {
            const lv = L[m]?.levels ?? {};
            for (const k in lv) if (k !== "0" && (lv[k] ?? []).some(l => l?.namespace === "spotlight")) return true;
        }
        return false;
    }
    // precomputed per workspace id (one pass per clients update)
    property var clientsByWorkspace: ({})
    property var biggestWindowByWorkspace: ({})
    // some output is enabled with DPMS on. Hyprland sends no DPMS event, so Quickshell's
    // native monitor model is refreshed on lid switches and every 60 s (its own socket client: no process, no log line).
    readonly property bool screensOn: {
        const mons = Hyprland.monitors.values;
        if (mons.length === 0) return true;
        return mons.some(m => { const o = m.lastIpcObject; return !o || (!o.disabled && o.dpmsStatus !== false); });
    }

    // Names given to desktops in Mission Control (double click or F2). custom/desktops.lua keeps them in this file, because
    // Hyprland forgets the name of an empty desktop. A desktop that exists says its own name (a full screen space: its app).
    property var savedDeskNames: ({})
    readonly property var deskNames: {
        const n = Object.assign({}, root.savedDeskNames);
        for (const ws of root.workspaces)
            if (ws.id > 0) { if (ws.name && ws.name !== String(ws.id)) n[ws.id] = ws.name; }
        return n;
    }
    function deskName(id) { return root.deskNames[id] ?? Translation.tr("Desktop %1").arg(id); }
    // for tooltips, which grow with their text
    function shortDeskName(id) {
        const n = root.deskName(id);
        return n.length > 28 ? n.slice(0, 27).replace(/\s+$/, "") + "…" : n;
    }
    FileView {
        path: `${Quickshell.env("HOME")}/.config/nexusos/desktop-names`
        watchChanges: true
        printErrors: false
        onFileChanged: reload() // replaced, not rewritten: re-arm the watch
        onLoaded: {
            const n = {};
            for (const line of text().split("\n")) {
                const m = /^(\d+)\t(.+)$/.exec(line);
                if (m) n[m[1]] = m[2];
            }
            root.savedDeskNames = n;
        }
        onLoadFailed: root.savedDeskNames = ({})
    }

    // Convenience functions

    function hyprlandClientsForWorkspace(workspace) {
        return root.clientsByWorkspace[workspace] ?? [];
    }

    function biggestWindowForWorkspace(workspaceId) {
        return root.biggestWindowByWorkspace[workspaceId] ?? null;
    }

    // Requests (public; each one is coalesced into the next batched socket query)

    function updateAll() {
        root.markDirty({ clients: true, monitors: true, workspaces: true, layers: true }, 0);
    }

    function lookLayers() { root.markDirty({ layers: true }, 0); }

    Component.onCompleted: {
        updateAll();
    }

    // ---- routing ---------------------------------------------------------------------------------
    property var dirty: ({})
    property bool titleOnly: true
    function markDirty(parts, kind) { // kind: 0 = normal, 1 = title change (can wait longer)
        const d = root.dirty;
        for (const k in parts) d[k] = true;
        if (kind !== 1) root.titleOnly = false;
        if (!flushTimer.running) {
            // a title that changes all the time (a terminal at work) is not worth four questions a second to a dark screen
            flushTimer.interval = root.titleOnly ? (root.screensOn ? 250 : 10000) : 50;
            flushTimer.start();
        } else if (kind !== 1 && flushTimer.interval > 50) {
            flushTimer.interval = 50;
            flushTimer.restart();
        }
    }

    onScreensOnChanged: if (root.screensOn && flushTimer.running) { flushTimer.interval = 50; flushTimer.restart(); }

    function route(n, data) {
        if (n.endsWith("v2")) n = n.slice(0, -2);
        switch (n) {
        // noise: nothing we expose changes (custom = Mission Control gesture stream)
        case "screencast": case "custom": case "nexusbarhover": case "activelayout": case "submap": case "bell":
        case "ignoregrouplock": case "lockgroups":
            return;
        case "openlayer": case "closelayer":
            root.markDirty({ layers: true }, 0); return;
        case "snapdrag": // NexusOS snapdrag plugin: dozens of events a second while dragging; only the end matters
            if (String(data).startsWith("end")) root.markDirty({ clients: true }, 0);
            return;
        case "windowtitle":
            root.markDirty({ clients: true }, 1); return;
        case "activewindow": // none: a surface has taken the keyboard, perhaps Spotlight
            root.markDirty(/^,?$/.test(data) ? { clients: true, layers: true } : { clients: true }, 0); return;
        case "changefloatingmode": case "pin": case "minimized": case "minimize":
        case "urgent": case "togglegroup": case "moveintogroup": case "moveoutofgroup":
            root.markDirty({ clients: true }, 0); return;
        case "openwindow": case "closewindow": case "movewindow": case "fullscreen":
            root.markDirty({ clients: true, workspaces: true }, 0); return;
        case "workspace": case "focusedmon": case "activespecial": case "createworkspace":
            root.markDirty({ workspaces: true, monitors: true }, 0); return;
        case "destroyworkspace": case "moveworkspace": case "renameworkspace":
            root.markDirty({ clients: true, workspaces: true, monitors: true }, 0); return;
        case "monitoradded": case "monitorremoved": case "configreloaded":
            root.markDirty({ clients: true, workspaces: true, monitors: true, layers: true }, 0); return;
        default: // unknown event: refresh everything except the layers
            root.markDirty({ clients: true, workspaces: true, monitors: true }, 0);
        }
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            root.route(event.name, event.data);
            if (!root.screensOn && ["openlayer", "activewindowv2", "openwindow", "workspacev2", "focusedmonv2"].includes(event.name)) root.lookAgain();
            // openwindow carries the desktop's number, but Quickshell looks desktops up by name: on a named one it logs
            // "not previously tracked" and leaves the window without a desktop (full screen checks miss it). Ask again.
            if (event.name === "openwindow" && root.deskNames[String(event.data).split(",")[1]])
                Hyprland.refreshToplevels();
        }
    }

    // DPMS has no event: keep the native monitors' lastIpcObject (dpmsStatus) fresh for screensOn.
    // lid switches (the DPMS source unless Settings > Power sets a screen-off time) rewrite
    // nexus-displays-status.json (hypr displays.lua NXD.status): refresh right then; the poll is only a safety net,
    // every 60 s instead of 15 s (all night with the lid closed). Widgets / services resume at once on lid open.
    Timer {
        interval: 60000
        repeat: true
        running: true
        onTriggered: Hyprland.refreshMonitors()
    }
    FileView {
        path: `${Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"}/nexus-displays-status.json`
        watchChanges: true
        printErrors: false
        onFileChanged: { lidLook.step = 0; lidLook.restart(); }
    }
    // somebody opened the Dashboard, so the screen is on: do not wait up to a minute to find out (CPU and memory showed "--")
    // Any sign of life while the screens count as off asks as well, at most once a second.
    function lookAgain() {
        if (root.screensOn || lookPause.running) return;
        lookPause.start();
        Hyprland.refreshMonitors();
    }
    Timer { id: lookPause; interval: 1000 }
    // Hyprland switches the screen on by itself when the mouse moves or a key is pressed, and tells nobody.
    // It exists only while the screens count as off; the compositor waits, not this process.
    IdleMonitor {
        enabled: !root.screensOn
        timeout: 0.2
        respectInhibitors: false
        onIsIdleChanged: if (!isIdle && !root.screensOn) { lidLook.step = 0; lidLook.restart(); }
    }

    // displays.lua turns DPMS on 250 ms after the write: look right after that, so values are fresh within a second of
    // a wake, and twice more for a slow panel
    Timer {
        id: lidLook
        property int step: 0
        interval: [330, 500, 1700][step] ?? 330
        onTriggered: {
            Hyprland.refreshMonitors();
            if (step < 2) { step++; restart(); }
        }
    }

    Timer {
        id: flushTimer
        interval: 50
        onTriggered: root.flushNow()
    }

    function flushNow() {
        if (fetch.busy || root.fallbackBusy()) { // one query at a time; the rest waits for it
            flushTimer.interval = 50;
            flushTimer.start();
            return;
        }
        const d = root.dirty;
        root.dirty = ({});
        root.titleOnly = true;
        const parts = [];
        if (d.clients) parts.push("clients");
        if (d.monitors || d.workspaces) parts.push("monitors");
        if (d.workspaces) { parts.push("workspaces"); parts.push("activeworkspace"); }
        if (d.layers) parts.push("layers");
        if (parts.length === 0) return;
        if (root.useSocket) fetch.request(parts);
        else root.fallbackRequest(parts);
    }

    // ---- ingest (shared by the socket and the fallback processes) -------------------------------
    property var lastText: ({})
    function changed(part, text) {
        if (root.lastText[part] === text) return false;
        root.lastText[part] = text;
        return true;
    }

    function ingest(part, text) {
        if (!root.changed(part, text)) return;
        let v;
        try {
            v = JSON.parse(text);
        } catch (e) {
            root.lastText[part] = undefined;
            console.warn("[HyprlandData] bad", part, "reply:", String(text).slice(0, 80));
            return;
        }
        // valid JSON of the wrong shape (an error object, "ok") keeps the last good value too
        if (["clients", "monitors", "workspaces", "layers"].includes(part) && (v === null || typeof v !== "object")) {
            root.lastText[part] = undefined;
            console.warn("[HyprlandData] unexpected", part, "reply:", String(text).slice(0, 80));
            return;
        }
        if ((part === "clients" || part === "monitors" || part === "workspaces") && !Array.isArray(v)) {
            root.lastText[part] = undefined;
            console.warn("[HyprlandData] unexpected", part, "reply:", String(text).slice(0, 80));
            return;
        }
        if (part === "clients") root.setClients(v);
        else if (part === "monitors") root.monitors = v;
        else if (part === "workspaces") root.setWorkspaces(v);
        else if (part === "activeworkspace") root.activeWorkspace = v;
        else if (part === "layers") root.layers = v;
    }

    function setClients(list) {
        const byAddr = {};
        const byWs = {};
        const biggest = {};
        const area = w => (w?.size?.[0] ?? 0) * (w?.size?.[1] ?? 0);
        for (let i = 0; i < list.length; ++i) {
            const win = list[i];
            byAddr[win.address] = win;
            const id = win.workspace?.id;
            (byWs[id] = byWs[id] ?? []).push(win);
            if (area(win) > (biggest[id] ? area(biggest[id]) : 0)) biggest[id] = win;
        }
        root.windowList = list;
        root.windowByAddress = byAddr;
        root.addresses = list.map(win => win.address);
        root.clientsByWorkspace = byWs;
        root.biggestWindowByWorkspace = biggest;
    }

    function setWorkspaces(raw) {
        // Filter out invalid workspace ids (e.g. lock-screen temp workspace 2147483647 - N)
        root.workspaces = raw.filter(ws => ws.id >= 1 && ws.id <= 100);
        let tempWorkspaceById = {};
        for (var i = 0; i < root.workspaces.length; ++i) {
            var ws = root.workspaces[i];
            tempWorkspaceById[ws.id] = ws;
        }
        root.workspaceById = tempWorkspaceById;
        root.workspaceIds = root.workspaces.map(ws => ws.id);
    }

    // ---- transport: Hyprland request socket -----------------------------------------------------
    readonly property string socketPath: {
        const rt = Quickshell.env("XDG_RUNTIME_DIR");
        const sig = Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE");
        return rt && sig ? `${rt}/hypr/${sig}/.socket.sock` : "";
    }
    property bool useSocket: root.socketPath !== ""
    property int socketFailures: 0

    Socket {
        id: fetch
        path: root.socketPath
        property bool busy: false
        property var parts: []
        property string buf: ""
        function request(p) {
            parts = p;
            buf = "";
            busy = true;
            stuck.restart();
            connected = true;
        }
        onConnectedChanged: {
            if (connected) {
                fetch.write("[[BATCH]]" + fetch.parts.map(p => "j/" + p).join(";"));
                fetch.flush();
            } else if (busy) {
                busy = false;
                stuck.stop();
                const replies = buf.split("\n\n\n");
                if (replies.length !== parts.length) {
                    root.socketFailed(`${replies.length} replies for ${parts.length} requests`, parts);
                    return;
                }
                root.socketFailures = 0;
                for (let i = 0; i < parts.length; i++) root.ingest(parts[i], replies[i]);
                if (Object.keys(root.dirty).length > 0 && !flushTimer.running) flushTimer.start();
            }
        }
        parser: SplitParser {
            splitMarker: ""
            onRead: data => fetch.buf += data
        }
        onError: e => {
            if (e === 1) return; // PeerClosed = normal end of the reply
            if (fetch.busy) {
                fetch.busy = false;
                stuck.stop();
                root.socketFailed(`socket error ${e}`, fetch.parts);
            }
        }
    }
    Timer { // a reply that never completes must not block updates forever
        id: stuck
        interval: 2000
        onTriggered: if (fetch.busy) {
            fetch.busy = false;
            fetch.connected = false;
            root.socketFailed("timeout", fetch.parts);
        }
    }
    Timer { // three failures in a row can be one busy moment: not a reason to start five programs per change for the rest of the session
        running: !root.useSocket && root.socketPath !== ""
        interval: 300000
        onTriggered: { root.socketFailures = 2; root.useSocket = true; }
    }
    function socketFailed(why, parts) {
        root.socketFailures++;
        console.warn("[HyprlandData] socket query failed:", why, `(${root.socketFailures})`);
        if (root.socketFailures >= 3) {
            console.warn("[HyprlandData] using hyprctl processes for five minutes");
            root.useSocket = false;
        }
        root.fallbackRequest(parts);
    }

    // ---- fallback: the original hyprctl processes -----------------------------------------------
    function fallbackBusy() {
        return getClients.running || getMonitors.running || getLayers.running || getWorkspaces.running || getActiveWorkspace.running;
    }
    function fallbackRequest(parts) {
        for (const p of parts) {
            if (p === "clients") getClients.running = true;
            else if (p === "monitors") getMonitors.running = true;
            else if (p === "workspaces") getWorkspaces.running = true;
            else if (p === "activeworkspace") getActiveWorkspace.running = true;
            else if (p === "layers") getLayers.running = true;
        }
    }

    Process {
        id: getClients
        command: ["timeout", "5", "hyprctl", "clients", "-j"]
        stdout: StdioCollector {
            id: clientsCollector
            onStreamFinished: root.ingest("clients", clientsCollector.text)
        }
    }

    Process {
        id: getMonitors
        command: ["timeout", "5", "hyprctl", "monitors", "-j"]
        stdout: StdioCollector {
            id: monitorsCollector
            onStreamFinished: root.ingest("monitors", monitorsCollector.text)
        }
    }

    Process {
        id: getLayers
        command: ["timeout", "5", "hyprctl", "layers", "-j"]
        stdout: StdioCollector {
            id: layersCollector
            onStreamFinished: root.ingest("layers", layersCollector.text)
        }
    }

    Process {
        id: getWorkspaces
        command: ["timeout", "5", "hyprctl", "workspaces", "-j"]
        stdout: StdioCollector {
            id: workspacesCollector
            onStreamFinished: root.ingest("workspaces", workspacesCollector.text)
        }
    }

    Process {
        id: getActiveWorkspace
        command: ["timeout", "5", "hyprctl", "activeworkspace", "-j"]
        stdout: StdioCollector {
            id: activeWorkspaceCollector
            onStreamFinished: root.ingest("activeworkspace", activeWorkspaceCollector.text)
        }
    }
}
