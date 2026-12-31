//@ pragma UseQApplication
//@ pragma Env QT_LOGGING_RULES=quickshell.io.socket.warning=false
// Mission Control for Hyprland (macOS-style), Quickshell config "mission".
// Run:     qs -c mission
// Toggle:  qs -c mission ipc call mission toggle
//          or hyprctl dispatch 'hl.dsp.event("mc:toggle")'   (instant, what the binds use)
// Gesture: Hyprland Lua gesture callbacks emit custom events on socket2:
//          mc:begin, mc:update:<accumulated dy>, mc:end:<cancelled>
//          mc:down, mc:desktop   (a swipe down began / went far enough to show the desktop)
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Widgets
import qs.snap
import qs.wall
import qs.themeicons

ShellRoot {
    // for the update runner: Quickshell follows its QML files, but a changed .js file goes unnoticed
    IpcHandler {
        target: "shell"
        function reload(): void { Quickshell.reload(false); }
    }
    id: root
    // Snap runs in this process
    SnapOverlay {}

    // ---------------- tunables ----------------
    readonly property real gestureDistance: 240   // way of the fingers for a full open/close, in tenths of a millimetre
    property int  barH: 0          // hyprbars bar_height (0 when the plugin isn't loaded)
    property real winRadius: 10    // decoration.rounding
    readonly property real maxScale: 0.82         // windows never grow, and shrink a bit like macOS
    readonly property int  stripH: 150            // desktops strip height
    readonly property int  sidePad: 56
    readonly property int  gap: 34
    readonly property int  labelH: 30

    // ---------------- state ----------------
    property bool shown: false        // layer surface mapped
    property bool ready: false        // data fetched + first captures in
    // the first frames of an opening build the cards and the blurred backdrop, which costs 40-80 ms. They are drawn
    // almost transparent, over the untouched desktop, and the motion starts when they are done
    // (GNOME overview prepares, then animates). So the clock and the dock never vanish before anything moves.
    // The windows of this desktop have their live picture by then, too: the one kept from last time is small and old, and
    // text in it would flicker.
    property bool warmed: false
    property int awaited: 0           // windows of this desktop without a live picture yet
    FrameAnimation {
        property int n: 0
        running: root.ready && !root.warmed
        onRunningChanged: n = 0
        onTriggered: if (++n >= (root.tracking ? 2 : 3) && root.awaited === 0) root.warmed = true   // fingers are already moving: one frame less
    }
    Timer { interval: 150; running: root.ready && !root.warmed; onTriggered: root.warmed = true }   // no frame ticks (panel off), or a picture that does not come
    // The first opening of a session compiled the shaders and loaded the pictures, a quarter of a second. They are drawn
    // once after the start instead: on the background layer, under the wallpaper, where nothing of it can be seen.
    property bool rehearsal: false
    Timer { interval: 1500; running: true; onTriggered: { root.rehearsal = !root.shown; rehearsed.start(); } }
    Timer { id: rehearsed; interval: 700; onTriggered: root.rehearsal = false }
    property real p: 0                // 0 = windows at real place, 1 = spread
    property real vel: 0
    property real target: 0
    property bool springing: false
    property bool tracking: false
    property bool fading: false       // desktop click: fade instead of reverse fly
    property real fadeOpacity: 1
    property string trackMode: ""     // "open" | "close"
    property real trackBaseP: 0
    property var  trackSamples: []
    property string clickedAddr: ""
    property string dragAddr: ""
    property int   dropTarget: -1     // workspace id under drag, 0 = "+"
    property string dropScreen: ""    // other screen's tile under drag (monitor name)
    signal giveUp()                  // Esc or a right click while something is held: it glides home, nothing is moved
    readonly property bool holding: dragAddr !== "" || deskDrag >= 0
    property int   deskDrag: -1       // desktop being dragged in the strip (reorder = swap contents)
    property int   deskDropTarget: -1
    property int   pulseWs: -1        // desktop that just received a window (keyboard move): brief highlight
    property string pulseScreen: ""   // screen tile that just received a window
    property var   wsMon: ({})        // workspace id -> monitor name
    property var   monsById: ({})
    property var   otherScreens: []   // the other (enabled, non-mirror) monitors, left to right: "Screens" drop targets
    property var   lastDrop: null     // last drop request (IPC state / tests)
    // a card flies into the tile it was dropped on (WindowCard / MinCard listen); x, y = tile centre in content
    signal flyRequest(string addr, real x, real y)
    property bool  allScreens: false  // show every output's desktops / windows (persisted)
    // staggered entrance: item i of n starts a little later and catches up by p = 1 (continuous, also while
    // a gesture is tracking); overshoot past 1 passes through unchanged
    function stag(p, i, n) {
        if (p >= 1 || n <= 1) return p;
        const maxD = Math.min(0.16, 0.035 * (n - 1));
        const d = maxD * i / (n - 1);
        return Math.max(0, Math.min(1, (p - d) / (1 - maxD)));
    }
    function monOf(wsId) { const name = wsMon[wsId]; for (const k in monsById) if (monsById[k].name === name) return monsById[k]; return mon; }
    FileView {
        id: prefsFile
        path: Quickshell.env("HOME") + "/.local/state/mission/prefs.json"
        printErrors: false
        onLoaded: { try { root.allScreens = !!JSON.parse(text()).allScreens; } catch (e) {} }
    }
    function setAllScreens(v) {
        allScreens = v;
        Quickshell.execDetached(["mkdir", "-p", Quickshell.env("HOME") + "/.local/state/mission"]);
        prefsFile.setText(JSON.stringify({ allScreens: v }));
        kbdSel = "";
        refetch.restart();
    }

    property var clients: []
    property var allClients: []
    property var workspaces: []
    property var mon: null
    property int activeWs: 1
    property var allWsIds: []         // every normal workspace id (all monitors), for picking free ids
    property var wsNames: ({})        // id -> name for renamed workspaces (fullscreen spaces are named after their app)
    property var grid: ({})
    property var byAddr: ({})
    property var minimized: []        // clients in special:minimized
    property var minGrid: ({})
    readonly property int minRowH: 150
    property bool appOnly: false      // App windows: only those of the app in front (macOS App Exposé)
    property string mode: "mc"        // "mc" = Mission Control, "switch" = ALT+Tab switcher
    property var mru: []              // switch mode: addresses, most recent first
    property string selAddr: ""
    property string pendingSwitch: "" // "commit" / "cancel" that arrived before the data
    property bool haveData: false
    property string restoreAddr: ""
    // hyprbars decorates every window except these (custom/termbar.lua no_bar rule)
    // fallback only: the real list is read from termbar.lua (noBarRules below)
    property var noBarClass: /^(xdg-desktop-portal-gtk|org\.freedesktop\.impl\.portal\.desktop\.kde|polkit-kde-authentication-agent-1|hyprpolkitagent|gcr-prompter|pinentry-.*|hyprland-share-picker|xdg-desktop-portal-hyprland|org\.kde\.polkit-kde-authentication-agent-1|polkit-gnome-authentication-agent-1|lxqt-policykit-agent|nm-openconnect-auth-dialog|steam|steamwebhelper|nexus-pick-image)$/
    function noBarTitle(c) { return /^Picture[- ]in[- ][Pp]icture$/.test(c.title ?? "") || (c.class === "org.quickshell" && c.title === "Settings"); }
    // no redundant information: the card label names the app; the window title is only added
    // when no title bar already shows it, and never repeats the app name.
    function appNameFor(c) {
        const cls = c?.class ?? "";
        if (cls === "org.quickshell") return "NexusOS";
        return DesktopEntries.heuristicLookup(cls)?.name || cls;
    }
    function labelFor(c, titleShown) {
        const app = appNameFor(c), t = c?.title ?? "";
        if (titleShown || !t || t === app) return app;
        if (t.toLowerCase().includes(app.toLowerCase())) return t;
        return app + "  —  " + t;
    }
    // One source for "which windows have no hyprbars bar": the hyprbars:no_bar window rules in
    // ~/.config/hypr/custom/termbar.lua, read and parsed here (noBarClass / noBarTitle above are only the
    // fallback when that file can't be read). The fullscreen rule is c.fullscreen.
    property var noBarRules: []       // [{ cls: RegExp | null, title: RegExp | null }]
    function parseNoBar(txt) {
        const out = [];
        const re = /hl\.window_rule\(\{[^\n]*?match\s*=\s*\{([^}]*)\}[^\n]*?\["hyprbars:no_bar"\]\s*=\s*true/g;
        const field = (body, k) => { const m = body.match(new RegExp(k + '\\s*=\\s*"((?:[^"\\\\]|\\\\.)*)"')); return m ? m[1].replace(/\\\\/g, "\\") : null; };
        let m;
        while ((m = re.exec(txt)) !== null) {
            const cls = field(m[1], "class"), title = field(m[1], "title");
            if (cls === null && title === null) continue;
            try { out.push({ cls: cls !== null ? new RegExp(cls) : null, title: title !== null ? new RegExp(title) : null }); } catch (e) {}
        }
        return out;
    }
    FileView {
        path: Quickshell.env("HOME") + "/.config/hypr/custom/termbar.lua"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.noBarRules = root.parseNoBar(text())
        onLoadFailed: root.noBarRules = []
    }
    function noBar(c) {
        // tags set by termbar.lua (apps that draw their own header); hyprctl marks rule-set tags with a "*"
        if ((c.tags ?? []).some(t => /^nx-(csd|nobar)\*?$/.test(t))) return true;
        if (!noBarRules.length) return noBarClass.test(c.class ?? "") || noBarTitle(c);
        return noBarRules.some(r => (!r.cls || r.cls.test(c.class ?? "")) && (!r.title || r.title.test(c.title ?? "")));
    }
    function hasBarFor(c) { return barH > 0 && !(c.fullscreen & 2) && !noBar(c); }
    property real t0: 0
    property int frames: 0
    property real springT0: 0
    readonly property bool debug: Quickshell.env("MISSION_DEBUG") === "1"

    // ---------------- colors / wallpaper (inotify only, no polling) ----------------
    // every colour is a palette role from colors.json (loaded synchronously); Qt's system palette is only the fallback
    property var mcol: ({})
    SystemPalette { id: sysPal }
    function c(name, fb) { return mcol[name] ?? fb; }
    readonly property color colPrimary: c("primary", sysPal.highlight)
    readonly property color colOnPrimary: c("on_primary", sysPal.highlightedText)
    readonly property color colPrimaryContainer: c("primary_container", sysPal.highlight)
    readonly property color colOnPrimaryContainer: c("on_primary_container", sysPal.highlightedText)
    readonly property color colSurface: c("surface_container", sysPal.window)
    readonly property color colSurfaceHigh: c("surface_container_high", sysPal.window)
    readonly property color colOnSurface: c("on_surface", sysPal.windowText)
    readonly property color colShadow: c("shadow", sysPal.shadow)
    // fake title bar = the real hyprbars colours (hypr colors.lua NEXUS_BAR: bar = surface, text = icon = on_surface)
    readonly property color colBar: c("surface", sysPal.window)
    readonly property color colBarText: c("on_surface", sysPal.windowText)
    readonly property color colBarIcon: c("on_surface", sysPal.windowText)
    readonly property color colCardBg: c("surface_container_low", sysPal.base)
    readonly property color colError: c("error", sysPal.highlight)
    readonly property color colOnError: c("on_error", sysPal.highlightedText)
    property string swwwWall: ""
    property bool hasSwww: false      // swww sessions only (checked once at startup)
    readonly property string wallpaper: swwwWall || nexusWall

    FileView {
        id: colorsFile
        path: Quickshell.env("HOME") + "/.local/state/quickshell/user/generated/colors.json"
        blockLoading: true
        watchChanges: true
        onFileChanged: reload()
        // "null" (valid JSON) made every c(name) lookup throw
        onLoaded: { try { const v = JSON.parse(text()); root.mcol = v && typeof v === "object" ? v : {}; } catch (e) {} }
    }
    function fileUrl(p) { return "file://" + p.split("/").map(encodeURIComponent).join("/"); } // "#", "?" and "%" are part of a name
    // shell config with the wallpaper path
    function wallFrom(txt) {
        try {
            const d = JSON.parse(txt);
            const w = d?.background?.wallpaperPath ?? "";
            if (w && !/\.(mp4|webm|mkv|avi|mov|gif)$/i.test(w)) return fileUrl(w);
            if (d?.background?.thumbnailPath) return fileUrl(d.background.thumbnailPath);
        } catch (e) { return nexusWall; }      // half written: the one from before
        return "";
    }
    property string nexusWall: ""
    // the shell's background zooms/offsets the wallpaper (background.parallax); match it exactly,
    // otherwise the wallpaper visibly jumps in scale when the overlay maps/unmaps
    property real parallaxZoom: 1
    property bool parallaxWs: false
    property bool parallaxVertical: false
    property int wsChunk: 10
    property bool switchHere: false   // config windows.switcherCurrentDesktop: Alt+Tab lists the windows of this desktop only
    function parallaxFrom(txt) {
        try {
            const d = JSON.parse(txt);
            const px = d?.background?.parallax ?? {};
            parallaxZoom = px.workspaceZoom ?? 1;
            parallaxWs = px.enableWorkspace ?? false;
            parallaxVertical = px.vertical ?? false;
            wsChunk = d?.bar?.workspaces?.shown ?? 10;
            switchHere = d?.windows?.switcherCurrentDesktop ?? false;
        } catch (e) {}
    }
    FileView {
        path: Quickshell.env("HOME") + "/.config/nexusos/config.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: { root.nexusWall = root.wallFrom(text()); root.parallaxFrom(text()); }
        onLoadFailed: root.nexusWall = ""
    }

    // ---------------- data ----------------
    // One batched request on Hyprland's socket: ~2ms, no process spawn (forking qs costs 50-250ms)
    Socket {
        id: fetch
        path: Quickshell.env("XDG_RUNTIME_DIR") + "/hypr/" + Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") + "/.socket.sock"
        property bool running: false
        property string buf: ""
        onRunningChanged: if (running) { buf = ""; connected = true; }
        onConnectedChanged: {
            if (connected) {
                write("[[BATCH]]j/clients;j/workspaces;j/monitors;j/getoption plugin:hyprbars:bar_height;j/getoption decoration:rounding");
                flush();
            } else if (running) {
                running = false;
                root.ingest(buf.split("\n\n\n").join("@@@"));
            }
        }
        parser: SplitParser {
            splitMarker: ""
            onRead: data => fetch.buf += data
        }
        onError: e => { if (e !== 1 /* PeerClosed = normal end of reply */) { console.warn("mission: hyprland socket error", e); running = false; } }
    }
    // JaKooLit-style sessions: wallpaper comes from swww. `swww query` is slow (~0.5s), so never on the open path.
    Process {
        id: swwwQuery
        command: ["sh", "-c", "command -v swww >/dev/null && echo HAS_SWWW && timeout 2 swww query 2>/dev/null | head -1"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                root.hasSwww = text.includes("HAS_SWWW");
                const sw = text.match(/image: (.*\S)/);
                root.swwwWall = sw ? root.fileUrl(sw[1]) : "";
            }
        }
    }
    Timer { id: refetch; interval: 60; onTriggered: if (root.shown) fetch.running = true }
    // the list of windows did not come: without this the unseen layer would keep the keyboard and the pointer
    Timer { interval: 1500; running: root.shown && !root.ready; onTriggered: { console.warn("mission: no answer from Hyprland"); fetch.running = false; fetch.connected = false; root.finish(); } }

    function deskOf(ws) { const n = /^nx-desktop-(\d+)/.exec(ws?.name ?? ""); return n ? parseInt(n[1]) : (ws?.id ?? -1); }
    function ingest(txt) {
        if (!shown) return;         // closed before the answer came: nothing is built or held for nobody
        let parts = txt.split("@@@");
        if (parts.length < 3) return;
        let cl, ws, mons;
        try { cl = JSON.parse(parts[0]); ws = JSON.parse(parts[1]); mons = JSON.parse(parts[2]); } catch (e) { return; }
        try { root.barH = JSON.parse(parts[3]).int ?? 0; } catch (e) { root.barH = 0; }
        try { root.winRadius = JSON.parse(parts[4]).int ?? 10; } catch (e) {}
        // outputs whose panel is off (DPMS): see the overlay windows' `visible` below
        root.offScreens = mons.filter(x => x.dpmsStatus === false).map(x => x.name);
        for (const x of mons) {
            x.activeWorkspace.id = root.deskOf(x.activeWorkspace);     // "show desktop" is on: the desktop behind it
            if (x.transform % 2) [x.width, x.height] = [x.height, x.width];     // hyprctl reports a rotated screen unrotated
        }
        const m = mons.find(x => x.name === root.primaryName) ?? mons.find(x => x.focused) ?? mons[0];
        if (!m) return;             // the only screen is just being changed
        root.mon = m;
        root.activeWs = m.activeWorkspace.id;
        root.allClients = cl.filter(x => x.mapped && !x.hidden && x.workspace.id > 0);
        const mini = cl.filter(x => x.mapped && x.workspace.name === "special:minimized");
        mini.sort((a, b) => a.focusHistoryID - b.focusHistoryID);
        root.minimized = mini;
        const ba = {};
        for (const x of root.allClients) ba[x.address] = x;
        for (const x of mini) ba[x.address] = x;
        // cards still flying into a tile stay in the model (with their last data) until they land
        for (const a in root.flyHold) if (!ba[a]) ba[a] = root.flyHold[a];
        root.byAddr = ba;
        if (root.kbdSel && !ba[root.kbdSel]) root.kbdSel = "";     // it closed: Enter must not go to nothing
        // thumbnails of closed windows go; finish() keeps at most 12
        root.dropThumbs(Object.keys(root.thumbs).filter(a => !ba[a]));
        root.allWsIds = ws.filter(x => x.id > 0).map(x => x.id);
        const names = {};
        for (const x of ws) if (x.id > 0 && x.name !== String(x.id)) names[x.id] = x.name;
        root.wsNames = names;
        const actOf = {}, mb = {};
        for (const mm of mons) { actOf[mm.id] = mm.activeWorkspace.id; mb[mm.id] = mm; }
        root.monsById = mb;
        const wm = {};
        for (const x of ws) if (x.id > 0) wm[x.id] = x.monitor;
        root.wsMon = wm;
        root.otherScreens = mons.filter(x => x.id !== m.id && !x.disabled && (x.mirrorOf ?? "none") === "none")
            .sort((a, b) => (a.x - b.x) || (a.y - b.y));
        // the window being dragged closed meanwhile: drop the drag state (its card is gone)
        if (root.dragAddr && !ba[root.dragAddr]) { root.dragAddr = ""; root.dropTarget = -1; root.dropScreen = ""; }
        // the screen you're on first, then the others (all-screens mode)
        root.workspaces = ws.filter(x => x.id > 0 && (root.allScreens || x.monitorID === m.id))
            .sort((a, b) => ((a.monitorID === m.id ? 0 : 1) - (b.monitorID === m.id ? 0 : 1)) || a.monitorID - b.monitorID || a.id - b.id)
            .map(x => x.id);
        if (root.mode === "switch") {
            if (root.switchApp && !root.switchClass)
                root.switchClass = root.allClients.filter(x => x.workspace.id === root.activeWs).sort((a, b) => a.focusHistoryID - b.focusHistoryID)[0]?.class ?? "";
            const all = root.switchOwn ? root.switchList.map(a => ba[a]).filter(x => x) : root.switchApp ? root.allClients.concat(mini).filter(x => x.class === root.switchClass)
                : root.allClients.filter(x => !root.switchHere || x.workspace.id === root.activeWs).concat(root.switchHere ? [] : mini);
            if (!root.switchOwn) all.sort((a, b) => a.focusHistoryID - b.focusHistoryID);   // most recent first
            const at = root.mru.indexOf(root.selAddr);                 // the chosen window closed: its neighbour is next
            root.mru = all.map(x => x.address);
            root.clients = []; root.grid = {}; root.minGrid = {};
            root.switchGrid = root.switchLayout(all, m);
            if (!root.selAddr || !root.mru.includes(root.selAddr)) {
                // the previous window; when nothing on this desktop has the focus, the most recent one
                const second = root.mru.length > 1 && all[0].focusHistoryID === 0;
                root.selAddr = at >= 0 ? (root.mru[Math.min(at, root.mru.length - 1)] ?? "") : (root.mru[second ? (root.switchBack ? root.mru.length - 1 : 1) : 0] ?? "");
                if (root.switchOwn && root.selAddr) root.switchPick(root.selAddr);
            }
        } else {
            let mine = root.allClients.filter(x => root.allScreens ? x.workspace.id === actOf[x.monitor]
                                                                   : (x.workspace.id === root.activeWs && x.monitor === m.id));
            if (root.appOnly) {
                if (!root.appClass) root.appClass = mine.slice().sort((a, b) => a.focusHistoryID - b.focusHistoryID)[0]?.class ?? "";
                mine = mine.filter(x => x.class === root.appClass);
            }
            mine.sort((a, b) => b.focusHistoryID - a.focusHistoryID); // back to front
            const held = Object.keys(root.flyHold).filter(a => !mine.some(x => x.address === a)).map(a => root.flyHold[a]);
            root.clients = mine.concat(held);
            root.grid = root.computeGrid(mine, false);
            root.minGrid = root.computeMinRow(mini);
            if (root.restoreAddr && mine.some(x => x.address === root.restoreAddr)) restoreFly.restart();
        }
        if (!root.haveData) {
            const f = root.allClients.filter(x => x.workspace.id === root.activeWs).sort((a, b) => a.focusHistoryID - b.focusHistoryID)[0];
            root.origAddr = f ? f.address : "";
            if (root.mode === "switch") switchHold.restart();
        }
        if (!root.haveData) root.openTimes = { data: Date.now() - root.t0 };
        root.haveData = true;
        if (root.pendingSwitch) { const ps = root.pendingSwitch; root.pendingSwitch = ""; Qt.callLater(ps === "commit" ? root.switchCommit : root.switchCancel); }
        if (root.debug) console.log("mission: ingest at", Date.now() - root.t0, "ms");
        if (!root.ready) {
            if (root.mode === "switch") { root.ready = true; return; }     // no flight: the panel fades in (switchHold)
            // go now: tiles show a cached thumbnail / app icon until their live capture arrives
            root.ready = true;
            if (root.debug) console.log("mission: ready after", Date.now() - root.t0, "ms");
            if (!root.tracking && root.target === 1) root.springing = true;
        }
    }

    property int capturedCount: 0
    // last thumbnail per window (grabbed small once Mission Control has settled open), shown
    // instantly on the next open until the live capture arrives
    property var thumbs: ({})
    property int thumbsRev: 0
    function storeThumb(addr, res) {
        const t = thumbs, old = t[addr];
        t[addr] = res; thumbs = t; thumbsRev++;
        // a grab result is a small JS object holding a whole image: the collector never sees that memory, so the
        // replaced ones piled up (about 10 MB per open with 22 windows). Free them right away.
        if (old) old.destroy();
    }
    function dropThumbs(gone) {
        if (!gone.length) return;
        const t = thumbs, old = gone.map(a => t[a]);
        for (const a of gone) delete t[a];
        thumbs = t; thumbsRev++;
        for (const r of old) r?.destroy();
    }
    // while closed: only the 12 most recently used windows keep a picture (the others are captured on the next open)
    function trimThumbs() {
        const used = a => byAddr[a]?.focusHistoryID ?? 1e9;
        dropThumbs(Object.keys(thumbs).sort((a, b) => used(a) - used(b)).slice(12));
    }

    // ---------------- layout: rows, preserve relative size, no overlap ----------------
    // ordered = keep the given order (switcher, MRU); otherwise rows follow the windows' real positions
    // m = the monitor to lay out on (default: the interactive one); side = another screen's overlay
    // (no desktop strip, no minimized row: a slim header instead)
    function computeGrid(wins, ordered, m, side) {
        const out = {};
        const n = wins.length;
        m = m ?? mon;
        if (!n || !m) return out;
        const reserve = (!ordered && !side && minimized.length) ? minRowH : 0;
        const top = side ? 96 : stripH + 24;
        const A = { x: sidePad, y: top, w: m.width / m.scale - 2 * sidePad, h: m.height / m.scale - top - 40 - reserve };
        const items = wins.map((c, i) => ({ a: c.address, w: c.size[0], h: c.size[1] + (hasBarFor(c) ? barH : 0),
                                            cx: ordered ? i : c.at[0] + c.size[0] / 2, cy: ordered ? 0 : c.at[1] + c.size[1] / 2 }));
        let best = null;
        for (let rows = 1; rows <= n; rows++) {
            const sorted = items.slice().sort((a, b) => a.cy - b.cy || a.cx - b.cx);
            const per = Math.ceil(n / rows);
            const rs = [];
            for (let r = 0; r < rows; r++) {
                const s = sorted.slice(r * per, (r + 1) * per);
                if (s.length) rs.push(s.sort((a, b) => a.cx - b.cx));
            }
            const sumH = rs.reduce((t, r) => t + Math.max(...r.map(w => w.h)), 0);
            const sH = (A.h - gap * (rs.length - 1) - labelH * rs.length) / sumH;
            const sW = Math.min(...rs.map(r => (A.w - gap * (r.length - 1)) / r.reduce((t, w) => t + w.w, 0)));
            const s = Math.min(sH, sW, maxScale);
            if (!best || s > best.s * 1.02) best = { s: s, rs: rs };
        }
        const s = best.s;
        const rowHs = best.rs.map(r => Math.max(...r.map(w => w.h)) * s);
        const totH = rowHs.reduce((t, h) => t + h, 0) + (gap + labelH) * (best.rs.length - 1);
        let y = A.y + (A.h - labelH - totH) / 2;
        best.rs.forEach((r, ri) => {
            const rw = r.reduce((t, w) => t + w.w * s, 0) + gap * (r.length - 1);
            let x = A.x + (A.w - rw) / 2;
            r.forEach(w => {
                out[w.a] = { x: x, y: y + (rowHs[ri] - w.h * s) / 2, w: w.w * s, h: w.h * s };
                x += w.w * s + gap;
            });
            y += rowHs[ri] + gap + labelH;
        });
        return out;
    }

    // minimized windows: one row along the bottom (like the right end of the macOS Dock)
    function computeMinRow(list) {
        const out = {};
        if (!list.length || !mon) return out;
        const W = mon.width / mon.scale, H = mon.height / mon.scale;
        const th = 92, sp = 22;
        let ws = list.map(c => Math.min(220, Math.max(60, th * c.size[0] / Math.max(1, c.size[1]))));
        const tot = ws.reduce((t, w) => t + w, 0) + sp * (list.length - 1);
        const k = Math.min(1, (W - 2 * sidePad) / tot);
        let x = (W - tot * k) / 2;
        list.forEach((c, i) => {
            out[c.address] = { x: x, y: H - 34 - th * k, w: ws[i] * k, h: th * k };
            x += (ws[i] + sp) * k;
        });
        return out;
    }

    // ---------------- open / close ----------------
    function open() {
        if (shown && mode === "switch") { switchShown = false; finish(); }     // the switcher is on its way out
        if (shown && target === 1 && !fading) return;
        if (!shown) prepare();
        else if (fading) {            // reopened while fading out: turn round from where it is
            fadeAnim.stop(); fading = false; gone = false; searching = false; clickedAddr = ""; focusAfter = "";
            fadeInAnim.restart();
            refetch.restart();
        }
        target = 1;                   // the speed is kept, so a close turned into an open does not hitch
        if (ready) springing = true;
    }
    function prepare() {
        pickPrimary();
        ready = false; fading = false; fadeOpacity = Tokens.reduceMotion ? 0 : 1; capturedCount = 0; haveData = false;
        warmed = false;
        restoreAddr = ""; minGrid = {}; lastPtr = null; kbdSel = ""; closeTo = "";
        clickedAddr = ""; dragAddr = ""; dropTarget = -1; dropScreen = ""; deskDrag = -1; deskDropTarget = -1;
        p = 0; vel = 0; clients = []; grid = {}; flyHold = {};
        swapped = false;
        shown = true;
        t0 = Date.now();
        fetch.running = true;
    }
    function close() {
        if (!shown) return;
        tracking = false;
        target = 0;
        springing = true;
    }
    // the windows of the app in front; the same gesture or key again goes back
    property string appClass: ""
    function toggleApp() {
        if (shown) { toggle(); return; }
        appOnly = true; appClass = "";
        open();
    }
    function toggle() {
        if (shown && mode === "switch") { switchShown = false; finish(); mode = "mc"; open(); return; }
        if (shown && target === 1) closeInto(highlighted()); else open();
    }
    function finish() {
        if (debug) console.log("mission: finish mode", mode, "sel", selAddr, new Error().stack.split("\n").slice(1, 3).join(" | "));
        if (hasSwww) swwwQuery.running = true;   // NexusOS sets the wallpaper in config.json: no spawn per close
        if (mode === "switch" && !switchOwn) Hyprland.dispatch(`hl.dsp.submap("reset")`);
        const was = mode;
        mode = "mc"; selAddr = ""; mru = []; pendingSwitch = ""; restoreAddr = ""; switchShown = false; switchHold.stop(); switchNote.stop(); switchGone.stop();
        // asked to close, but the card had not faded out yet: its window goes all the same
        for (const a in closingSet) closeNow(a);
        restoreFly.stop();
        // the layer had keyboard focus; when it unmaps Hyprland refocuses on its own (e.g. the
        // window under the cursor), so focus the chosen window again once we're gone
        // plain close: back to the window that was in front (the pointer may be over another one)
        refocus.stay = !focusAfter;
        if (!focusAfter && (!fading || was === "switch") && origAddr && byAddr[origAddr] && !isMinimized(origAddr)
            && (was === "switch" || byAddr[origAddr].workspace?.id === activeWs)) focusAfter = origAddr;
        if (was === "switch" && switchOwn) focusAfter = "";      // the focus never left the windows
        switchOwn = false; switchKeys = false;
        if (focusAfter || gone) { refocus.addr = focusAfter; refocus.restart(); focusAfter = ""; gone = false; }
        shown = false; ready = false; warmed = false; springing = false; p = 0; vel = 0; appOnly = false;
        clients = []; grid = {}; fading = false; searching = false; fadeOpacity = 1;
        trimThumbs();
    }
    function activate(addr) {
        clickedAddr = addr; focusAfter = addr;
        close();
        focusHold(addr);
    }
    property bool gone: false     // left for another desktop
    function gotoWs(id) {
        hyprLua(`${dropHold}hl.dispatch(hl.dsp.focus({ workspace = ${id} }))`);
        gone = true; focusAfter = "";
        restoreFly.stop(); restoreAddr = "";     // a minimized window chosen just before must not bring you back
        springing = false; tracking = false; target = 0;
        fading = true;
        fadeAnim.restart();
    }
    // ---- minimized: click brings it back to this desktop and flies it home
    function restore(addr) {
        restoreAddr = addr;
        hyprLua(`hl.dispatch(hl.dsp.window.move({ workspace = ${activeWs}, follow = false, window = "address:${addr}" })); ` + focusLua(addr) + `if NXMIN and NXMIN.repin then NXMIN.repin("${addr}") end`);
        refetch.restart();
        restoreTimeout.restart();
    }
    Timer { id: restoreFly; interval: 220; onTriggered: { root.focusAfter = root.restoreAddr; root.focusRaise(root.restoreAddr); root.clickedAddr = root.restoreAddr; root.restoreAddr = ""; restoreTimeout.stop(); root.close(); } }
    Timer { id: restoreTimeout; interval: 900; onTriggered: if (root.restoreAddr) { root.restoreAddr = ""; root.close(); } }

    // ---- ALT+Tab switcher. Hyprland side (hypr.lua): it keeps the list and the choice and switches itself; this
    // draws it (switchOwn) and has no keyboard. The version before (until the next login) sends mc:switch:next | prev |
    // commit | cancel and leaves list, choice and focus to this side.
    //
    // A panel over the desktop, nothing else moves: after a hold of 100 ms (a quick tap switches without a flash; GNOME
    // waits 150), at its final size, in order of use. Idea: Windows 11 and KWin's thumbnail grid (no code copied).
    property bool switchShown: false
    property bool switchBack: false
    property bool switchApp: false    // ALT+`: only the windows of the app in use, on every desktop and screen
    property string switchClass: ""
    property var switchGrid: ({ cells: {}, w: 0, h: 0, th: 0 })
    Timer { id: switchHold; interval: 100; onTriggered: if (root.shown && root.mode === "switch" && root.haveData) root.switchShown = true }
    property bool switchOwn: false
    property var switchList: []
    property bool switchKeys: false      // a panel has the keyboard: taken for a moment, which closes it
    function switchOpen(d) {
        const v = d.split(":");
        const keys = switchKeys;
        switchStep(1, v[0] === "1");
        switchKeys = keys;
        switchOwn = true; selAddr = v[1]; switchList = v[2] ? v[2].split(",") : [];
    }
    function switchPick(a) {
        selAddr = a;
        if (switchOwn) hyprLua(`if MC_SWITCH then MC_SWITCH.at("${a}") end`);
    }
    function switchTake(a) {
        switchPick(a);
        if (switchOwn) hyprLua(`if MC_SWITCH then MC_SWITCH.commit() end`);
        else switchCommit();
    }
    function switchDrop() {
        if (switchOwn) hyprLua(`if MC_SWITCH then MC_SWITCH.cancel() end`);
        else switchCancel();
    }
    function switchEnd(what) {
        if (!shown || mode !== "switch" || fading) return;
        if (what === "none") switchNothing(); else switchLeave();
    }
    function switchStep(dir, app) {
        if (debug) console.log("mission: switchStep", dir, "shown", shown, "mode", mode, "sel", selAddr);
        if (!shown || mode !== "switch" || fading) {
            fadeAnim.stop();
            if (shown) finish();
            mode = "switch"; switchApp = !!app; switchClass = ""; selAddr = ""; pendingSwitch = ""; switchBack = dir < 0; switchShown = false;
            prepare();
            target = 1;
            return;
        }
        if (!mru.length) return;
        const i = mru.indexOf(selAddr);
        selAddr = mru[((i < 0 ? 0 : i) + dir + mru.length) % mru.length];
    }
    // rows of thumbnails with one height, as large as the screen allows
    function switchLayout(list, m) {
        const W = m.width / m.scale * 0.88, H = m.height / m.scale * 0.8, pad = 10, head = 34, edge = 14, gap = 6;
        let best = null;
        for (const th of [208, 176, 148, 124, 104, 88, 72]) {
            const rows = [[]];
            let x = 0;
            for (const c of list) {
                const h = c.size[1] + (hasBarFor(c) ? barH : 0);
                const tw = Math.round(Math.min(th * 1.85, Math.max(th * 0.9, th * c.size[0] / Math.max(1, h))));
                const w = tw + 2 * pad;
                if (x > 0 && x + gap + w > W - 2 * edge) { rows.push([]); x = 0; }
                rows[rows.length - 1].push({ a: c.address, w: w });
                x += (x > 0 ? gap : 0) + w;
            }
            const ch = th + head + pad;
            best = { th: th, rows: rows, ch: ch, h: rows.length * (ch + gap) - gap + 2 * edge };
            if (best.h <= H) break;
        }
        const rw = best.rows.map(r => r.reduce((t, i) => t + i.w + gap, -gap));
        const w = Math.max(0, ...rw) + 2 * edge, cells = {};
        best.rows.forEach((r, ri) => {
            let x = (w - rw[ri]) / 2;
            for (const i of r) { cells[i.a] = { x: x, y: edge + ri * (best.ch + gap), w: i.w, h: best.ch }; x += i.w + gap; }
        });
        return { cells: cells, w: w, h: best.h, th: best.th };
    }
    // arrows, Home / End, Delete closes the chosen window (KWin); Tab and Escape come through the submap
    function switchKey(ev) {
        const n = mru.length, was = selAddr;
        if (!n || fading) return;
        const cells = switchGrid.cells, r = cells[selAddr];
        switch (ev.key) {
        case Qt.Key_Left: switchStep(-1); break;
        case Qt.Key_Right: switchStep(1); break;
        case Qt.Key_Home: selAddr = mru[0]; break;
        case Qt.Key_End: selAddr = mru[n - 1]; break;
        case Qt.Key_Up: case Qt.Key_Down: {
            const d = ev.key === Qt.Key_Down ? 1 : -1;
            let best = "", dist = 1e9;
            for (const a of mru) {
                const c = cells[a];
                if (!r || !c || (c.y - r.y) * d <= 0) continue;
                const v = Math.abs(c.y - r.y) * 10 + Math.abs(c.x + c.w / 2 - r.x - r.w / 2);
                if (v < dist) { dist = v; best = a; }
            }
            if (best) selAddr = best;
            break;
        }
        case Qt.Key_Delete: if (byAddr[selAddr]) closeNow(selAddr); break;
        case Qt.Key_Return: case Qt.Key_Enter: switchCommit(); break;
        default: return;
        }
        if (switchOwn && selAddr !== was) switchPick(selAddr);
        ev.accepted = true;
    }
    function switchCommit() {
        if (debug) console.log("mission: switchCommit shown", shown, "mode", mode, "haveData", haveData, "sel", selAddr);
        if (!shown || mode !== "switch" || fading) return;
        if (!haveData) { pendingSwitch = "commit"; return; }
        if (!mru.length) { switchNothing(); return; }
        const a = selAddr, c = byAddr[a];
        if (!c) { finish(); return; }
        focusAfter = a;
        hyprLua((c.workspace.name === "special:minimized" ? restoreLua(a) : "") + `hl.dispatch(hl.dsp.submap("reset"))`);
        switchLeave();
        focusHold(a);
    }
    function switchCancel() {
        if (!shown || mode !== "switch" || fading) return;
        Hyprland.dispatch(`hl.dsp.submap("reset")`);
        switchLeave();
    }
    // nothing to switch to: say so for a moment, without the keyboard or the mouse
    function switchNothing() {
        if (!switchOwn) Hyprland.dispatch(`hl.dsp.submap("reset")`);
        switchHold.stop();
        springing = false; tracking = false; target = 0;
        fading = true; switchShown = true;
        switchNote.restart();
    }
    Timer { id: switchNote; interval: 1200; onTriggered: if (root.shown && root.fading && root.mode === "switch") { root.switchShown = false; switchGone.restart(); } }
    function switchLeave() {
        switchHold.stop();
        springing = false; tracking = false; target = 0;
        if (!switchShown) { finish(); return; }    // quick ALT+Tab tap: instant switch
        fading = true;
        switchShown = false;                       // fades out, then finish()
        switchGone.restart();
    }
    // a timer, not the fade's end: an animation inside a Behavior never reports finished, and the layer must always go
    Timer { id: switchGone; interval: Math.round(100 * Tokens.motionScale) + 20; onTriggered: if (root.shown && root.fading && root.mode === "switch") root.finish() }
    // back from the Dock with a flight (custom/minimize.lua NXMIN), or the plain way without it
    function restoreLua(a) { return `if NXMIN and NXMIN.restore then NXMIN.restore("${a}") else hl.dispatch(hl.dsp.window.move({ workspace = ${activeWs}, follow = false, window = "address:${a}" })); ${focusLua(a)} end; `; }

    // ---------------- minimize / restore: the window flies into its Dock icon and back ----------------
    // custom/minimize.lua announces it: mini:min|restore, address, screen, x, y, w, h, bar height, rounding, fullscreen, tags, class,
    // title (separated by "|"; the title comes last because it may contain one).
    // Minimize: a still of the window is laid exactly over it, then the real one leaves (NXMIN.hide) and the still flies.
    // Restore: the real window is already there and focused, but invisible until the still has landed (NXMIN.reveal).
    property var flights: []
    property var dockIcons: ({})
    FileView {
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/nexus-dock-icons.json"   // written by the Dock
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: { try { root.dockIcons = JSON.parse(text())?.screens ?? {}; } catch (e) {} }
    }
    function dockSpot(f, W, H) {
        const d = dockIcons[f.screen], r = d?.windows?.[f.addr] ?? (f.dir === "min" ? d?.fallback : null) ?? d?.apps?.[f.cls.toLowerCase()] ?? d?.fallback;
        return Array.isArray(r) && r.length === 4 ? r : [W / 2 - 24, H - 64, 48, 48];
    }
    function flightDone(f) { flights = flights.filter(x => x.addr !== f.addr); }
    function flightLua(fn, a) { hyprLua(`if NXMIN then NXMIN.${fn}("${a}") end`); }
    function flightEvent(d) {
        const v = d.split("|"), a = v[1], dir = v[0].slice(5);
        const f = { dir: dir, addr: a, screen: v[2], x: +v[3], y: +v[4], w: +v[5], h: +v[6], barH: +v[7], radius: +v[8], full: +v[9],
                    tags: v[10].split(","), cls: v[11], title: v.slice(12).join("|"), turn: 0 };
        const old = flights.find(x => x.addr === a);
        const ok = f.w > 0 && f.h > 0 && !Tokens.reduceMotion && !(shown && mode === "mc") && !offScreens.includes(f.screen) && Quickshell.screens.some(s => s.name === f.screen) && !!toplevelFor(a);
        if (!ok) { if (old) flightDone(old); flightLua(dir === "min" ? "hide" : "reveal", a); return; }
        if (old) { flightTurn(a, dir); return; }     // changed your mind: it turns round where it is
        flights = flights.concat([f]);
    }
    signal flightTurn(string addr, string dir)
    // the screen of a flight went away: nobody ends it, and the window would never fly again (custom/minimize.lua shows or hides it)
    Connections {
        target: Quickshell
        function onScreensChanged() {
            const l = root.flights.filter(f => Quickshell.screens.some(s => s.name === f.screen));
            if (l.length !== root.flights.length) root.flights = l;
        }
    }
    Component {
    id: flightC
    Item {
        id: fl
        required property var modelData
        readonly property var f: modelData
        property string dir: "min"
        property real t: 0                 // 0 = the window's place, 1 = the Dock icon
        property int warm: 0
        property bool going: false
        property bool shownReal: false     // the real window has been asked to appear
        // the last frames move the picture by less than two pixels: the real window takes over there, not after a rest
        onTChanged: if (going && dir !== "min" && t < 0.003) showReal()
        function showReal() { if (!shownReal) { shownReal = true; root.flightLua("reveal", f.addr); } }
        readonly property real bar: f.barH > 0 && !(f.full & 2) && !root.noBar({ tags: f.tags, class: f.cls, title: f.title }) ? f.barH : 0
        readonly property real fullH: f.h + bar
        readonly property var spot: root.dockSpot(f, parent.width, parent.height)
        property real tx: spot[0] + spot[2] / 2
        property real ty: spot[1] + spot[3] / 2
        Behavior on tx { enabled: fl.going; Anim { type: Anim.StandardSmall; baseDuration: 140 } }   // the Dock makes room meanwhile
        readonly property real fit: Math.min(1, spot[2] / Math.max(f.w, fullH))
        width: f.w; height: fullH
        x: f.x + (tx - f.w / 2 - f.x) * t
        y: f.y - bar + (ty - fullH / 2 - (f.y - bar)) * t
        scale: 1 + (fit - 1) * t
        opacity: !going ? 0.004 : Math.min(1, Math.max(0, (1 - t) / (f.dir === "min" ? 0.12 : 0.05)))
        Component.onCompleted: { dir = f.dir; t = dir === "min" ? 0 : 1; if (dir !== "min") go(); }
        function go() {
            going = true; shownReal = false;
            if (dir === "min") root.flightLua("hide", f.addr);
            fly.to = dir === "min" ? 1 : 0;
            fly.restart();
        }
        Connections {
            target: root
            function onFlightTurn(a, d) {
                if (a !== fl.f.addr || d === fl.dir) return;
                fl.dir = d;
                landed.stop();
                if (fl.going) fl.go();
            }
        }
        // minimize: two frames unseen, the picture must cover the window before that goes. Restore covers nothing and
        // starts on the icon at its size, so it leaves at once (onCompleted); its content arrives on the way
        FrameAnimation { running: still.hasContent && !fl.going; onTriggered: if (++fl.warm >= 2) fl.go() }
        Timer { interval: 160; running: !fl.going; onTriggered: { root.flightLua(fl.dir === "min" ? "hide" : "reveal", fl.f.addr); root.flightDone(fl.f); } }
        Anim {
            id: fly
            target: fl; property: "t"; type: Anim.StandardSmall
            baseDuration: fl.dir === "min" ? 300 : 260
            onFinished: { if (fl.dir !== "min") fl.showReal(); landed.restart(); }
        }
        Timer { id: landed; interval: fl.dir === "min" ? 1 : 20; onTriggered: root.flightDone(fl.f) }   // the real window is drawn under it first
        ClippingRectangle {
            anchors.fill: parent
            radius: fl.f.full ? 0 : fl.f.radius
            color: root.colBar
            FakeBar { visible: fl.bar > 0; height: fl.bar; width: parent.width; title: fl.f.title; big: (fl.f.full & 1) === 1 }
            WindowShot {
                id: still
                y: fl.bar; width: fl.f.w; height: fl.f.h
                window: root.toplevelFor(fl.f.addr)
            }
        }
    }
    }

    // focus + raise (all windows float, so focus alone can leave it under an overlapping window)
    // (a window on its way back from the Dock is focused by NXMIN.restore; focusing it earlier would open the hidden workspace)
    // Hyprland puts the pointer in the middle of a window that gets the focus. It stays where it is when it is over that
    // window already, or with `stay` (closed without choosing anything); elsewhere it has to go along, because the next
    // pointer move gives the focus to the window under it.
    function focusLua(addr, stay) {
        return `if not (NXMIN and NXMIN.coming and NXMIN.coming["${addr}"]) then if NXDESK and NXDESK.leave then NXDESK.leave() end; `
            + `local w, c = hl.get_window("address:${addr}"), hl.get_cursor_pos(); local over = ${stay ? "true" : "w and c and c.x >= w.at.x and c.x < w.at.x + w.size.x and c.y >= w.at.y and c.y < w.at.y + w.size.y"}; `
            + stillLua(`if NXWM and NXWM.focus then NXWM.focus("${addr}") else hl.dispatch(hl.dsp.focus({ window = "address:${addr}" })) end; hl.dispatch(hl.dsp.window.bring_to_top())`, "over") + `end; `;
    }
    function focusRaise(addr, stay) { hyprLua(focusLua(addr, stay)); }
    // Hyprland refuses the focus as long as this layer holds the keyboard, and gives the keys to the old window when it lets
    // go: so again until the window has it, else the first letters typed after a choice land in the wrong one
    // One choice at a time: a newer one ends the asking for the one before.
    function focusHold(addr) {
        hyprLua(`local n, t, old = 0, nil, hl.get_active_window(); old = old and old.address; local function go() local a = hl.get_active_window(); a = a and a.address; n = n + 1; `
            + `if n > 1 and (n > 250 or a == "${addr}" or NXWM and NXWM.has_keys and NXWM.has_keys("${addr}") or a ~= old or not hl.get_window("address:${addr}")) then t:set_enabled(false) return end; ${focusLua(addr)} end; `
            + `${dropHold}go(); t = hl.timer(go, { timeout = 4, type = "repeat" }); MC_HOLD = t`);
    }
    readonly property string dropHold: "if MC_HOLD then MC_HOLD:set_enabled(false); MC_HOLD = nil end; "
    // on its way out it no longer needs the keyboard; what is typed now is for the window (or for Spotlight, when searching)
    // (not when another desktop was chosen: Hyprland would go back to the desktop of the window that had the focus)
    readonly property bool letGo: mode === "switch" ? (switchOwn ? !switchKeys : fading) : searching ? searchOver : target === 0 && !tracking && !fading
    // another desktop was chosen: its last window gets the keys, also when the pointer is over none
    function focusLast() {
        hyprLua(`local d, n, t = hl.get_active_workspace(), 0, nil; if not d then return end; `
            + `local function go() local a, c, w = hl.get_active_window(), hl.get_active_workspace(), nil; n = n + 1; `
            + `if n > 250 or not c or c.id ~= d.id or a and a.workspace and a.workspace.id == d.id then if t then t:set_enabled(false) end return end; `
            + `for _, o in ipairs(hl.get_workspace_windows(d.id) or {}) do if o.mapped and (not w or o.focus_history_id < w.focus_history_id) then w = o end end; `
            + `if w then ${stillLua('hl.dispatch(hl.dsp.focus({ window = "address:" .. w.address }))')}end end; `
            + `${dropHold}t = hl.timer(go, { timeout = 4, type = "repeat" }); MC_HOLD = t; go()`);
    }
    // the pointer stays where it is while body runs (custom/still.lua), if the Lua expression `when` is true
    function stillLua(body, when) {
        return `do local nw = hl.get_config("cursor.no_warps"); if ${when ?? "true"} then hl.config({ cursor = { no_warps = true } }) end; pcall(function() ${body} end); hl.config({ cursor = { no_warps = nw == true or nw == 1 } }) end; `;
    }
    // run several Hyprland actions atomically (separate dispatches may be reordered)
    function hyprLua(body) { Hyprland.dispatch(`function() ${body} end`); }

    // "+": a real Hyprland workspace (shows in the bar too), kept alive while empty by a
    // runtime persistent workspace rule (MC_RULES in Hyprland's Lua state; dropped on close).
    function addDesktop() {
        let id = 1;
        while (allWsIds.includes(id)) id++;
        hyprLua(`MC_RULES = MC_RULES or {}; MC_RULES[${id}] = hl.workspace_rule({ workspace = "${id}", persistent = true, monitor = "${mon?.name ?? ""}" })`);
        allWsIds = allWsIds.concat([id]);
        refetch.restart();
        return id;
    }
    // ✕ on a desktop: its windows go to the neighbouring desktop OF THE SAME SCREEN, then that screen's
    // desktops are renumbered onto its own ids in order (no gaps; other screens' desktops are never touched,
    // also in all-screens mode), and renumbered persistent rules keep their monitor =.
    function closeDesktop(id) {
        const monName = wsMon[id] ?? mon?.name ?? "";
        const list = allWsIds.filter(x => (wsMon[x] ?? "") === monName).sort((a, b) => a - b);
        if (list.length <= 1 || !list.includes(id)) return;
        const i = list.indexOf(id);
        const nb = i > 0 ? list[i - 1] : list[i + 1];
        const remaining = list.filter(x => x !== id);
        const newId = old => list[remaining.indexOf(old)];      // k-th remaining -> k-th id of this screen
        const mv = (addr, to) => `hl.dispatch(hl.dsp.window.move({ workspace = ${to}, follow = false, window = "address:${addr}" })); `;
        let lua = "MC_RULES = MC_RULES or {}; ";
        lua += `if MC_RULES[${id}] then MC_RULES[${id}]:set_enabled(false); MC_RULES[${id}] = nil end; `;
        for (const c of allClients.filter(c => c.workspace.id === id)) lua += mv(c.address, newId(nb));
        for (const old of remaining) {
            const nw = newId(old);
            if (nw === old) continue;
            for (const c of allClients.filter(c => c.workspace.id === old)) lua += mv(c.address, nw);
            lua += `if MC_RULES[${old}] then MC_RULES[${old}]:set_enabled(false); MC_RULES[${old}] = nil; MC_RULES[${nw}] = hl.workspace_rule({ workspace = "${nw}", persistent = true, monitor = "${monName}" }) end; `;
        }
        lua += `if NXNAMES then NXNAMES.move({ ${remaining.map(o => `[${o}] = ${newId(o)}`).join(", ")} }, { ${list.join(", ")} }) end; `;
        lua += `if NXSPACES_MOVE then NXSPACES_MOVE({ ${remaining.map(o => `[${o}] = ${newId(o)}`).join(", ")}, [${id}] = ${newId(nb)} }) end; `;
        // that screen keeps showing the desktop it showed (renumbered), or the neighbour if it was the closed one
        const m = monByName(monName);
        const act = m?.activeWorkspace?.id ?? activeWs;
        const show = newId(act === id ? nb : act);
        if (show !== act) {
            const back = monName !== mon?.name && mon?.name ? `hl.dispatch(hl.dsp.focus({ monitor = "${mon.name}" }))` : "";
            lua += stillLua(`hl.dispatch(hl.dsp.focus({ workspace = ${show} })); ` + back);
        }
        hyprLua(lua);
        refetch.restart();
    }
    // "reorder": Hyprland workspaces are numbered, so dragging desktop A onto B swaps their windows
    function swapDesktops(a, b) {
        // a window on all desktops belongs to neither
        const wa = allClients.filter(c => c.workspace.id === a && !c.pinned), wb = allClients.filter(c => c.workspace.id === b && !c.pinned);
        const mv = (addr, to) => `hl.dispatch(hl.dsp.window.move({ workspace = ${to}, follow = false, window = "address:${addr}" })); `;
        // a desktop that is kept while empty (addDesktop): its rule goes along, or the empty one would be gone after the swap
        const keep = (from, to) => `if MC_RULES[${from}] and not old[${to}] then MC_RULES[${to}] = hl.workspace_rule({ workspace = "${to}", persistent = true, monitor = "${wsMon[to] ?? mon?.name ?? ""}" }); MC_RULES[${from}] = nil end; `;
        let lua = `MC_RULES = MC_RULES or {}; local old = { [${a}] = MC_RULES[${a}], [${b}] = MC_RULES[${b}] }; ` + `if not (old[${a}] and old[${b}]) then ${keep(a, b)}${keep(b, a)}end; `;
        // a desktop holds one maximised or full-screen window: when both have one, theirs must never be on the same desktop
        const full = wa.some(c => c.fullscreen) && wb.some(c => c.fullscreen);
        if (full) for (const c of wb) lua += mv(c.address, '"special:nx-swap"');
        for (const c of wa) lua += mv(c.address, b);
        for (const c of wb) lua += mv(c.address, a);
        lua += `for id, rule in pairs(old) do if MC_RULES[id] ~= rule then rule:set_enabled(false) end end; `;
        lua += `if NXNAMES then NXNAMES.move({ [${a}] = ${b}, [${b}] = ${a} }, { ${a}, ${b} }) end; if NXSPACES_MOVE then NXSPACES_MOVE({ [${a}] = ${b}, [${b}] = ${a} }) end; `;
        // you stay with your windows: if the desktop you're on was swapped, follow it to its new slot
        // (Mission Control stays open; the active desktop is the one whose windows you were looking at)
        const follow = activeWs === a ? b : activeWs === b ? a : 0;
        if (follow) lua += `hl.dispatch(hl.dsp.focus({ workspace = ${follow} })); `;
        if (lua) hyprLua(lua);
        pulseWs = b; pulseTimer.restart();
        refetch.restart();
    }
    Timer { id: pulseTimer; interval: 650; onTriggered: { root.pulseWs = -1; root.pulseScreen = ""; } }
    // keyboard: Ctrl+N moves the selected window to Desktop N (not in the strip: a new one)
    function moveSel(n) {
        const a = highlighted();
        if (!a || isMinimized(a)) return;
        const next = neighbour(a);
        const id = n > 0 && workspaces.includes(n) ? n : 0;
        if (id === byAddr[a]?.workspace?.id) return;
        if (moveTo(a, id).startsWith("ok")) kbdSel = next;
    }
    function closeSel() {
        const a = highlighted();
        if (!a) return;
        const next = neighbour(a);
        kbdSel = next;
        closeCard(a);
    }
    // closingSet: windows whose card is fading out; the window is closed when the fade ends (closeNow).
    // If it is still there 1.5 s later (e.g. an unsaved-changes dialog), the card comes back.
    property var closingSet: ({})
    // "kitty — ~, minimized" / "Files — Downloads, Desktop 2": what a screen reader says for a window
    function a11yWindow(c) {
        return labelFor(c, false).replace(/\s+/g, " ")
            + (c?.workspace?.name === "special:minimized" ? ", minimized" : c?.workspace && c.workspace.id !== activeWs ? ", " + deskName(c.workspace.id) : "");
    }
    function closeCard(a) {
        if (!a || closingSet[a]) return;
        // a new object: re-assigning the same (mutated) object to a var property notifies nobody, and closingOut never flipped
        const m = Object.assign({}, closingSet); m[a] = true; closingSet = m;
    }
    function closeNow(a) {
        if (closeUndo.addrs.includes(a)) return;      // asked just now: a second time could answer its "save first?"
        WindowClosings.expect();
        Hyprland.dispatch(`hl.dsp.window.close({ window = "address:${a}" })`);
        refetch.restart();
        closeUndo.addrs = closeUndo.addrs.concat([a]);
        closeUndo.restart();
    }
    Timer {
        id: closeUndo
        property var addrs: []
        interval: 1500
        onTriggered: { const m = Object.assign({}, root.closingSet); for (const a of addrs) delete m[a]; root.closingSet = m; addrs = []; }
    }
    function readingOrder() {
        return clients.map(c => c.address).filter(a => grid[a])
            .sort((a, b) => (grid[a].y - grid[b].y) || (grid[a].x - grid[b].x))
            .concat(minimized.map(c => c.address).filter(a => minGrid[a]));
    }
    function neighbour(a) {
        const o = readingOrder().filter(x => x !== a);
        const i = readingOrder().indexOf(a);
        return o.length ? o[Math.min(Math.max(0, i), o.length - 1)] : "";
    }
    function rectOf(a) { return grid[a] ?? minGrid[a] ?? null; }
    // arrows move to the nearest tile in that direction (rows of different widths), wrapping in reading order
    function kbdMove(dx, dy) {
        if (mode !== "mc") return;
        const order = readingOrder();
        if (!order.length) return;
        const cur = kbdSel || hitTest();
        const r0 = rectOf(cur);
        if (!r0) { kbdSel = order[0]; return; }
        const cx = r0.x + r0.w / 2, cy = r0.y + r0.h / 2;
        let best = "", bestScore = 1e9;
        for (const a of order) {
            if (a === cur) continue;
            const r = rectOf(a);
            const ex = r.x + r.w / 2 - cx, ey = r.y + r.h / 2 - cy;
            const along = dx ? ex * dx : ey * dy;
            const across = dx ? Math.abs(ey) : Math.abs(ex);
            if (along <= 4) continue;
            const score = along + 2.2 * across;
            if (score < bestScore) { bestScore = score; best = a; }
        }
        if (!best && dx) { const i = order.indexOf(cur); best = order[(i + dx + order.length) % order.length]; }
        if (best) kbdSel = best;
    }
    property var flyHold: ({})        // address -> client data, while its card flies into a tile
    function holdFlying(addr, on) {
        const h = Object.assign({}, flyHold);
        if (on && byAddr[addr]) h[addr] = byAddr[addr]; else delete h[addr];
        flyHold = h;
        if (!on) refetch.restart();
    }
    function moveTo(addr, id) { return dropWindow(addr, id === 0 ? { add: mon?.name ?? "" } : { ws: id }); }

    // ---------------- moving windows between desktops and screens ----------------
    // One handler for every way of moving a window: pointer drop on a desktop / "+" / another screen's
    // tile, the keyboard (Ctrl/Shift+N, Shift+arrows) and the IPC test hook (testDrop).
    //   target = { ws: id }      that desktop (any screen); the view stays where it is (macOS)
    //            { mon: name }   that screen's current desktop
    //            { add: name }   a new empty desktop on that screen
    //            (it goes again with its last window, as in GNOME; a desktop made with a click on "+" stays, as in macOS)
    // The move runs as one Lua chunk inside Hyprland on the live state, so a window that closed
    // meanwhile, a drop onto its own desktop, or rapid drops in a row are all safe:
    //   * real fullscreen leaves fullscreen and lands as a normal window (its fullscreen space empties
    //     and disappears; custom/fullscreen.lua sees it is no longer in that space and lets it be);
    //     maximized stays maximized and Hyprland sizes it to the new screen
    //   * pinned (on every desktop): dropped on a desktop it is unpinned and stays there; dropped on
    //     another screen it stays pinned there
    //   * floating windows crossing screens keep their relative place; windows that fill most of the
    //     screen (snapped halves, near-maximized) scale with it, others keep their size; never off-screen
    //   * minimized windows are restored onto the target; other special workspaces (scratchpad) are left alone
    // Returns what it did ("ok ...", "noop ...", "skip ...") for tests.
    function monByName(n) { for (const k in monsById) if (monsById[k].name === n) return monsById[k]; return null; }
    function dropLua(addr, kind, arg) {
        const A = kind === "ws" ? String(arg) : `"${arg}"`;
        return `local W = "address:${addr}"; local KIND, ARG = "${kind}", ${A}
local w = hl.get_window(W)
if not w or not w.mapped then return end
local ws = w.workspace
if ws and ws.special and ws.name ~= "special:minimized" then return end
local src, rule = w.monitor, nil
local function mon(n) local ok, m = pcall(hl.get_monitor, n); return ok and m or nil end
local tid, tmon
if KIND == "ws" then
  tid = ARG
  for _, x in ipairs(hl.get_workspaces()) do if x.id == tid then tmon = x.monitor end end
elseif KIND == "mon" then
  tmon = mon(ARG)
  if not tmon or not tmon.active_workspace then return end
  tid = tonumber((tmon.active_workspace.name or ""):match("^nx%-desktop%-(%d+)")) or tmon.active_workspace.id
else
  tmon = mon(ARG) or src
  local used = {}
  for _, x in ipairs(hl.get_workspaces()) do if x.id then used[x.id] = true end end
  tid = 1
  while used[tid] do tid = tid + 1 end
  if tmon then rule = hl.workspace_rule({ workspace = tostring(tid), monitor = tmon.name }) end
end
if ws and not ws.special and ws.id == tid then return end
if ((w.fullscreen or 0) & 2) ~= 0 then hl.dispatch(hl.dsp.window.fullscreen_state({ internal = 0, client = 0, window = W })) end
if w.pinned and KIND ~= "mon" then hl.dispatch(hl.dsp.window.pin({ window = W })) end
local g = hl.get_window(W)
local ax, ay, sw, sh = g.at.x, g.at.y, g.size.x, g.size.y
hl.dispatch(hl.dsp.window.move({ workspace = tid, follow = false, window = W }))
if rule then rule:set_enabled(false) end
local n = hl.get_window(W)
if not (n and n.floating and (n.fullscreen or 0) == 0 and src and n.monitor and n.monitor.name ~= src.name) then return end
local function area(m)
  local r = type(m.reserved) == "table" and m.reserved or {}
  local l, t, rr, b = r[1] or r.left or 0, r[2] or r.top or 0, r[3] or r.right or 0, r[4] or r.bottom or 0
  local s = (m.scale and m.scale > 0) and m.scale or 1
  local mw, mh = m.width, m.height
  if (m.transform or 0) % 2 == 1 then mw, mh = mh, mw end
  return m.x + l, m.y + t, mw / s - l - rr, mh / s - t - b
end
local sx, sy, sW, sH = area(src)
local tx, ty, tW, tH = area(n.monitor)
local ok, room = pcall(require, "custom.room")
local B = ok and room.bar(n) or 0
sy, sH, ty, tH = sy + B, sH - B, ty + B, tH - B
local nw = (sw >= 0.45 * sW) and sw * tW / sW or sw
local nh = (sh >= 0.45 * sH) and sh * tH / sH or sh
nw, nh = math.floor(math.min(nw, tW)), math.floor(math.min(nh, tH))
local fx = (ax + sw / 2 - sx) / sW
local fy = (ay + sh / 2 - sy) / sH
local nx = math.floor(math.max(tx, math.min(tx + tW - nw, tx + fx * tW - nw / 2)))
local ny = math.floor(math.max(ty, math.min(ty + tH - nh, ty + fy * tH - nh / 2)))
if nw ~= sw or nh ~= sh then hl.dispatch(hl.dsp.window.resize({ x = nw, y = nh, window = W })) end
hl.dispatch(hl.dsp.window.move({ x = nx, y = ny, window = W }))`;
    }
    function dropWindow(addr, target, flyAt) {
        let res = "";
        const c = byAddr[addr];
        const curWs = c?.workspace?.id;
        if (!/^0x[0-9a-fA-F]+$/.test(addr ?? "")) res = "skip: bad address";
        else if (c && curWs < 0 && c.workspace.name !== "special:minimized") res = "skip: special workspace";
        else if (target.ws !== undefined) {
            if (!(target.ws > 0)) res = "skip: not a desktop";
            else if (curWs === target.ws) res = "noop: same desktop";
        } else if (target.mon !== undefined) {
            const m = monByName(target.mon);
            if (!m || !/^[\w.:-]+$/.test(target.mon)) res = "skip: no such screen";
            else if (curWs === m.activeWorkspace.id) res = "noop: already on that screen's desktop";
        } else if (target.add !== undefined) {
            if (!target.add || !monByName(target.add) || !/^[\w.:-]+$/.test(target.add)) target = { add: mon?.name ?? "" };
        } else res = "skip: no target";
        lastDrop = { addr: addr, target: target, result: res || "ok" };
        if (res) { if (debug) console.log("mission: drop", addr, JSON.stringify(target), res); return res; }
        const kind = target.ws !== undefined ? "ws" : target.mon !== undefined ? "mon" : "new";
        const arg = target.ws ?? target.mon ?? target.add;
        hyprLua(dropLua(addr, kind, arg).replace(/\n\s*/g, " "));
        // the card flies into the tile (if that tile is on screen), which then highlights
        const tile = flyAt ? null : tileFor(target);
        if (flyAt) flyRequest(addr, flyAt.x, flyAt.y);   // off the edge, toward the other screen
        else if (tile) {
            const pt = tile.mapToItem(root.contentItem, tile.width / 2, tile.height / 2);
            flyRequest(addr, pt.x, pt.y);
        }
        if (kind === "ws") { pulseWs = target.ws; pulseScreen = ""; }
        else if (kind === "mon") { pulseScreen = target.mon; pulseWs = -1; }
        else { pulseWs = 0; pulseScreen = ""; }
        pulseTimer.restart();
        refetch.restart();
        return "ok: " + kind + " " + arg;
    }
    // drop targets of the strip, hit-tested by geometry (robust against delegates being re-created
    // during a drag, unlike DropArea enter/exit state)
    function tileFor(target) {
        if (!root.deskRowItem || !root.screenRowItem || !root.contentItem) return null;
        for (let i = 0; i < root.deskRowItem.children.length; i++) {
            const ch = root.deskRowItem.children[i];
            if (!ch.visible) continue;
            if (target.ws !== undefined && ch.dropWs === target.ws) return ch.frame;
            if (target.add !== undefined && ch.dropWs === 0) return ch.frame;
            if (target.mon !== undefined && ch.dropMon === target.mon) return ch.frame;
        }
        for (let i = 0; i < root.screenRowItem.children.length; i++) {
            const ch = root.screenRowItem.children[i];
            if (target.mon !== undefined && ch.visible && ch.dropMon === target.mon) return ch.frame;
        }
        return null;
    }
    function dropTargetAt(x, y) {
        if (!root.contentItem) return null;
        // off the edge of this screen: the pointer is over another screen (the pointer stays grabbed by
        // the surface the drag started on, so its coordinates simply run past the edge)
        if (x < 0 || y < 0 || x >= root.contentItem.width || y >= root.contentItem.height) {
            const gx = (mon?.x ?? 0) + x, gy = (mon?.y ?? 0) + y;
            for (const m of screensInOrder()) {
                if (m.name === mon?.name) continue;
                if (gx >= m.x && gx < m.x + m.width / m.scale && gy >= m.y && gy < m.y + m.height / m.scale) return { mon: m.name };
            }
            return null;
        }
        const rows = [root.deskRowItem, root.screenRowItem].filter(r => !!r);
        for (const row of rows) {
            for (let i = 0; i < row.children.length; i++) {
                const ch = row.children[i];
                if (!ch.visible || (ch.dropWs === undefined && ch.dropMon === undefined)) continue;
                if (ch.dropWs === root.deskDrag && ch.dropWs > 0 && root.deskDrag > 0) continue;
                const q = ch.mapFromItem(root.contentItem, x, y);
                if (q.x >= -9 && q.x <= ch.width + 9 && q.y >= -12 && q.y <= ch.height + 12)
                    return ch.dropMon ? { mon: ch.dropMon } : ch.dropWs === 0 ? { add: mon?.name ?? "" } : { ws: ch.dropWs };
            }
        }
        return null;
    }
    // a window in the hand over the strip: smaller than a desktop's tile (176 px)
    function handScale(w, h) { return Math.min(120 / Math.max(1, w), 76 / Math.max(1, h)); }
    function nearStrip(y) { return Math.min(1, Math.max(0, 1 - (y - stripH) / 240)); }
    // pointer drag of a window card: x, y in the overlay's content coordinates
    function dragOver(addr, x, y) {
        const t = dropTargetAt(x, y);
        dropTarget = t ? (t.ws ?? (t.add !== undefined ? 0 : -1)) : -1;
        dropScreen = t?.mon ?? "";
    }
    function dragEnd(addr, x, y) {
        const t = dropTargetAt(x, y);
        dragAddr = ""; dropTarget = -1; dropScreen = "";
        if (!t) return "";
        const W = root.contentItem?.width ?? 0, H = root.contentItem?.height ?? 0;
        const off = x < 0 || y < 0 || x >= W || y >= H;
        return dropWindow(addr, t, off ? Qt.point(Math.max(0, Math.min(W, x)), Math.max(0, Math.min(H, y))) : null);
    }
    // keyboard: Shift+Left/Right = previous/next desktop of the window's screen, Shift+Up/Down = previous/next screen
    function screensInOrder() { return Object.values(monsById).filter(m => !m.disabled && (m.mirrorOf ?? "none") === "none").sort((a, b) => (a.x - b.x) || (a.y - b.y)); }
    function stepSel(kind, dir) {
        const a = highlighted();
        const c = byAddr[a];
        if (!a || !c) return;
        const next = neighbour(a);
        let r = "";
        if (kind === "desk") {
            const wsId = c.workspace.id > 0 ? c.workspace.id : activeWs;
            const monName = c.workspace.id > 0 ? (wsMon[wsId] ?? mon?.name) : mon?.name;
            const list = allWsIds.filter(id => wsMon[id] === monName).sort((x, y) => x - y);
            const i = list.indexOf(wsId);
            const to = list[i + dir];
            if (to === undefined) return;
            r = dropWindow(a, { ws: to });
        } else {
            const ms = screensInOrder();
            const here = monsById[c.monitor]?.name ?? mon?.name;
            const i = ms.findIndex(m => m.name === here);
            const to = ms[i + dir];
            if (!to) return;
            r = dropWindow(a, { mon: to.name });
        }
        if (r.startsWith("ok")) kbdSel = next;
    }
    // close by crossfade (desktop click, and every close under Reduce motion: a crossfade replaces the flight)
    NumberAnimation {
        id: fadeAnim
        target: root; property: "fadeOpacity"; to: 0
        onStarted: fadeInAnim.stop()
        duration: Tokens.reduceMotion ? Tokens.reducedFade : Tokens.ms(220)
        easing.type: Easing.BezierSpline; easing.bezierCurve: Tokens.curves.emphasizedAccel
        onFinished: if (root.searching) root.searchDone(); else root.finish()
    }
    // open by crossfade under Reduce motion (the windows are already at their spread positions)
    NumberAnimation {
        id: fadeInAnim
        target: root; property: "fadeOpacity"; to: 1; duration: Tokens.reducedFade
        easing.type: Easing.BezierSpline; easing.bezierCurve: Tokens.curves.standardDecel
    }

    // ---------------- spring (runs only while animating) ----------------
    // One per-frame driver for everything: while a finger gesture is tracking, p follows the finger
    // target with a very short low-pass (touchpad events arrive unevenly; this keeps motion even);
    // otherwise a velocity-aware spring takes p to 0 or 1. All visuals are bindings on p.
    property real trackTarget: 0
    property int jank: 0
    property real maxDt: 0
    FrameAnimation {
        running: root.warmed && (root.springing || root.tracking)
        onRunningChanged: {
            if (running) { root.frames = 0; root.springT0 = Date.now(); root.jank = 0; root.maxDt = 0; }
            else if (root.debug) {
                const ms = Math.max(1, Date.now() - root.springT0);
                console.log("mission: anim", ms, "ms,", root.frames, "frames,", Math.round(root.frames * 1000 / ms), "fps, max frame", Math.round(root.maxDt * 1000), "ms, frames >25ms:", root.jank);
            }
        }
        onTriggered: {
            root.frames++;
            if (frameTime > root.maxDt && root.frames > 1) root.maxDt = frameTime;
            if (frameTime > 0.025 && root.frames > 1) root.jank++;
            const dt = Math.min(frameTime, 1 / 30);
            if (root.tracking) {
                // a finger gesture is direct manipulation: it moves even under Reduce motion, fully visible
                if (root.fadeOpacity < 1 && !root.fading) root.fadeOpacity = 1;
                // the fingers are ahead when the first frame is drawn: catch up softly, then follow closely
                const lag = 0.028 + (root.trackMode === "open" ? 0.045 * Math.exp(-root.frames / 8) : 0);
                const a = 1 - Math.exp(-dt / lag);
                const np = root.p + (root.trackTarget - root.p) * a;
                root.vel = (np - root.p) / Math.max(dt, 0.001);
                root.p = Math.max(0, np);
                if (!root.firstMoveLogged && root.p > 0) {
                    root.firstMoveLogged = true;
                    if (root.debug) console.log("mission: begin -> first frame with p>0:", Date.now() - root.tBegin, "ms (frame", root.frames, ")");
                }
                return;
            }
            const opening = root.target > 0.5;
            // Reduce motion (DMS SpringMotion: effectiveReducedMotion -> snapTo, no stepping): jump to the
            // end state; opening fades the overlay in, closing fades it out (fadeAnim -> finish)
            if (Tokens.reduceMotion) {
                root.vel = 0; root.springing = false;
                if (opening) { root.p = 1; if (root.fadeOpacity < 1 && !fadeInAnim.running) fadeInAnim.restart(); }
                else if (!root.fading) { root.fading = true; fadeAnim.restart(); }
                return;
            }
            // Settings > Animation speed: durations scale by motionScale, so stiffness scales by 1 / scale^2
            const sp = Math.max(0.25, Tokens.motionScale);
            // opening about 250 ms (M3 spatial spring damping 0.9), closing about 230 ms without overshoot
            const k = (opening ? 760 : 1200) / (sp * sp);
            const z = opening ? 0.9 : 1.0;
            const cdamp = 2 * z * Math.sqrt(k);
            let x = root.p, v = root.vel;
            const steps = 4, h = dt / steps;
            for (let i = 0; i < steps; i++) {
                const acc = -k * (x - root.target) - cdamp * v;
                v += acc * h; x += v * h;
            }
            if (!opening && x <= 0.003) { root.p = 0; root.vel = 0; root.springing = false; root.finish(); return; }
            if (opening && Math.abs(x - 1) < 0.0015 && Math.abs(v) < 0.02) { x = 1; v = 0; root.springing = false; }
            root.vel = v; root.p = x;
        }
    }

    // ---------------- gesture tracking (events from Hyprland Lua) ----------------
    // ---- close target (macOS): closing goes INTO the highlighted window: keyboard selection, else
    // the tile under the pointer (hit-tested, works without pointer motion), else the original one.
    property string kbdSel: ""        // arrow-key selection (mc mode)
    property string closeTo: ""
    property string origAddr: ""      // window in front when Mission Control opened       // target chosen at the start of an interactive swipe-down
    property point ptrPos: Qt.point(-1, -1)
    property bool ptrIn: false
    function hitTest() {
        if (!ptrIn) return "";
        const x = ptrPos.x, y = ptrPos.y;
        for (const a in minGrid) { const r = minGrid[a]; if (x >= r.x && x <= r.x + r.w && y >= r.y && y <= r.y + r.h) return a; }
        // topmost first (clients are back-to-front)
        for (let i = clients.length - 1; i >= 0; i--) {
            const r = grid[clients[i].address];
            if (r && x >= r.x && x <= r.x + r.w && y >= r.y && y <= r.y + r.h) return clients[i].address;
        }
        return "";
    }
    function highlighted() { return kbdSel || hitTest(); }
    // numbered by workspace id, as the bar's dots/numbers and Super+N do (the strip position named a
    // lone hidden workspace 12 "Desktop 2" while Super+2 went elsewhere)
    property int renameWs: 0          // the desktop whose label is being edited
    onShownChanged: if (!shown) renameWs = 0
    function luaText(t) { return '"' + t.replace(/[\u0000-\u001f]/g, " ").replace(/\\/g, "\\\\").replace(/"/g, '\\"') + '"'; }
    // kept by custom/desktops.lua; an empty name gives "Desktop N" back
    function renameDesktop(id, name) {
        name = name.trim().slice(0, 40);
        renameWs = 0;
        if (id < 1 || name === deskName(id)) return;
        const n = Object.assign({}, wsNames);
        if (name) n[id] = name; else delete n[id];
        wsNames = n;
        hyprLua(`if NXNAMES then NXNAMES.set(${id}, ${luaText(name)}) end`);
        refetch.restart();
    }
    function deskName(id) { return wsNames[id] ?? ("Desktop " + id); }
    function isMinimized(a) { return byAddr[a]?.workspace?.name === "special:minimized"; }
    // close into a window (focus + raise, its tile lands on top), or plain close back to the original
    function closeInto(a) {
        if (!a) { close(); return; }
        if (isMinimized(a)) { restore(a); return; }
        activate(a);
    }
    // Enter opens, arrows move, Ctrl/Shift+1..9 moves the selected window to that desktop (0 = a new one),
    // Shift+Left/Right to the previous/next desktop of its screen, Shift+Up/Down to the previous/next screen,
    // Del closes it, Ctrl+A toggles all screens, Tab steps in reading order, typing searches windows in Spotlight
    // Shift+digit gives the shifted symbol (layout dependent): use the key position (evdev + 8) instead
    function digitOf(ev) {
        const sc = ev.nativeScanCode ?? 0;
        if (sc >= 10 && sc <= 19) return (sc - 9) % 10;
        if (ev.key >= Qt.Key_0 && ev.key <= Qt.Key_9) return ev.key - Qt.Key_0;
        return -1;
    }
    function handleKey(ev) {
        if (mode === "switch") { switchKey(ev); return; }
        if (mode !== "mc") return;
        // closed or on its way out: a late letter is for the window that was chosen, it must not open a search
        if (!searching && (!shown || target === 0 && !tracking)) { ev.accepted = true; return; }
        const k = ev.key, ctrl = !!(ev.modifiers & Qt.ControlModifier), shift = !!(ev.modifiers & Qt.ShiftModifier);
        const digit = digitOf(ev);
        ev.accepted = true;
        if (searching) {     // all of it is for the search, not for the windows any more
            if (ev.isAutoRepeat && k !== Qt.Key_Backspace) return;      // after a short stall Qt repeats a letter that is long up
            if (k === Qt.Key_Return || k === Qt.Key_Enter) searchKey("\n");
            else if (k === Qt.Key_Backspace) searchKey("\b");
            else if (!ctrl && !(ev.modifiers & (Qt.AltModifier | Qt.MetaModifier)) && /^[^\x00-\x1f\x7f]+$/.test(ev.text ?? "")) searchKey(ev.text);
            return;
        }
        if (k === Qt.Key_Return || k === Qt.Key_Enter) {
            const h = highlighted() || (clients.length ? clients[clients.length - 1].address : "");
            closeInto(h);
        }
        // Ctrl/Shift+1..9: to Desktop N (the number on its badge, as Super+N); one not in the strip, or 0: a new desktop
        else if ((ctrl || shift) && digit >= 0) moveSel(digit);
        else if (shift && k === Qt.Key_Left) stepSel("desk", -1);
        else if (shift && k === Qt.Key_Right) stepSel("desk", 1);
        else if (shift && k === Qt.Key_Up) stepSel("screen", -1);
        else if (shift && k === Qt.Key_Down) stepSel("screen", 1);
        else if (k === Qt.Key_Delete) closeSel();
        else if (k === Qt.Key_F2) renameWs = activeWs;
        else if (k === Qt.Key_A && ctrl) setAllScreens(!allScreens);
        else if (k === Qt.Key_Right) kbdMove(1, 0);
        else if (k === Qt.Key_Left) kbdMove(-1, 0);
        else if (k === Qt.Key_Down) kbdMove(0, 1);
        else if (k === Qt.Key_Up) kbdMove(0, -1);
        else if (k === Qt.Key_Tab) kbdStep(1);
        else if (k === Qt.Key_Backtab) kbdStep(-1);
        // Home / End select the first / last window in reading order (GNOME overview, list keys)
        else if (k === Qt.Key_Home || k === Qt.Key_End) { const o = readingOrder(); if (o.length) kbdSel = o[k === Qt.Key_Home ? 0 : o.length - 1]; }
        // type to search (GNOME / Plasma overview): a printable key hands over to Spotlight's window search
        else if (!ctrl && !(ev.modifiers & (Qt.AltModifier | Qt.MetaModifier)) && /^[^\s\x00-\x1f\x7f]$/.test(ev.text ?? "")) typeToSearch(ev.text);
        else ev.accepted = false;
    }
    function typeToSearch(t) {
        lastSearch = ""; searchEnter = false; searchOver = false; searching = true;
        searchKey(t);
        springing = false; tracking = false; target = 0;
        fading = true; fadeAnim.restart();                   // fade out (no fly-back), Spotlight takes over
        searchLimit.restart();
    }
    // the keys come here until Spotlight has the keyboard: this layer stays that long, unseen after its fade
    function searchKey(t) {
        if (searchEnter) return;
        if (t === "\n") searchEnter = true;
        else lastSearch = t === "\b" ? lastSearch.replace(/[\s\S]$/u, "") : lastSearch + t;
        if (!searchCall.running) searchCall.send();
    }
    // Spotlight has it (every key before that is here already) and knows all of it
    function searchDone() {
        if (searching && fadeOpacity === 0 && searchOver && !searchCall.running) finish();
    }
    property string lastSearch: ""
    property bool searchEnter: false
    property bool searching: false
    property bool searchKeys: false      // this layer has the keyboard
    property bool searchOver: false      // and Spotlight took it: it must not come back here with the pointer
    onSearchKeysChanged: if (searchKeys) switchKeys = false; else if (searching) { searchOver = true; if (!searchCall.running) searchCall.send(); }
    Timer { id: searchLimit; interval: 1500; onTriggered: if (root.searching) root.finish() }
    Process { // one after the other, each with everything typed so far
        id: searchCall
        property string sent: ""
        readonly property string all: root.lastSearch + (root.searchEnter ? "\n" : "") + (root.searchOver ? "\t" : "")
        function send() {
            sent = all;
            command = ["timeout", "3", "qs", "-c", "spotlight", "ipc", "call", "--", "spotlight", "search", root.lastSearch, root.searchEnter, root.searchOver];
            running = true;
        }
        onExited: code => {
            if (code !== 0) {
                Quickshell.execDetached([Quickshell.env("HOME") + "/.local/bin/nexus-do", "--say", "Couldn't search the windows", "Spotlight didn't answer."]);
                if (root.searching) root.finish();
            } else if (sent !== all) send();
            else root.searchDone();
        }
    }
    function kbdStep(dir) {
        if (mode !== "mc") return;
        // reading order of the tiles: rows top to bottom, left to right
        const order = readingOrder();
        if (!order.length) return;
        let i = order.indexOf(kbdSel || hitTest());
        kbdSel = order[i < 0 ? (dir > 0 ? 0 : order.length - 1) : (i + dir + order.length) % order.length];
    }
    property real tBegin: 0
    property bool swapped: false
    property var openTimes: ({})     // last opening: ms until the data and the first visible frame, how far the fingers were
    property bool firstMoveLogged: true
    property bool downClosed: false   // the swipe down that is under way found Mission Control open and closes it
    function gestureBegin() {
        if (fading || mode === "switch") return;
        tBegin = Date.now(); firstMoveLogged = false;
        springing = false;
        if (!shown) { prepare(); trackMode = "open"; trackBaseP = 0; target = 1; }
        else { trackMode = (target === 1 || p > 0.5) ? "close" : "open"; trackBaseP = p; }
        closeTo = "";
        if (trackMode === "close") {
            closeTo = highlighted();
            if (debug) console.log("mission: close target", closeTo, "kbd", kbdSel, "ptr", ptrIn, ptrPos.x, ptrPos.y, "hoverAddr", hoverAddr, "title", byAddr[closeTo]?.title);
            // it morphs back into the full window on top of the others while the fingers move
            if (closeTo && !isMinimized(closeTo)) clickedAddr = closeTo;
        }
        trackTarget = p;
        tracking = true;
        trackSamples = [];
        lastDy = 0; updates = 0;
    }
    function gestureUpdate(dy) {
        if (!tracking) return;
        lastDy = dy; updates++;
        const d = -dy / gestureDistance; // up = positive
        let np = trackBaseP + d;
        // rubber-band past the ends
        if (np > 1) np = 1 + (np - 1) * 0.15;
        if (np < 0) np = np * 0.15;
        np = Math.max(-0.05, Math.min(1.1, np));
        const now = Date.now();
        trackSamples = trackSamples.concat([{ t: now, p: np }]).filter(s => now - s.t < 100);
        trackTarget = Math.max(0, np);
        // before the first visible frame p stays at 0: the windows leave from their real places and catch up with
        // the fingers (FrameAnimation above), instead of appearing half way
    }
    property real lastDy: 0
    property int updates: 0
    function gestureEnd(cancelled) {
        if (!tracking) return;
        tracking = false;
        if (debug) console.log("mission: gesture end", trackMode, "dy", lastDy, "updates", updates, "p", p.toFixed(3), "cancelled", cancelled);
        let v = 0;
        const s = trackSamples;
        if (s.length >= 2) {
            const dt = (s[s.length - 1].t - s[0].t) / 1000;
            if (dt > 0.008) v = (s[s.length - 1].p - s[0].p) / dt;
        }
        // use the real finger travel too: a fast swipe can end before the window captures are in,
        // and loading them may reset trackTarget, which would wrongly decide "not far enough"
        const travelled = trackBaseP + (-lastDy / gestureDistance);
        const projected = Math.max(trackTarget, trackMode === "open" ? travelled : trackTarget) + v * 0.18;
        let goOpen = projected > 0.5;
        if (cancelled) goOpen = trackMode === "close";
        if (trackMode === "open" && travelled < 0.15 && v <= 0 && !cancelled) goOpen = false;
        target = goOpen ? 1 : 0;
        vel = Math.max(-8, Math.min(8, v));
        if (trackMode === "close") {
            const a = closeTo; closeTo = "";
            if (goOpen) { clickedAddr = ""; }                      // cancelled: nothing changes
            else if (a && isMinimized(a)) { springing = false; target = 1; restore(a); return; }
            else if (a) { focusAfter = a; focusHold(a); }
        }
        if (!goOpen && p <= 0.003) { finish(); return; }
        springing = true;
    }

    Connections {
        target: Hyprland
        function onRawEvent(ev) {
            if (ev.name === "custom") {
                const d = ev.data;
                if (d.startsWith("mini:")) { root.flightEvent(d); return; }
                if (!d.startsWith("mc:")) return;
                if (d === "mc:toggle") root.toggle();
                else if (d === "mc:app") root.toggleApp();
                else if (d === "mc:open") root.open();
                else if (d === "mc:close") root.close();
                else if (d === "mc:switch:close") root.switchKeys = true;
            else if (d.startsWith("mc:switch:open:")) root.switchOpen(d.slice(15));
                else if (d.startsWith("mc:switch:at:")) { if (root.mode === "switch") root.selAddr = d.slice(13); }
                else if (d.startsWith("mc:switch:key:")) root.switchKey({ key: { up: Qt.Key_Up, down: Qt.Key_Down, close: Qt.Key_Delete }[d.slice(14)] });
                else if (d === "mc:switch:done" || d === "mc:switch:none" || d === "mc:switch:cancel" && root.switchOwn) root.switchEnd(d.slice(10));
                else if (d === "mc:switch:next") root.switchStep(1);
                else if (d === "mc:switch:prev") root.switchStep(-1);
                else if (d === "mc:switch:app:next") root.switchStep(1, true);
                else if (d === "mc:switch:app:prev") root.switchStep(-1, true);
                else if (d === "mc:switch:commit") root.switchCommit();
                else if (d === "mc:switch:cancel") root.switchCancel();
                else if (d === "mc:begin") root.gestureBegin();
                else if (d === "mc:down") { root.downClosed = root.shown; if (root.shown) root.gestureBegin(); }
                else if (d === "mc:desktop") { if (!root.downClosed) root.hyprLua("if NXG and NXG.show_desktop then NXG.show_desktop() end"); }
                else if (d.startsWith("mc:update:")) root.gestureUpdate(parseFloat(d.slice(10)));
                else if (d.startsWith("mc:end")) root.gestureEnd(d.endsWith("true"));
                return;
            }
            if (!root.shown) return;
            if (["openwindow", "closewindow", "movewindowv2", "minimized", "changefloatingmode", "createworkspacev2", "destroyworkspacev2", "renameworkspace", "moveworkspacev2", "workspacev2"].includes(ev.name))
                refetch.restart();
        }
    }

    IpcHandler {
        target: "mission"
        function toggle(): void { root.toggle(); }
        function open(): void { root.open(); }
        function close(): void { root.close(); }
        // for testing finger tracking without a touchpad: phase = begin|update|end, value = accumulated dy
        function gesture(phase: string, value: string): void {
            if (phase === "begin") root.gestureBegin();
            else if (phase === "update") root.gestureUpdate(parseFloat(value));
            else root.gestureEnd(value === "true");
        }
        function state(): string {
            return JSON.stringify({ openTimes: root.openTimes, shown: root.shown, ready: root.ready, p: root.p, target: root.target, mode: root.mode,
                                    sel: root.selAddr, lastSearch: root.lastSearch, mru: root.mru, minimized: root.minimized.map(c => c.address), minGrid: root.minGrid,
                                    tracking: root.tracking, windows: root.clients.map(c => c.address),
                                    grid: root.grid, desktops: root.workspaces, active: root.activeWs, kbdSel: root.kbdSel,
                                    noBarRules: root.noBarRules.map(r => [r.cls?.source ?? null, r.title?.source ?? null]), allScreens: root.allScreens, screen: root.mon?.name ?? "", deskDrag: root.deskDrag, deskDropTarget: root.deskDropTarget, dropTarget: root.dropTarget,
                                    dropScreen: root.dropScreen, dragAddr: root.dragAddr, otherScreens: root.otherScreens.map(m => m.name), lastDrop: root.lastDrop });
        }
        // click helpers for automated tests
        function clickWindow(addr: string): void { root.activate(addr); }
        function clickDesktop(id: int): void { root.gotoWs(id); }
        function dropOnDesktop(addr: string, id: int): void { root.moveTo(addr, id); }
        // the same handler a pointer drop runs. target: a desktop id ("4"), a screen name ("RDP-1"),
        // "new" (new desktop on the screen Mission Control is on) or "new:<screen>"
        function testDrop(addr: string, target: string): string {
            const t = /^-?\d+$/.test(target) ? { ws: parseInt(target) }
                    : target === "new" ? { add: root.mon?.name ?? "" }
                    : target.startsWith("new:") ? { add: target.slice(4) }
                    : { mon: target };
            return root.dropWindow(addr, t);
        }
        // pointer path without a pointer: drop at content coordinates (x, y), hit-tested like a real drag (outside
        // the screen = onto the screen there)
        // mid-drag state without a pointer: the card is "held" at content (x, y)
        function testDrag(addr: string, x: real, y: real): string { root.dragAddr = addr; root.dragOver(addr, x, y); return JSON.stringify({ dropTarget: root.dropTarget, dropScreen: root.dropScreen }); }
        function testDropAt(addr: string, x: real, y: real): string { return root.dragEnd(addr, x, y) || "no target at " + x + "," + y; }
        // centre of a strip tile in content coordinates: "ws:4", "new", "screen:RDP-1"
        function tileCenter(which: string): string {
            const t = which.startsWith("ws:") ? { ws: parseInt(which.slice(3)) } : which === "new" ? { add: "" } : { mon: which.slice(7) };
            const tile = root.tileFor(t);
            if (!tile) return "";
            const p = tile.mapToItem(root.contentItem, tile.width / 2, tile.height / 2);
            return Math.round(p.x) + "," + Math.round(p.y);
        }
        function plus(): void { root.addDesktop(); }
        function closeDesktop(id: int): void { root.closeDesktop(id); }
        function renameDesktop(id: int, name: string): void { root.renameDesktop(id, name); }
        function restore(addr: string): void { root.restore(addr); }
        function key(name: string): void {
            const map = { left: Qt.Key_Left, right: Qt.Key_Right, up: Qt.Key_Up, down: Qt.Key_Down, del: Qt.Key_Delete, a: Qt.Key_A, enter: Qt.Key_Return, home: Qt.Key_Home, end: Qt.Key_End, f2: Qt.Key_F2,
                          "0": Qt.Key_0, "1": Qt.Key_1, "2": Qt.Key_2, "3": Qt.Key_3, "4": Qt.Key_4, "5": Qt.Key_5, "6": Qt.Key_6, "7": Qt.Key_7, "8": Qt.Key_8, "9": Qt.Key_9 };
            const parts = name.split("+");
            const k = map[parts.pop()];
            const mods = (parts.includes("ctrl") ? Qt.ControlModifier : 0) | (parts.includes("shift") ? Qt.ShiftModifier : 0);
            const last = name.split("+").pop();
            // a letter also carries its text, like a real key press (plain "a" types to search, "ctrl+a" toggles all screens)
            if (k !== undefined) root.handleKey({ key: k, modifiers: mods, nativeScanCode: 0, text: last.length === 1 && !(mods & Qt.ControlModifier) ? last : "", accepted: false });
            else if (last.length === 1) root.handleKey({ key: 0, modifiers: mods, nativeScanCode: 0, text: last, accepted: false });
        }
        function swapDesktops(a: int, b: int): void { root.swapDesktops(a, b); }
        function allScreens(on: bool): void { root.setAllScreens(on); }
        function select(addr: string): void { root.kbdSel = addr; }
    }

    // ---------------- the overlays: one per screen ----------------
    // One pre-mapped layer surface per screen (Variants over Quickshell.screens, as in DankMaterialShell's
    // HyprlandOverview, MIT): the screen you're on gets the interactive Mission Control, every other screen
    // spreads its own current desktop and is a drop target (drag a card off the edge of your screen onto it).
    // Screens coming and going create / destroy their overlay, so nothing ever has to be re-targeted
    // (a re-targeted surface needs ~270 ms to map, too slow for a gesture).
    property string primaryName: ""   // screen of the interactive overlay: the focused one when opening
    property var offScreens: []       // outputs with DPMS off (lid closed / screen blanked), from the open-time fetch
    // a panel that was off came back (lid opened, screen woke): Hyprland sends no event for DPMS, so while any
    // screen is off ask for the monitor list every 30 s (one socket request, no process) and re-map its idle
    // overlay in the background; otherwise the first open after waking maps a new surface (~450 ms)
    function recheckOff() {
        if (root.offScreens.length === 0 || root.shown) return
        const off = Hyprland.monitors.values.filter(m => m.lastIpcObject?.dpmsStatus === false).map(m => m.name)
        if (off.join() !== root.offScreens.join()) root.offScreens = off
    }
    Timer {
        interval: 30000; repeat: true
        running: root.offScreens.length > 0 && !root.shown
        onTriggered: { root.recheckOff(); Hyprland.refreshMonitors() }
    }
    // lid switches rewrite nexus-displays-status.json (hypr displays.lua NXD.status; the lid is the only
    // DPMS source unless Settings > Power sets a screen-off time): look again right then, and poll only every 30 s as
    // a safety net
    FileView {
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/nexus-displays-status.json"
        watchChanges: true
        printErrors: false
        onFileChanged: { lidLook.restart(); lidLookLate.restart() }
    }
    Timer { id: lidLook; interval: 700; onTriggered: { Hyprland.refreshMonitors(); offCheck.restart() } }
    Timer { id: lidLookLate; interval: 2500; onTriggered: { Hyprland.refreshMonitors(); offCheck.restart() } }
    Timer { id: offCheck; interval: 400; onTriggered: root.recheckOff() } // after the refresh answered
    property Item contentItem: null   // that overlay's content / strip rows (used by the drop logic)
    property Item deskRowItem: null
    property Item screenRowItem: null
    function pickPrimary() {
        const f = Hyprland.focusedMonitor?.name ?? "";
        primaryName = Quickshell.screens.some(s => s.name === f) ? f : (Quickshell.screens[0]?.name ?? "");
    }
    Variants {
        model: Quickshell.screens
        PanelWindow {
            id: win
            required property var modelData
            readonly property bool primary: modelData.name === root.primaryName
            readonly property var smon: root.monByName(modelData.name)
            onPrimaryChanged: if (primary) win.claim()
            Component.onCompleted: if (primary) win.claim()
            function claim() { root.contentItem = content; root.deskRowItem = deskRow; root.screenRowItem = screenRow; }
            // Mapping a fullscreen layer surface costs ~270ms before its first frame, far too slow for a
            // gesture that must move on its first update. So the surface stays mapped, but while closed it
            // sits on the BACKGROUND layer (underneath the shell's wallpaper, so nothing of it can ever be
            // seen), renders nothing (content hidden, Qt goes idle), takes no input and no keyboard.
            // Exception (smoke layers:stray-overlays): on an output whose panel is off, the compositor sends no
            // frame callbacks, so Qt stops committing and the double-buffered Overlay -> Background change never
            // lands (reproduced: level 3 for as long as the panel stays off). A hidden window there is unmapped
            // instead; destroying the surface needs no commit. Nobody can gesture on a screen that is off.
            readonly property bool flying: root.flights.some(f => f.screen === modelData.name)
            visible: root.shown || !root.offScreens.includes(modelData.name)
            screen: modelData
            color: "transparent"
            anchors { top: true; left: true; bottom: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            mask: root.shown && !root.searching && !(root.mode === "switch" && root.fading) ? null : noInput
            Region { id: noInput }
            WallHold { id: wallHold; wallpaper: root.wallpaper; zoom: root.parallaxZoom }
            WlrLayershell.layer: root.shown || flying ? WlrLayer.Overlay : WlrLayer.Background
            WlrLayershell.namespace: "mission"
            WlrLayershell.keyboardFocus: root.shown && win.primary && !root.letGo ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            Binding { target: root; property: "searchKeys"; when: win.primary; value: content.Window.active }
            Connections {
                target: content.Window.window
                function onFrameSwapped() {
                    if (win.primary && root.shown && !root.swapped && root.warmed) {
                        root.swapped = true;
                        root.openTimes = { data: root.openTimes.data, visible: Date.now() - root.t0, finger: root.trackTarget };
                        if (root.debug) console.log("mission: first visible frame", Date.now() - root.t0, "ms after open, p", root.p.toFixed(3));
                    }
                }
            }
            Item {
                id: content
                anchors.fill: parent
                opacity: !root.ready ? (root.rehearsal ? 0.004 : 0) : root.warmed ? root.fadeOpacity : 0.004
                visible: (root.shown || root.rehearsal) && win.primary && root.mode === "mc"
                focus: win.primary && root.mode === "mc"
                // a11y (as the bar, dock and Spotlight): cards, desktops and buttons have names, and the window the
                // keyboard is on is announced, since keyboard focus itself stays on this item
                Accessible.role: Accessible.Pane
                Accessible.name: "Mission Control"
                Accessible.description: "Type to search windows"
                Accessible.focusable: true
                readonly property string a11yCur: {
                    const a = win.primary && root.shown && root.mode === "mc" ? root.kbdSel : "";
                    return a && root.byAddr[a] ? root.a11yWindow(root.byAddr[a]) : "";
                }
                onA11yCurChanged: if (a11yCur.length > 0) Accessible.announce(a11yCur)
                Keys.onEscapePressed: root.holding ? root.giveUp() : root.close()   // back to the original window
                Keys.onPressed: ev => root.handleKey(ev)
                // pointer position for hit-testing (valid from the pointer-enter, no motion needed)
                HoverHandler {
                    onPointChanged: root.ptrPos = point.position
                    onHoveredChanged: { root.ptrIn = hovered; if (hovered) root.ptrPos = point.position; }
                }

                readonly property real pp: Math.max(0, root.p)
                readonly property real pc: Math.min(1, pp)
                readonly property int reservedTop: root.mon?.reserved?.[1] ?? 0

                // --- background: sharp wallpaper (matches desktop at p=0) -> blurred + dimmed
                Backdrop { anchors.fill: parent; wall: wallHold; m: root.mon; ws: root.activeWs; pc: content.pc }

                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onClicked: root.close()
                }

                // --- desktops strip: live thumbnails, cookie marker on the current desktop, "+", drag a desktop
                //     onto another to swap their contents (reorder), drag a window card onto a desktop to move it
                Item {
                    id: strip
                    width: parent.width
                    height: root.stripH
                    y: -root.stripH * (1 - content.pc)
                    opacity: content.pc
                    Row {
                        id: stripRow
                        anchors.centerIn: parent
                        anchors.verticalCenterOffset: 6
                        spacing: 24
                        // many desktops / screens: shrink to fit (clear of the screen chip on the right)
                        readonly property real avail: strip.width - 2 * (root.sidePad + (allChip.visible ? allChip.width + 16 : 0))
                        scale: Math.min(1, avail / Math.max(1, implicitWidth))
                        Row {
                            id: deskRow
                            spacing: 18
                            Accessible.role: Accessible.PageTabList
                            Accessible.name: "Desktops"
                            Repeater {
                                // ScriptModel keeps the delegates of unchanged desktops (a plain array re-creates every
                                // tile, and its thumbnails, on each refetch, also in the middle of a drag)
                                model: ScriptModel { values: root.workspaces }
                                delegate: Item {
                                    id: desk
                                    required property int modelData
                                    required property int index
                                    readonly property int dropWs: modelData
                                    readonly property Item frame: deskFrame
                                    readonly property bool isActive: modelData === root.activeWs
                                    readonly property bool hot: root.dropTarget === modelData || root.deskDropTarget === modelData
                                                                || root.pulseWs === modelData || (deskMouse.containsMouse && !dragging)
                                    readonly property real st: root.stag(content.pc, index, root.workspaces.length + 1)
                                    property bool dragging: false
                                    property real ddx: 0
                                    property real ddy: 0
                                    width: 176; height: 99 + 30
                                    z: dragging ? 50 : 0
                                    Accessible.role: Accessible.PageTab
                                    Accessible.name: deskText.text.replace(/\s+/g, " ") + (deskText.topCl ? "" : ", empty")
                                    Accessible.selectable: true
                                    Accessible.selected: isActive
                                    Accessible.onPressAction: root.gotoWs(modelData)
                                    opacity: st
                                    transform: Translate { x: desk.ddx; y: desk.ddy - 18 * (1 - desk.st) }
                                    // let go beside a desktop, or given up: it glides home instead of jumping there
                                    Behavior on ddx { enabled: !desk.dragging; Anim { type: Anim.StandardSmall; baseDuration: 220 } }
                                    Behavior on ddy { enabled: !desk.dragging; Anim { type: Anim.StandardSmall; baseDuration: 220 } }

                                    Rectangle {
                                        id: deskFrame
                                        width: 176; height: 99
                                        radius: 12
                                        color: "transparent"
                                        border.width: desk.hot ? 3 : desk.isActive ? 2 : 1
                                        border.color: desk.hot || desk.isActive ? root.colPrimary : Qt.rgba(root.colOnSurface.r, root.colOnSurface.g, root.colOnSurface.b, 0.18)
                                        scale: desk.dragging ? 0.92 : 1
                                        Behavior on scale { enabled: !Tokens.reduceMotion; Anim { type: Anim.StandardSmall; baseDuration: 180 } }
                                        Behavior on border.width { Anim { type: Anim.FastEffects } }
                                        ClippingRectangle {
                                            anchors.fill: parent
                                            anchors.margins: deskFrame.border.width
                                            radius: 10
                                            color: root.colSurface
                                            Image {
                                                anchors.fill: parent
                                                autoTransform: true // a photo held upright, as on the desktop
                                                source: root.wallpaper
                                                fillMode: Image.PreserveAspectCrop
                                                sourceSize: Qt.size(320, 180)
                                            }
                                            MiniDesk {
                                                anchors.fill: parent
                                                wsId: desk.modelData
                                                dm: root.monOf(desk.modelData)
                                            }
                                        }
                                        MouseArea {
                                            id: deskMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: desk.dragging ? Qt.ClosedHandCursor : Qt.PointingHandCursor
                                            property point start
                                            property bool moved: false
                                            property bool gaveUp: false
                                            function giveUp() {
                                                if (!desk.dragging) return;
                                                gaveUp = true;
                                                desk.dragging = false; desk.ddx = 0; desk.ddy = 0; root.deskDrag = -1; root.deskDropTarget = -1;
                                            }
                                            Connections { target: root; enabled: desk.dragging; function onGiveUp() { deskMouse.giveUp(); } }
                                            Component.onDestruction: giveUp() // the desktop went away in the hand
                                            onCanceled: giveUp()
                                            acceptedButtons: Qt.LeftButton | Qt.RightButton // a right click is taken here and does nothing: it fell through and closed Mission Control
                                            onPressed: ev => {
                                                if (pressedButtons !== ev.button) { giveUp(); return; }
                                                start = mapToItem(null, ev.x, ev.y); moved = false; gaveUp = false;
                                            }
                                            onPositionChanged: ev => {
                                                if (!pressed || gaveUp || !(pressedButtons & Qt.LeftButton)) return;
                                                const q = mapToItem(null, ev.x, ev.y);
                                                const dx = q.x - start.x, dy = q.y - start.y;
                                                if (!desk.dragging && Math.abs(dx) + Math.abs(dy) > 10 && root.workspaces.length > 1) {
                                                    desk.dragging = true; root.deskDrag = desk.modelData; moved = true;
                                                }
                                                if (desk.dragging) {
                                                    desk.ddx = dx; desk.ddy = dy;
                                                    // hit-test the strip under the pointer (the dragged desk moves by a transform)
                                                    const r = deskRow.mapFromItem(null, q.x, q.y); // not from here: ddx has just moved this item under the pointer
                                                    let hit = -1;
                                                    for (let ci = 0; ci < deskRow.children.length; ci++) {
                                                        const ch = deskRow.children[ci];
                                                        if (ch !== desk && ch.modelData !== undefined && r.x >= ch.x && r.x <= ch.x + ch.width && r.y >= ch.y - 20 && r.y <= ch.y + ch.height + 20) hit = ch.modelData;
                                                    }
                                                    root.deskDropTarget = hit;
                                                }
                                            }
                                            onReleased: ev => {
                                                if (!desk.dragging || ev.button !== Qt.LeftButton) return;
                                                const t = root.deskDropTarget;
                                                desk.dragging = false; desk.ddx = 0; desk.ddy = 0;
                                                root.deskDrag = -1; root.deskDropTarget = -1;
                                                if (t > 0 && t !== desk.modelData) root.swapDesktops(desk.modelData, t);
                                            }
                                            onClicked: ev => { if (!moved && ev.button === Qt.LeftButton) root.gotoWs(desk.modelData); } // the right button only gives a drag up
                                        }
                                        // close button (top-left, on hover) closes the desktop; never the last one
                                        Item {
                                            id: deskClose
                                            readonly property bool show: (deskMouse.containsMouse || closeMouse.containsMouse)
                                                                         && root.allWsIds.filter(x => root.wsMon[x] === root.wsMon[desk.modelData]).length > 1
                                                                         && root.dragAddr === "" && root.deskDrag < 0
                                            x: -8; y: -8; width: 22; height: 22
                                            z: 10
                                            opacity: show ? 1 : 0
                                            scale: show ? 1 : 0.6
                                            visible: opacity > 0
                                            Accessible.role: Accessible.Button
                                            Accessible.name: "Close " + root.deskName(desk.modelData)
                                            Accessible.onPressAction: root.closeDesktop(desk.modelData)
                                            Behavior on opacity { Anim { type: Anim.FastEffects } }
                                            Behavior on scale { Anim { type: Anim.StandardSmall; baseDuration: 120 } }
                                            Rectangle {
                                                anchors.fill: parent; radius: 11
                                                color: closeMouse.containsMouse ? root.colError : root.colSurfaceHigh
                                                border.width: 1
                                                border.color: Qt.rgba(root.colOnSurface.r, root.colOnSurface.g, root.colOnSurface.b, 0.18)
                                                Behavior on color { CAnim { baseDuration: 120 } }
                                                Text {
                                                    anchors.centerIn: parent
                                                    text: "close"
                                                    font.family: Tokens.font.icon
                                                    font.pixelSize: 15
                                                    font.weight: Font.DemiBold
                                                    color: closeMouse.containsMouse ? root.colOnError : root.colOnSurface
                                                }
                                            }
                                            MouseArea {
                                                id: closeMouse
                                                anchors.fill: parent; anchors.margins: -3
                                                hoverEnabled: true
                                                enabled: deskClose.visible
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: root.closeDesktop(desk.modelData)
                                            }
                                        }
                                    }
                                    // label: desktop number in a cookie (filled = the desktop you're on), then its name,
                                    // on a flat surface box so it reads on any wallpaper in dark and light
                                    Rectangle {
                                        anchors.centerIn: deskLabel
                                        width: deskLabel.width + 14; height: 26
                                        radius: 8
                                        color: Qt.rgba(root.colSurfaceHigh.r, root.colSurfaceHigh.g, root.colSurfaceHigh.b, 0.88)
                                    }
                                    Row {
                                        id: deskLabel
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        anchors.bottom: parent.bottom
                                        anchors.bottomMargin: 2
                                        spacing: 6
                                        Item {
                                            width: 22; height: 22
                                            anchors.verticalCenter: parent.verticalCenter
                                            Cookie {
                                                anchors.fill: parent
                                                lobes: 9
                                                fill: desk.isActive ? root.colPrimary : Qt.rgba(root.colOnSurface.r, root.colOnSurface.g, root.colOnSurface.b, 0.14)
                                                rotation: desk.isActive ? 0 : -20
                                                Behavior on rotation { enabled: !Tokens.reduceMotion; Anim { type: Anim.FastSpatial } }
                                            }
                                            Text {
                                                anchors.centerIn: parent
                                                text: desk.modelData
                                                color: desk.isActive ? root.colOnPrimary : root.colOnSurface
                                                font.family: Tokens.font.main; font.pixelSize: Math.round(Tokens.pixelSize.smallest * 1.1); font.weight: Font.Bold
                                            }
                                        }
                                        Text {
                                            id: deskText
                                            anchors.verticalCenter: parent.verticalCenter
                                            // macOS: "Desktop 1": the desktop's name, else "Desktop N", then the app in
                                            // front on it; an empty desktop simply has no app part (never the word "Empty")
                                            readonly property var topCl: root.allClients.filter(c => c.workspace.id === desk.modelData)
                                                                           .sort((a, b) => a.focusHistoryID - b.focusHistoryID)[0]
                                            visible: root.renameWs !== desk.modelData
                                            text: root.deskName(desk.modelData)
                                                  + (topCl ? "  ·  " + root.appNameFor(topCl) : "")
                                                  + (root.allScreens && Object.keys(root.monsById).length > 1 ? "  ·  " + root.screenLabel(root.monByName(root.wsMon[desk.modelData] ?? "")) : "")
                                            textFormat: Text.PlainText
                                            opacity: topCl ? 1 : 0.75
                                            elide: Text.ElideRight
                                            width: Math.min(implicitWidth, 160)
                                            color: root.colOnSurface
                                            font.family: Tokens.font.main; font.pixelSize: Tokens.pixelSize.smaller; font.weight: desk.isActive ? Font.DemiBold : Font.Normal
                                            // double click names the desktop
                                            MouseArea {
                                                anchors.fill: parent; anchors.margins: -4
                                                onDoubleClicked: root.renameWs = desk.modelData
                                            }
                                        }
                                        Loader {
                                            active: root.renameWs === desk.modelData
                                            visible: active
                                            anchors.verticalCenter: parent.verticalCenter
                                            sourceComponent: Rectangle {
                                                width: 140; height: 22; radius: 6
                                                color: root.colSurfaceHigh
                                                border.width: 1; border.color: root.colPrimary
                                                Keys.onPressed: ev => ev.accepted = true    // nothing falls through to the window keys
                                                TextInput {
                                                    id: nameInput
                                                    property bool ended: false
                                                    function end(save) {
                                                        if (ended) return;
                                                        ended = true;
                                                        if (save) root.renameDesktop(desk.modelData, text); else root.renameWs = 0;
                                                        content.forceActiveFocus();
                                                    }
                                                    anchors.fill: parent; anchors.leftMargin: 7; anchors.rightMargin: 7
                                                    verticalAlignment: TextInput.AlignVCenter
                                                    clip: true
                                                    maximumLength: 40
                                                    text: root.deskName(desk.modelData)
                                                    color: root.colOnSurface
                                                    selectionColor: root.colPrimary; selectedTextColor: root.colOnPrimary
                                                    font.family: Tokens.font.main; font.pixelSize: Tokens.pixelSize.smaller
                                                    Accessible.role: Accessible.EditableText
                                                    Accessible.name: "Desktop name"
                                                    Component.onCompleted: { forceActiveFocus(); selectAll(); }
                                                    onActiveFocusChanged: if (!activeFocus) end(true)
                                                    // every key belongs to the field while it is open
                                                    Keys.onPressed: ev => {
                                                        if (ev.key === Qt.Key_Escape) { end(false); ev.accepted = true; }
                                                        else if (ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter || ev.key === Qt.Key_Tab) { end(true); ev.accepted = true; }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                            // "+" add desktop (also a drop target: drop a window here to put it on a new desktop)
                            Item {
                                id: plusItem
                                readonly property int dropWs: 0
                                readonly property Item frame: plusBox
                                width: 99; height: 129
                                Accessible.role: Accessible.Button
                                Accessible.name: "New desktop"
                                Accessible.onPressAction: root.addDesktop()
                                readonly property real st: root.stag(content.pc, root.workspaces.length, root.workspaces.length + 1)
                                opacity: st
                                transform: Translate { y: -18 * (1 - plusItem.st) }
                                Rectangle {
                                    id: plusBox
                                    width: 99; height: 99
                                    radius: 12
                                    readonly property bool hot: root.dropTarget === 0 || root.pulseWs === 0 || plusMouse.containsMouse
                                    color: hot ? Qt.tint(root.colSurfaceHigh, Qt.rgba(root.colPrimary.r, root.colPrimary.g, root.colPrimary.b, 0.25)) : Qt.rgba(root.colSurfaceHigh.r, root.colSurfaceHigh.g, root.colSurfaceHigh.b, 0.72)
                                    border.width: hot ? 2 : 1
                                    border.color: hot ? root.colPrimary : Qt.rgba(root.colOnSurface.r, root.colOnSurface.g, root.colOnSurface.b, 0.22)
                                    Behavior on color { CAnim { baseDuration: 120 } }
                                    Text {
                                        anchors.centerIn: parent
                                        text: "add"
                                        color: plusBox.hot ? root.colPrimary : root.colOnSurface
                                        font.family: Tokens.font.icon; font.pixelSize: 34
                                    }
                                    MouseArea {
                                        id: plusMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.addDesktop()
                                    }
                                }
                            }
                        }
                        // --- the other screens: drop a window here to send it to that screen's current desktop
                        //     (all-screens mode shows their desktops in the strip instead, so no screen tiles there)
                        Rectangle {
                            visible: screenRow.visible
                            width: 1; height: 99
                            color: Qt.rgba(root.colOnSurface.r, root.colOnSurface.g, root.colOnSurface.b, 0.12)
                            opacity: content.pc
                        }
                        Row {
                            id: screenRow
                            spacing: 18
                            visible: !root.allScreens && root.otherScreens.length > 0
                            Repeater {
                                model: ScriptModel { values: root.otherScreens.map(m => m.name) }
                                delegate: ScreenTile {}
                            }
                        }
                    }
                    // screen chip: the screen you're on, plus an "all screens" toggle (A)
                    Rectangle {
                        id: allChip
                        anchors.right: parent.right
                        anchors.rightMargin: root.sidePad
                        anchors.top: parent.top
                        anchors.topMargin: 18
                        height: 32
                        width: chipRow.implicitWidth + 8 + 12
                        radius: 8
                        color: Qt.rgba(root.colSurfaceHigh.r, root.colSurfaceHigh.g, root.colSurfaceHigh.b, 0.85)
                        visible: Quickshell.screens.length > 1
                        Row {
                            id: chipRow
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left; anchors.leftMargin: 12
                            spacing: 8
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "desktop_windows"
                                font.family: Tokens.font.icon; font.pixelSize: 17
                                color: root.colOnSurface
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: root.screenLabel(root.mon)
                                textFormat: Text.PlainText
                                font.family: Tokens.font.main; font.pixelSize: Tokens.pixelSize.smaller; font.weight: Font.Medium
                                color: root.colOnSurface
                            }
                            // toggle: filled primary when every screen is shown
                            Rectangle {
                                id: allToggle
                                anchors.verticalCenter: parent.verticalCenter
                                width: 24; height: 24; radius: 6
                                Accessible.role: Accessible.CheckBox
                                Accessible.name: "All screens"
                                Accessible.checkable: true
                                Accessible.checked: root.allScreens
                                Accessible.onPressAction: root.setAllScreens(!root.allScreens)
                                color: root.allScreens ? root.colPrimary
                                     : allMouse.containsMouse ? Qt.rgba(root.colOnSurface.r, root.colOnSurface.g, root.colOnSurface.b, 0.12) : "transparent"
                                Behavior on color { CAnim { baseDuration: 140 } }
                                Text {
                                    anchors.centerIn: parent
                                    text: "select_window"
                                    font.family: Tokens.font.icon; font.pixelSize: 17
                                    color: root.allScreens ? root.colOnPrimary : root.colOnSurface
                                }
                                MouseArea {
                                    id: allMouse
                                    anchors.fill: parent; anchors.margins: -4
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.setAllScreens(!root.allScreens)
                                }
                            }
                        }
                        // tooltip
                        Rectangle {
                            anchors.top: parent.bottom; anchors.topMargin: 8
                            anchors.right: parent.right
                            width: tipText.implicitWidth + 20; height: 26; radius: 8
                            color: root.colSurfaceHigh
                            opacity: allMouse.containsMouse ? 1 : 0
                            visible: opacity > 0
                            Behavior on opacity { Anim { type: Anim.FastEffects } }
                            Text {
                                id: tipText
                                anchors.centerIn: parent
                                text: "Ctrl+A  ·  " + (root.allScreens ? "this screen only" : "all screens")
                                font.family: Tokens.font.main; font.pixelSize: Tokens.pixelSize.smaller
                                color: root.colOnSurface
                            }
                        }
                    }
                }

                // --- windows
                Repeater {
                    model: ScriptModel { values: root.clients.map(c => c.address) }
                    delegate: WindowCard {}
                }

                // an empty desktop says so (GNOME overview / Dashboard empty states), instead of a bare canvas
                Rectangle {
                    readonly property bool empty: root.ready && root.mode === "mc" && root.clients.length === 0 && root.minimized.length === 0
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: Math.round(parent.height * 0.5 - height / 2 + (1 - content.pc) * 40)
                    width: emptyCol.implicitWidth + 48
                    height: emptyCol.implicitHeight + 32
                    radius: Tokens.radius.small
                    color: Qt.rgba(root.colSurfaceHigh.r, root.colSurfaceHigh.g, root.colSurfaceHigh.b, 0.88)
                    visible: opacity > 0
                    opacity: empty ? content.pc : 0
                    Column {
                        id: emptyCol
                        anchors.centerIn: parent
                        spacing: 4
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: "desktop_windows"
                            font.family: Tokens.font.icon; font.pixelSize: Tokens.iconSize.large * 1.6
                            color: Tokens.colSubtext
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: "No windows on this desktop"
                            font.family: Tokens.font.main; font.pixelSize: Tokens.pixelSize.small; font.weight: Font.Medium
                            color: root.colOnSurface
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: root.allClients.some(c => c.workspace.id !== root.activeWs && root.workspaces.includes(c.workspace.id))
                                  ? "Click a desktop above to see its windows" : "Open an app, or click + above to add a desktop"
                            font.family: Tokens.font.main; font.pixelSize: Tokens.pixelSize.smallie
                            color: Tokens.colSubtext
                        }
                    }
                }

                // --- minimized windows (Mission Control mode)
                Text {
                    readonly property var first: root.minimized.length ? root.minGrid[root.minimized[0].address] : null
                    visible: root.mode === "mc" && !!first
                    x: 0; width: parent.width
                    y: (first?.y ?? 0) - 44 + (1 - content.pc) * 160
                    horizontalAlignment: Text.AlignHCenter
                    text: "Minimised"
                    color: root.colOnSurface
                    opacity: content.pc
                    font.family: Tokens.font.main; font.pixelSize: Tokens.pixelSize.smallie; font.weight: Font.DemiBold
                    Rectangle {
                        z: -1
                        anchors.centerIn: parent
                        width: parent.contentWidth + 20; height: 26; radius: 8
                        color: Qt.rgba(root.colSurfaceHigh.r, root.colSurfaceHigh.g, root.colSurfaceHigh.b, 0.88)
                    }
                }
                Repeater {
                    // also in the switcher, unseen: built again after it, they took a new picture of every window each time
                    model: ScriptModel { values: root.minimized.map(c => c.address) }
                    delegate: MinCard {}
                }
            }
            // ---- ALT+Tab
            Loader {
                anchors.fill: parent
                active: root.shown && win.primary && root.mode === "switch"
                focus: active
                sourceComponent: switchC
            }
            // ---- minimize / restore
            Repeater {
                model: ScriptModel { values: root.flights.filter(f => f.screen === win.modelData.name) }
                delegate: flightC
            }
            // another screen while Mission Control is open: its own desktop spread out, and a drop target
            SideView {
                anchors.fill: parent
                wall: wallHold
                visible: root.shown && !win.primary && root.mode === "mc"
                m: win.smon
                screenName: win.modelData.name
            }
        }
    }

    property string hoverAddr: ""
    property var lastPtr: null
    property var kbdPtr: null         // pointer position when the keyboard took the highlight (see the card's onPositionChanged)
    property string focusAfter: ""
    Timer { id: refocus; interval: 40; property string addr: ""; property bool stay: false; onTriggered: addr ? root.focusRaise(addr, stay) : root.focusLast() }

    function toplevelFor(addr) {
        const vals = ToplevelManager.toplevels.values;
        for (let i = 0; i < vals.length; i++) {
            if ("0x" + vals[i].HyprlandToplevel?.address === addr) return vals[i];
        }
        return null;
    }

    // NexusOS cookie: a circle with soft scallops (same shape family as the desktop clock)
    component Cookie: Shape {
        id: ck
        property real lobes: 9
        property real depth: 0.08
        property color fill: root.colPrimary
        preferredRendererType: Shape.CurveRenderer
        readonly property var pts: {
            const n = 90, r = Math.min(width, height) / 2, out = [];
            for (let i = 0; i <= n; i++) {
                const t = i / n * 2 * Math.PI;
                const rr = r * (1 - ck.depth) + r * ck.depth * Math.cos(ck.lobes * t);
                out.push(Qt.point(width / 2 + rr * Math.cos(t), height / 2 + rr * Math.sin(t)));
            }
            return out;
        }
        ShapePath {
            fillColor: ck.fill
            strokeWidth: -1
            PathPolyline { path: ck.pts }
        }
    }

    // friendly screen name for the "Screens" tiles (no connector jargon unless there's nothing better)
    function screenLabel(m) {
        const n = m?.name ?? "";
        if (/^(eDP|LVDS|DSI)/.test(n)) return "Built-in display";
        const r = n.match(/^RDP-(\d+)$/);
        if (r) return "Remote Desktop" + (r[1] === "1" ? "" : " " + r[1]);
        return (m?.model || m?.description || n).trim();
    }

    // the hyprbars title bar as drawn by Hyprland (the real bar is a decoration, not part of the capture).
    // Same spec as ~/.config/hypr/custom/termbar.lua: bar_height (read live), Google Sans Flex 17 px medium
    // title on the left after bar_padding 12, Material Symbols "open_in_full" ("close_fullscreen" while maximised) + "close" in 34 px slots on
    // the right (bar_button_padding 8), NEXUS_BAR colours.
    component FakeBar: Rectangle {
        id: fb
        property string title: ""
        property bool big: false       // maximised
        height: root.barH
        color: root.colBar
        Text {
            anchors.left: parent.left; anchors.leftMargin: 12
            anchors.right: fbButtons.left; anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            text: fb.title
            textFormat: Text.PlainText
            elide: Text.ElideRight
            color: root.colBarText
            font.family: Tokens.font.title; font.pixelSize: Tokens.pixelSize.large; font.weight: Font.Medium
        }
        Row {
            id: fbButtons
            anchors.right: parent.right; anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8
            Repeater {
                model: ["remove", fb.big ? "close_fullscreen" : "open_in_full", "close"]   // termbar.lua: minimize, maximize, close
                Item {
                    required property string modelData
                    width: 34; height: 34
                    Text {
                        anchors.centerIn: parent
                        text: parent.modelData
                        color: root.colBarIcon
                        font.family: Tokens.font.icon; font.pixelSize: 17
                    }
                }
            }
        }
    }

    // another screen while Mission Control is open (not the one you're on): its current desktop spread
    // out the same way, live enough (one capture per open), click a window to go to it, and a drop target
    component SideView: Item {
        id: sv
        property WallHold wall: null
        property var m: null
        property string screenName: ""
        readonly property real pc: Math.min(1, Math.max(0, root.p))
        readonly property int wsId: m?.activeWorkspace?.id ?? -1
        readonly property var wins: m ? root.allClients.filter(c => c.monitor === sv.m.id && c.workspace.id === sv.wsId)
                                               .sort((a, b) => b.focusHistoryID - a.focusHistoryID) : []
        readonly property var gridMap: root.computeGrid(wins, false, m, true)
        readonly property bool hot: root.dropScreen === screenName || root.pulseScreen === screenName
        opacity: !root.ready ? 0 : root.warmed ? root.fadeOpacity : 0.004
        Backdrop { anchors.fill: parent; wall: sv.wall; m: sv.m; ws: sv.wsId; pc: sv.pc }
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: root.close()
        }
        // header: which screen this is (and the drop hint while a window is dragged)
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 40 - 18 * (1 - sv.pc)
            opacity: sv.pc
            width: svLabel.implicitWidth + 28; height: 36
            radius: 12
            color: sv.hot ? root.colPrimaryContainer : Qt.rgba(root.colSurfaceHigh.r, root.colSurfaceHigh.g, root.colSurfaceHigh.b, 0.88)
            Behavior on color { CAnim { baseDuration: 160 } }
            Row {
                id: svLabel
                anchors.centerIn: parent
                spacing: 8
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: sv.hot ? "move_down" : "desktop_windows"
                    font.family: Tokens.font.icon; font.pixelSize: 18
                    color: sv.hot ? root.colOnPrimaryContainer : root.colOnSurface
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.dragAddr !== "" ? "Move to " + root.screenLabel(sv.m) : root.screenLabel(sv.m)
                    textFormat: Text.PlainText
                    font.family: Tokens.font.main; font.pixelSize: Tokens.pixelSize.smallie; font.weight: Font.Medium
                    color: sv.hot ? root.colOnPrimaryContainer : root.colOnSurface
                }
            }
        }
        Repeater {
            model: ScriptModel { values: sv.wins.map(c => c.address) }
            delegate: SideCard { gridMap: sv.gridMap; m: sv.m }
        }
        // drop highlight around the whole screen
        Rectangle {
            anchors.fill: parent; anchors.margins: 10
            radius: 16
            color: "transparent"
            border.width: 3
            border.color: root.colPrimary
            opacity: sv.hot ? 1 : 0
            visible: opacity > 0
            Behavior on opacity { Anim { type: Anim.DefaultEffects } }
        }
    }

    component SideCard: Item {
        id: sc
        required property string modelData
        property var gridMap: ({})
        property var m: null
        readonly property var cl: root.byAddr[modelData] ?? ({ at: [0, 0], size: [1, 1], title: "", class: "", fullscreen: 0 })
        readonly property bool hasBar: root.hasBarFor(cl)
        readonly property real rx: cl.at[0] - (m?.x ?? 0)
        readonly property real ry: cl.at[1] - (m?.y ?? 0) - (hasBar ? root.barH : 0)
        readonly property real rw: Math.max(1, cl.size[0])
        readonly property real rh: cl.size[1] + (hasBar ? root.barH : 0)
        Accessible.role: Accessible.Button
        Accessible.name: root.a11yWindow(cl)
        Accessible.onPressAction: root.activate(modelData)
        readonly property var g: gridMap[modelData]
        readonly property real pp: Math.max(0, root.p)
        readonly property real s: (rw + ((g?.w ?? rw) - rw) * pp) / rw
        readonly property real corner: root.winRadius * (cl.fullscreen ? Math.min(1, pp) : 1)
        x: rx + ((g?.x ?? rx) - rx) * pp
        y: ry + ((g?.y ?? ry) - ry) * pp
        width: rw * s
        height: rh * s
        Rectangle {
            anchors.fill: parent; anchors.margins: -5
            radius: sc.corner * sc.s + 5
            color: "transparent"
            border.width: 3; border.color: root.colPrimary
            opacity: scMouse.containsMouse ? 1 : 0
            Behavior on opacity { Anim { type: Anim.FastEffects } }
        }
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.bottom; anchors.topMargin: 8
            width: Math.min(scTitle.implicitWidth + 20, Math.max(sc.width, 160)); height: 24; radius: 6
            color: Qt.rgba(root.colSurfaceHigh.r, root.colSurfaceHigh.g, root.colSurfaceHigh.b, 0.92)
            opacity: scMouse.containsMouse ? 1 : 0
            Behavior on opacity { Anim { type: Anim.FastEffects } }
            Text {
                id: scTitle
                anchors.centerIn: parent; width: parent.width - 20
                horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                text: root.labelFor(sc.cl, sc.hasBar)
                textFormat: Text.PlainText
                color: root.colOnSurface
                font.family: Tokens.font.main; font.pixelSize: Tokens.pixelSize.smaller; font.weight: Font.Medium
            }
        }
        Item {
            width: sc.rw; height: sc.rh
            transformOrigin: Item.TopLeft
            scale: sc.s
            ClippingRectangle {
                anchors.fill: parent
                radius: sc.corner
                color: root.colCardBg
                FakeBar { visible: sc.hasBar; width: parent.width; title: sc.cl.title; big: (sc.cl.fullscreen & 1) === 1 }
                Item {
                    y: sc.hasBar ? root.barH : 0
                    width: sc.rw; height: sc.cl.size[1]
                    IconImage {
                        anchors.centerIn: parent
                        implicitSize: Math.min(parent.width, parent.height) * 0.28
                        visible: !scShot.hasContent
                        source: ThemeIcons.path(DesktopEntries.heuristicLookup(sc.cl.class ?? "")?.icon || "application-x-executable")
                    }
                    // one frame per open: other screens don't need a live recording
                    WindowShot {
                        id: scShot
                        anchors.fill: parent
                        window: root.shown && root.mode === "mc" ? root.toplevelFor(sc.modelData) : null
                    }
                }
            }
        }
        MouseArea {
            id: scMouse
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton
            enabled: root.p > 0.5 && !root.tracking
            onClicked: ev => { if (ev.button === Qt.MiddleButton) root.closeNow(sc.modelData); else root.activate(sc.modelData); }
        }
    }

    // wallpaper backdrop of one screen: sharp at p = 0 (matches the desktop, covers the real windows below
    // the bar), blurred + dimmed when spread
    component Backdrop: Item {
        id: bd
        property WallHold wall: null
        property var m: null
        property int ws: 1
        property real pc: 0
        readonly property int reservedTop: m?.reserved?.[1] ?? 0
        // same geometry as the shell's Background.qml: scale-to-cover x parallax zoom,
        // offset by the workspace fraction (centered when workspace parallax is off)
        Item {
            id: geo
            readonly property real natW: bd.wall?.natW ?? 1
            readonly property real natH: bd.wall?.natH ?? 1
            readonly property real sc: Math.max(bd.width / natW, bd.height / natH) * root.parallaxZoom
            readonly property real gw: natW * sc
            readonly property real gh: natH * sc
            readonly property int lastWs: {
                const ids = root.allClients.filter(c => c.monitor === (bd.m?.id ?? 0)).map(c => c.workspace.id);
                return ids.length ? Math.max(...ids) : 10;
            }
            readonly property int totalWs: Math.ceil(lastWs / root.wsChunk) * root.wsChunk
            readonly property real frac: totalWs <= 1 ? 0.5 : Math.max(0, Math.min(1, (bd.ws - 1) / (totalWs - 1)))
            readonly property real fx: root.parallaxWs && !root.parallaxVertical ? frac : 0.5
            readonly property real fy: root.parallaxWs && root.parallaxVertical ? frac : 0.5
            readonly property real gx: gw > bd.width ? -(gw - bd.width) * fx : (bd.width - gw) / 2
            readonly property real gy: gh > bd.height ? -(gh - bd.height) * fy : (bd.height - gh) / 2
        }
        // below the reserved bar area: covers the real windows. It fades in over the first part of the spread (and out at
        // the end of the close), so the desktop clock and the dock fade with the motion instead of blinking off
        readonly property real cover: Math.min(1, bd.pc / 0.2)
        Item {
            y: bd.reservedTop; width: parent.width; height: parent.height - y
            clip: true
            opacity: bd.cover
            visible: bd.pc < 1
            ShaderEffect {
                x: geo.gx; y: geo.gy - bd.reservedTop; width: geo.gw; height: geo.gh
                property var source: bd.wall?.texture ?? null
                visible: bd.wall?.ready ?? false
            }
        }
        // the real top bar stays visible at p=0 and gets covered as we spread
        Item {
            width: parent.width; height: bd.reservedTop
            clip: true
            opacity: bd.pc
            visible: bd.pc > 0 && bd.pc < 1
            ShaderEffect {
                x: geo.gx; y: geo.gy; width: geo.gw; height: geo.gh
                property var source: bd.wall?.texture ?? null
                visible: bd.wall?.ready ?? false
            }
        }
        Rectangle { y: bd.reservedTop; width: parent.width; height: parent.height - y; color: root.colSurface; opacity: bd.cover; visible: !(bd.wall?.ready ?? false) }
        // blurred copy, rendered once into a cached layer, faded in by opacity only
        Item {
            anchors.fill: parent
            opacity: root.warmed ? bd.pc : 1   // drawn once while warming up (the whole surface is next to invisible then)
            visible: opacity > 0
            layer.enabled: true
            Image {
                id: wallSmall
                x: geo.gx; y: geo.gy; width: geo.gw; height: geo.gh
                autoTransform: true // a photo held upright, as on the desktop
                source: root.wallpaper
                sourceSize.width: 480
                visible: false
            }
            MultiEffect {
                x: geo.gx; y: geo.gy; width: geo.gw; height: geo.gh
                source: wallSmall
                blurEnabled: true
                blur: 1.0
                blurMax: 48
                autoPaddingEnabled: false
                brightness: -0.12
                saturation: 0.1
            }
        }
        Rectangle { anchors.fill: parent; color: root.colShadow; opacity: 0.18 * bd.pc }
    }

    // live miniature of a desktop: its windows at their real place, scaled to the tile
    component MiniDesk: Item {
        id: md
        property int wsId: -1
        property var dm: null
        readonly property real s: width / ((dm?.width ?? 1920) / (dm?.scale ?? 1))
        Repeater {
            model: ScriptModel {
                values: root.allClients.filter(c => c.workspace.id === md.wsId)
                                       .sort((a, b) => b.focusHistoryID - a.focusHistoryID).map(c => c.address)
            }
            delegate: Item {
                id: mw
                required property string modelData
                readonly property var cl: root.byAddr[modelData]
                readonly property bool bar: !!cl && root.hasBarFor(cl)
                visible: !!cl
                x: ((cl?.at[0] ?? 0) - (md.dm?.x ?? 0)) * md.s
                y: ((cl?.at[1] ?? 0) - (md.dm?.y ?? 0) - (bar ? root.barH : 0)) * md.s
                z: 100 - (cl?.focusHistoryID ?? 0)
                width: (cl?.size[0] ?? 0) * md.s
                height: ((cl?.size[1] ?? 0) + (bar ? root.barH : 0)) * md.s
                // a window that just arrived grows in (it flew here from the spread)
                scale: 1
                Component.onCompleted: if (root.p > 0.9) arrive.restart()
                Anim { id: arrive; target: mw; property: "scale"; from: 0.6; to: 1; type: Anim.StandardSmall; baseDuration: 240 }
                Rectangle { anchors.fill: parent; radius: 2; color: root.colCardBg }
                Rectangle { visible: mw.bar; width: parent.width; height: root.barH * md.s; color: root.colBar }
                // the card's cached thumbnail when there is one, else a single capture per open
                // (no recordings and no re-capture timers in the strip)
                Image {
                    id: miniThumb
                    anchors.fill: parent
                    anchors.topMargin: mw.bar ? root.barH * md.s : 0
                    readonly property var res: { root.thumbsRev; return root.thumbs[mw.modelData] ?? null; }
                    source: res ? res.url : ""
                    visible: status === Image.Ready
                    cache: false
                }
                WindowShot {
                    id: miniShot
                    anchors.fill: parent
                    anchors.topMargin: mw.bar ? root.barH * md.s : 0
                    window: root.shown && root.mode === "mc" && !miniThumb.res ? root.toplevelFor(mw.modelData) : null
                }
                IconImage {
                    anchors.centerIn: parent
                    implicitSize: Math.min(parent.width, parent.height) * 0.5
                    visible: !miniShot.hasContent && !miniThumb.visible
                    source: ThemeIcons.path(DesktopEntries.heuristicLookup(mw.cl?.class ?? "")?.icon || "application-x-executable")
                }
            }
        }
    }

    // another screen in the strip: shows its current desktop; drop a window on it to send it there,
    // click it to go to that screen
    component ScreenTile: Item {
        id: scr
        required property string modelData
        required property int index
        readonly property string dropMon: modelData
        Accessible.role: Accessible.Button
        Accessible.name: root.screenLabel(m)
        Accessible.onPressAction: if (wsId > 0) root.gotoWs(wsId)
        readonly property Item frame: scrFrame
        readonly property var m: root.monByName(modelData)
        readonly property int wsId: m?.activeWorkspace?.id ?? -1
        readonly property bool hot: root.dropScreen === modelData || root.pulseScreen === modelData || (scrMouse.containsMouse && root.dragAddr === "")
        readonly property real st: root.stag(Math.min(1, Math.max(0, root.p)), root.workspaces.length + 1 + index, root.workspaces.length + 1 + root.otherScreens.length)
        width: 176; height: 99 + 30
        opacity: st
        transform: Translate { y: -18 * (1 - scr.st) }
        Rectangle {
            id: scrFrame
            width: 176; height: 99
            radius: 12
            color: "transparent"
            border.width: scr.hot ? 3 : 1
            border.color: scr.hot ? root.colPrimary : Qt.rgba(root.colOnSurface.r, root.colOnSurface.g, root.colOnSurface.b, 0.18)
            Behavior on border.width { Anim { type: Anim.FastEffects } }
            ClippingRectangle {
                anchors.fill: parent
                anchors.margins: scrFrame.border.width
                radius: 10
                color: root.colSurface
                Image {
                    anchors.fill: parent
                    autoTransform: true // a photo held upright, as on the desktop
                    source: root.wallpaper
                    fillMode: Image.PreserveAspectCrop
                    sourceSize: Qt.size(320, 180)
                }
                MiniDesk {
                    anchors.fill: parent
                    wsId: scr.wsId
                    dm: scr.m
                }
            }
            MouseArea {
                id: scrMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: if (scr.wsId > 0) root.gotoWs(scr.wsId)
            }
        }
        Rectangle {
            anchors.centerIn: scrLabel
            width: scrLabel.width + 14; height: 26
            radius: 8
            color: Qt.rgba(root.colSurfaceHigh.r, root.colSurfaceHigh.g, root.colSurfaceHigh.b, 0.88)
        }
        Row {
            id: scrLabel
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 2
            spacing: 6
            Item {
                width: 22; height: 22
                anchors.verticalCenter: parent.verticalCenter
                Cookie {
                    anchors.fill: parent
                    lobes: 9
                    fill: scr.hot ? root.colPrimary : Qt.rgba(root.colOnSurface.r, root.colOnSurface.g, root.colOnSurface.b, 0.14)
                    rotation: scr.hot ? 0 : -20
                    Behavior on rotation { enabled: !Tokens.reduceMotion; Anim { type: Anim.FastSpatial } }
                }
                Text {
                    anchors.centerIn: parent
                    text: "desktop_windows"
                    font.family: Tokens.font.icon; font.pixelSize: 13
                    color: scr.hot ? root.colOnPrimary : root.colOnSurface
                }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: root.screenLabel(scr.m)
                textFormat: Text.PlainText
                elide: Text.ElideRight
                width: Math.min(implicitWidth, 140)
                color: root.colOnSurface
                font.family: Tokens.font.main; font.pixelSize: Tokens.pixelSize.smaller
            }
        }
    }

    component WindowCard: Item {
        id: card
        required property string modelData
        readonly property string addr: modelData
        readonly property var cl: root.byAddr[addr] ?? ({ at: [0, 0], size: [1, 1], title: "", class: "", fullscreen: 0, focusHistoryID: 0 })
        readonly property int order: root.clients.findIndex(c => c.address === addr)
        readonly property bool hasBar: root.hasBarFor(cl)
        readonly property bool isMin: cl.workspace?.name === "special:minimized"
        // not on this desktop (switcher: other desktops / minimized): no real place to fly from, fade instead
        readonly property bool foreign: isMin || cl.workspace?.id !== root.activeWs
        readonly property bool selected: root.mode === "switch" && root.selAddr === addr
        Accessible.role: Accessible.Button
        Accessible.name: root.a11yWindow(cl)
        Accessible.selectable: true
        Accessible.selected: selected || root.kbdSel === addr
        Accessible.onPressAction: {
            if (root.mode === "switch") root.switchTake(addr);
            else root.activate(addr);
        }
        // staggered: cards arrive one after another in reading order (spring-driven p, so it stays physical)
        readonly property int rank: { const o = root.readingOrder(); const i = o.indexOf(addr); return i < 0 ? 0 : i; }
        readonly property real pp: foreign ? 1 : Math.max(0, root.stag(root.p, rank, root.clients.length))
        // real rect (incl. the hyprbars title bar, which is part of the window)
        readonly property real rx: cl.at[0] - (root.mon?.x ?? 0)
        readonly property real ry: cl.at[1] - (root.mon?.y ?? 0) - (hasBar ? root.barH : 0)
        readonly property real rw: Math.max(1, cl.size[0])
        readonly property real rh: cl.size[1] + (hasBar ? root.barH : 0)
        readonly property var g: root.grid[addr]
        property real gx: g?.x ?? rx
        property real gy: g?.y ?? ry
        property real gw: g?.w ?? rw
        Behavior on gx { enabled: root.ready && !root.tracking; Anim { type: Anim.StandardSmall; baseDuration: 280 } }
        Behavior on gy { enabled: root.ready && !root.tracking; Anim { type: Anim.StandardSmall; baseDuration: 280 } }
        Behavior on gw { enabled: root.ready && !root.tracking; Anim { type: Anim.StandardSmall; baseDuration: 280 } }

        readonly property real s: (rw + (gw - rw) * pp) / rw
        // a maximized window has square corners: they get round on the way to the card and square again on the way back
        readonly property real corner: root.winRadius * (cl.fullscreen ? Math.min(1, pp) : 1)
        readonly property bool hovered: cardMouse.containsMouse && root.p > 0.9 && !(root.springing && root.target === 1) && !dragging && !flying   // not for a card sliding past the pointer
        property bool dragging: false
        property real dragDX: 0
        property real dragDY: 0
        // macOS Mission Control: the card shrinks gradually as the pointer nears the desktops strip, down to less than a
        // desktop's tile whatever its size was (rest size 240 px below the strip), around the point it was taken at: so
        // the row it is dropped on stays in view. It lifts 1.03 for a moment when picked up
        property real dragPtrY: 0
        property point grab: Qt.point(0, 0)
        property bool grabbed: false
        readonly property real ox: grabbed && !flying ? grab.x : width / 2
        readonly property real oy: grabbed && !flying ? grab.y : height / 2
        property real lift: 1
        Behavior on lift { Anim { type: Anim.FastSpatial } }
        Timer { id: liftT; interval: 120; onTriggered: card.lift = 1 }
        onDraggingChanged: if (dragging) { lift = 1.03; liftT.restart(); } else lift = 1
        readonly property real dragScale: {
            return (restScale + (Math.min(restScale, root.handScale(width, height)) - restScale) * root.nearStrip(dragPtrY)) * lift;
        }
        // closing (middle click / Ctrl+W) fades the card out before the window goes
        readonly property bool closingOut: !!root.closingSet[addr]
        property real closeK: closingOut ? 0 : 1
        Behavior on closeK { Anim { type: Anim.EmphasizedAccel } }
        onCloseKChanged: if (closeK <= 0.001 && closingOut) root.closeNow(addr)
        // dropped: the card flies into the tile it was dropped on (frozen geometry, independent of the
        // grid, which re-flows without it), then stays hidden until the refetch removes it
        property bool flying: false
        property real flyX: 0
        property real flyY: 0
        property real flyW: 0
        property real flyH: 0
        property real flyScale: 1
        property real flyOpacity: 1
        Behavior on dragDX { enabled: !card.dragging && !card.flying; Anim { type: Anim.StandardSmall; baseDuration: 220 } }
        Behavior on dragDY { enabled: !card.dragging && !card.flying; Anim { type: Anim.StandardSmall; baseDuration: 220 } }
        Behavior on flyOpacity { enabled: !card.flying; Anim { type: Anim.DefaultEffects } }

        x: flying ? flyX : rx + (gx - rx) * pp + dragDX
        y: flying ? flyY : ry + (gy - ry) * pp + dragDY
        width: flying ? flyW : rw * s
        height: flying ? flyH : rh * s
        z: dragging || flying ? 9000 : (root.clickedAddr === addr ? 8000 : 100 + order)
        opacity: (foreign ? Math.min(1, Math.max(0, root.p)) * (isMin && !selected && !hovered ? 0.6 : 1) : 1) * flyOpacity * closeK

        // shrink while dragging toward the strip
        readonly property real restScale: (card.foreign ? 0.92 + 0.08 * Math.min(1, Math.max(0, root.p)) : 1)
        transform: Scale {
            origin.x: card.ox; origin.y: card.oy
            xScale: (card.flying ? card.flyScale : card.dragging ? card.dragScale : card.restScale) * (0.9 + 0.1 * card.closeK)
            yScale: xScale
            Behavior on xScale { enabled: !card.flying; Anim { type: Anim.StandardSmall; baseDuration: 160 } }
        }
        function flyTo(tx, ty) {
            if (flying) return;
            const sc = dragging ? dragScale : restScale, gx = ox, gy = oy;
            flyW = width; flyH = height;
            flyX = x + (gx - flyW / 2) * (1 - sc); flyY = y + (gy - flyH / 2) * (1 - sc);     // from here on around the middle
            flyScale = sc;
            root.holdFlying(addr, true);
            flying = true; dragging = false;
            flyXA.to = tx - flyW / 2; flyYA.to = ty - flyH / 2;
            // land at about the size of the window in the 176 px tile
            flyScaleA.to = Math.max(0.04, Math.min(sc, 150 / Math.max(1, flyW)));
            flyAnim.restart();
        }
        Connections {
            target: root
            function onFlyRequest(a, tx, ty) { if (a === card.addr) card.flyTo(tx, ty); }
        }
        ParallelAnimation {
            id: flyAnim
            Anim { id: flyXA; target: card; property: "flyX"; type: Anim.StandardSmall; baseDuration: 260 }
            Anim { id: flyYA; target: card; property: "flyY"; type: Anim.StandardSmall; baseDuration: 260 }
            Anim { id: flyScaleA; target: card; property: "flyScale"; type: Anim.StandardSmall; baseDuration: 260 }
            Anim { target: card; property: "flyOpacity"; to: 0; type: Anim.EmphasizedAccel; baseDuration: 260 }
            onFinished: { root.holdFlying(card.addr, false); flyBack.restart(); }
        }
        // still here after the refetch: the move didn't happen (or it is still on a shown desktop): come back
        Timer {
            id: flyBack
            interval: 600
            onTriggered: { card.flying = false; card.dragDX = 0; card.dragDY = 0; card.flyScale = 1; card.flyOpacity = 1; }
        }

        // highlight ring
        Rectangle {
            anchors.fill: parent
            anchors.margins: -5
            radius: card.corner * card.s + 5
            color: "transparent"
            border.width: 3
            border.color: root.colPrimary
            opacity: (card.hovered && !root.kbdSel) || card.selected || root.dragAddr === card.addr || root.kbdSel === card.addr || root.closeTo === card.addr ? 1 : 0
            Behavior on opacity { Anim { type: Anim.FastEffects } }
        }

        // Clip at the window's real size inside the scale transform: the clip's offscreen
        // textures keep a constant size, so they aren't reallocated every animation frame.
        Item {
            width: card.rw; height: card.rh
            transformOrigin: Item.TopLeft
            scale: card.s
            ClippingRectangle {
                anchors.fill: parent
                radius: card.corner
                color: root.colCardBg
                // fake hyprbars title bar (real bar is a decoration, not in the capture)
                FakeBar { visible: card.hasBar; width: parent.width; title: card.cl.title; big: (card.cl.fullscreen & 1) === 1 }
                // fallback until the live capture arrives: cached thumbnail, else app icon on a tint
                Rectangle {
                    y: card.hasBar ? root.barH : 0
                    width: card.rw; height: card.cl.size[1]
                    color: Qt.rgba(root.colPrimary.r, root.colPrimary.g, root.colPrimary.b, 0.10)
                    visible: !shot.hasContent || shot.opacity < 1
                    IconImage {
                        anchors.centerIn: parent
                        implicitSize: Math.min(parent.width, parent.height) * 0.28
                        visible: !cached.visible
                        source: ThemeIcons.path(DesktopEntries.heuristicLookup(card.cl.class ?? "")?.icon || "application-x-executable")
                    }
                    Image {
                        id: cached
                        anchors.fill: parent
                        readonly property var res: { root.thumbsRev; return root.thumbs[card.addr] ?? null; }
                        source: res ? res.url : ""
                        visible: !!res && status === Image.Ready
                        smooth: true
                        cache: false
                    }
                }
                WindowShot {
                    id: shot
                    y: card.hasBar ? root.barH : 0
                    width: card.rw; height: card.cl.size[1]
                    // one frame when Mission Control opens, one more for the card you're on (moving again when WindowClosings.mayFollow is true)
                    // (hover, keyboard / switcher selection, drag), not N full-size recordings at once
                    follow: card.hovered || card.selected || root.kbdSel === card.addr || card.dragging
                    opacity: hasContent ? 1 : 0
                    Behavior on opacity { enabled: root.warmed; Anim { type: Anim.FastEffects } }
                    readonly property bool awaited: !card.foreign && !!window && !hasContent
                    property bool noted: false
                    property bool gone: false       // nothing counts it again while it is taken apart
                    function note(on) { if (!gone && noted !== on) { noted = on; root.awaited += on ? 1 : -1; } }
                    onAwaitedChanged: note(awaited)
                    Component.onDestruction: { note(false); gone = true; }
                    function grabThumb() {
                        if (!hasContent) return;
                        const a = card.addr;
                        grabToImage(r => root.storeThumb(a, r), Qt.size(Math.round(card.rw / 4), Math.round(card.cl.size[1] / 4)));
                    }
                    Connections {
                        target: root
                        function onSpringingChanged() { if (!root.springing && root.p >= 0.99) thumbTimer.restart(); }
                    }
                    // one after another once settled, never into a close
                    Timer { id: thumbTimer; interval: 80 + 40 * card.rank; onTriggered: if (root.target === 1 && !root.fading && !root.springing) shot.grabThumb() }
                    window: root.toplevelFor(card.addr)
                    // hyprland can fail a capture (e.g. window mid-resize); quickshell then stops. Re-arm.
                    Timer {
                        interval: 350; running: !shot.hasContent; repeat: true
                        onTriggered: shot.again()
                    }
                    Connections {
                        target: card
                        function onRwChanged() { shot.again(); }
                    }
                    property bool counted: false
                    onHasContentChanged: if (hasContent && !counted) { counted = true; root.capturedCount++; if (root.debug) console.log("mission: capture at", Date.now() - root.t0); }
                    Component.onCompleted: { note(awaited); if (!window) { counted = true; root.capturedCount++; } }
                }
            }
        }

        // title label under the thumbnail (macOS shows it on hover)
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.bottom
            anchors.topMargin: 8
            width: Math.min(titleText.implicitWidth + 20, Math.max(card.width, 160))
            height: 24
            radius: 6
            color: Qt.rgba(root.colSurfaceHigh.r, root.colSurfaceHigh.g, root.colSurfaceHigh.b, 0.92)
            opacity: (card.hovered && !root.kbdSel) || card.selected || root.kbdSel === card.addr || root.closeTo === card.addr ? 1 : 0
            Behavior on opacity { Anim { type: Anim.FastEffects } }
            Text {
                id: titleText
                anchors.centerIn: parent
                width: parent.width - 20
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                text: (card.isMin ? "Minimised  ·  " : (card.foreign ? root.deskName(card.cl.workspace?.id) + "  ·  " : "")) + root.labelFor(card.cl, card.hasBar)
                textFormat: Text.PlainText
                color: root.colOnSurface
                font.family: Tokens.font.main; font.pixelSize: Tokens.pixelSize.smaller; font.weight: Font.Medium
            }
        }

        MouseArea {
            id: cardMouse
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton // as on a desktop
            enabled: root.p > 0.5 && !root.tracking
            property point start
            property point grabAt
            property bool justDragged: false
            function giveUp() {
                if (!card.dragging) return;
                justDragged = true; // the button is still down: no new drag, no click
                card.dragging = false; card.dragDX = 0; card.dragDY = 0; root.dragAddr = ""; root.dropTarget = -1; root.dropScreen = "";
            }
            Connections { target: root; enabled: card.dragging; function onGiveUp() { cardMouse.giveUp(); } }
            onContainsMouseChanged: {
                if (containsMouse) root.hoverAddr = card.addr;
                else if (root.hoverAddr === card.addr) root.hoverAddr = "";
            }
            onPressed: ev => {
                if (pressedButtons !== ev.button) { giveUp(); return; }
                start = mapToItem(null, ev.x, ev.y); grabAt = Qt.point(ev.x, ev.y); justDragged = false;
            }
            onPositionChanged: ev => {
                if (root.mode === "switch") {
                    // select on real pointer motion only (cards sliding under a still cursor don't count)
                    const q = mapToItem(null, ev.x, ev.y);
                    if (root.lastPtr && (Math.abs(q.x - root.lastPtr.x) > 2 || Math.abs(q.y - root.lastPtr.y) > 2) && root.selAddr !== card.addr) root.switchPick(card.addr);
                    root.lastPtr = q;
                    return;
                }
                if (root.kbdSel) {
                    const k = mapToItem(null, ev.x, ev.y);
                    if (root.kbdPtr && (Math.abs(k.x - root.kbdPtr.x) > 4 || Math.abs(k.y - root.kbdPtr.y) > 4)) { root.kbdSel = ""; root.kbdPtr = null; }
                    else if (!root.kbdPtr) root.kbdPtr = k;
                }
                if (!pressed || justDragged || !(pressedButtons & Qt.LeftButton) || card.flying) return;
                const q = mapToItem(null, ev.x, ev.y);
                const dx = q.x - start.x, dy = q.y - start.y;
                if (!card.dragging && Math.abs(dx) + Math.abs(dy) > 10) { card.grab = grabAt; card.grabbed = true; card.dragPtrY = q.y; card.dragging = true; root.dragAddr = card.addr; }
                if (card.dragging) { card.dragDX = dx; card.dragDY = dy; card.dragPtrY = q.y; root.dragOver(card.addr, q.x, q.y); }
            }
            onReleased: ev => {
                if (!card.dragging || ev.button !== Qt.LeftButton) return;
                justDragged = true;
                const q = mapToItem(null, ev.x, ev.y);
                // a successful drop starts the flight (flyRequest); anything else springs back to the grid
                root.dragEnd(card.addr, q.x, q.y);
                if (!card.flying) { card.dragging = false; card.dragDX = 0; card.dragDY = 0; }
            }
            onCanceled: giveUp()
            onClicked: ev => {
                if (card.dragging || justDragged || card.flying || ev.button === Qt.RightButton) return; // the right button only gives a drag up
                if (ev.button === Qt.MiddleButton) { root.closeCard(card.addr); return; }
                if (root.mode === "switch") { root.switchTake(card.addr); return; }
                root.activate(card.addr);
            }
        }
    }

    // ALT+Tab panel
    Component {
    id: switchC
    FocusScope {
        id: sw
        focus: true
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onClicked: root.switchDrop() }
        Rectangle {
            id: box
            readonly property var g: root.switchGrid
            anchors.centerIn: parent
            width: root.mru.length ? g.w : nothing.implicitWidth + 56; height: root.mru.length ? Math.min(g.h, sw.height * 0.8) : 64
            radius: 14
            color: root.colCardBg
            border.width: 1
            border.color: Qt.rgba(root.colOnSurface.r, root.colOnSurface.g, root.colOnSurface.b, 0.12)
            opacity: root.switchShown ? 1 : 0.004           // nearly unseen before: pictures are uploaded by the time it shows
            visible: root.haveData
            Text {
                id: nothing
                anchors.centerIn: parent
                visible: root.mru.length === 0
                text: root.switchHere ? "No windows on this desktop" : "No open windows"
                color: root.colOnSurface
                font.family: Tokens.font.main; font.pixelSize: Tokens.pixelSize.normal
            }
            Behavior on opacity {
                Anim { type: Anim.DefaultEffects; baseDuration: root.switchShown ? 120 : 90 }
            }
            focus: true
            Accessible.role: Accessible.List
            Accessible.name: "Windows"
            readonly property string a11yCur: root.switchShown && root.byAddr[root.selAddr] ? root.a11yWindow(root.byAddr[root.selAddr]) : ""
            onA11yCurChanged: if (a11yCur.length > 0) Accessible.announce(a11yCur)
            Keys.onEscapePressed: root.switchDrop()
            Keys.onPressed: ev => root.handleKey(ev)
            MouseArea { anchors.fill: parent }              // the space between cells does nothing
            Flickable {
                id: flick
                anchors.fill: parent
                contentWidth: width; contentHeight: box.g.h
                interactive: contentHeight > height
                clip: interactive
                // keep the chosen row in view
                readonly property var cur: box.g.cells[root.selAddr] ?? null
                onCurChanged: if (cur && interactive) contentY = Math.max(0, Math.min(contentHeight - height, cur.y + cur.h / 2 - height / 2))
                Repeater {
                    model: ScriptModel { values: root.mru }
                    delegate: switchCellC
                }
            }
        }
    }
    }
    Component {
    id: switchCellC
    Item {
        id: cell
        required property string modelData
        readonly property var cl: root.byAddr[modelData] ?? null
        readonly property var g: root.switchGrid.cells[modelData] ?? null
        readonly property bool selected: root.selAddr === modelData
        readonly property bool hasBar: !!cl && root.hasBarFor(cl)
        readonly property bool isMin: cl?.workspace?.name === "special:minimized"
        readonly property string where: isMin ? "Minimised" : cl && cl.workspace.id !== root.activeWs ? root.deskName(cl.workspace.id) : ""
        visible: !!g && !!cl
        x: g?.x ?? 0; y: g?.y ?? 0; width: g?.w ?? 0; height: g?.h ?? 0
        Accessible.role: Accessible.ListItem
        Accessible.name: cl ? root.a11yWindow(cl) : ""
        Accessible.selectable: true
        Accessible.selected: selected
        Accessible.onPressAction: root.switchTake(modelData)
        Rectangle {
            anchors.fill: parent
            radius: 8
            color: cell.selected ? root.colPrimaryContainer : "transparent"
            border.width: cell.selected ? 2 : 0
            border.color: root.colPrimary
        }
        IconImage {
            id: appIcon
            x: 10; y: 8
            implicitSize: 20
            source: ThemeIcons.path(DesktopEntries.heuristicLookup(cell.cl?.class ?? "")?.icon || "application-x-executable")
        }
        Text {
            anchors.left: appIcon.right; anchors.leftMargin: 8
            anchors.right: parent.right; anchors.rightMargin: 10
            anchors.verticalCenter: appIcon.verticalCenter
            elide: Text.ElideRight
            text: (cell.cl?.title || root.appNameFor(cell.cl)).replace(/\s+/g, " ")
            textFormat: Text.PlainText
            color: cell.selected ? root.colOnPrimaryContainer : root.colOnSurface
            font.family: Tokens.font.main; font.pixelSize: Tokens.pixelSize.smaller; font.weight: Font.Medium
        }
        ClippingRectangle {
            id: pic
            x: 10; y: 34
            width: parent.width - 20; height: root.switchGrid.th
            radius: 6
            color: root.colBar
            // the window at its own size, scaled into the cell (title bar drawn as in Mission)
            Item {
                id: real
                readonly property real rw: cell.cl?.size[0] ?? 1
                readonly property real rh: (cell.cl?.size[1] ?? 1) + (cell.hasBar ? root.barH : 0)
                width: rw; height: rh
                anchors.centerIn: parent
                scale: Math.min(pic.width / rw, pic.height / rh)
                FakeBar { visible: cell.hasBar; width: parent.width; title: cell.cl?.title ?? ""; big: (cell.cl?.fullscreen & 1) === 1 }
                WindowShot {
                    id: shot
                    y: cell.hasBar ? root.barH : 0
                    width: real.rw; height: cell.cl?.size[1] ?? 1
                    follow: cell.selected && root.switchShown
                    window: root.toplevelFor(cell.modelData)
                }
            }
            IconImage {
                anchors.centerIn: parent
                implicitSize: Math.min(parent.width, parent.height) * 0.4
                visible: !shot.hasContent
                source: appIcon.source
            }
            Rectangle {
                visible: cell.where !== ""
                anchors.left: parent.left; anchors.bottom: parent.bottom; anchors.margins: 6
                width: Math.min(whereText.implicitWidth + 14, parent.width - 12); height: 22; radius: 4
                color: root.colSurfaceHigh
                Text {
                    id: whereText
                    anchors.centerIn: parent
                    width: Math.min(implicitWidth, parent.width - 14)
                    elide: Text.ElideRight
                    text: cell.where
                    textFormat: Text.PlainText
                    color: root.colOnSurface
                    font.family: Tokens.font.main; font.pixelSize: Tokens.pixelSize.smallest
                }
            }
        }
        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton
            onPositionChanged: ev => {
                // real pointer motion only (a panel opening under a still pointer does not choose)
                const q = mapToItem(null, ev.x, ev.y);
                if (root.lastPtr && (Math.abs(q.x - root.lastPtr.x) > 2 || Math.abs(q.y - root.lastPtr.y) > 2) && root.selAddr !== cell.modelData) root.switchPick(cell.modelData);
                root.lastPtr = q;
            }
            onClicked: ev => {
                if (ev.button === Qt.MiddleButton) { root.closeNow(cell.modelData); return; }
                root.switchTake(cell.modelData);
            }
        }
    }
    }

    // minimized window in the bottom row (Mission Control mode)
    component MinCard: Item {
        id: mc
        required property string modelData
        readonly property var cl: root.byAddr[modelData]
        readonly property var g: root.minGrid[modelData]
        readonly property real pc: Math.min(1, Math.max(0, root.p))
        visible: !!g && !!cl
        Accessible.role: Accessible.Button
        Accessible.name: cl ? root.a11yWindow(cl) : ""
        Accessible.selectable: true
        Accessible.selected: root.kbdSel === modelData
        Accessible.onPressAction: root.restore(modelData)
        // drag it onto a desktop or screen to restore it there
        property bool dragging: false
        property real dragDX: 0
        property real dragDY: 0
        property real gone: 1             // fades out once dropped (restored onto another desktop)
        Behavior on dragDX { enabled: !mc.dragging; Anim { type: Anim.StandardSmall; baseDuration: 220 } }
        Behavior on dragDY { enabled: !mc.dragging; Anim { type: Anim.StandardSmall; baseDuration: 220 } }
        Behavior on gone { Anim { type: Anim.DefaultEffects } }
        x: (g?.x ?? 0) + dragDX
        y: (g?.y ?? 0) + (1 - pc) * 160 + dragDY
        z: dragging ? 9000 : 0
        width: g?.w ?? 0
        height: g?.h ?? 0
        opacity: pc * (mcMouse.containsMouse || dragging || root.kbdSel === modelData ? 1 : 0.72) * gone * closeK
        Behavior on x { enabled: !mc.dragging && mc.dragDX === 0; Anim { type: Anim.StandardSmall; baseDuration: 240 } }
        property real dragPtrY: 0
        property point grab: Qt.point(width / 2, height / 2)
        property real handK: mc.dragging ? 0.8 + (Math.min(0.8, root.handScale(width, height)) - 0.8) * root.nearStrip(dragPtrY) : 1
        Behavior on handK { Anim { type: Anim.StandardSmall; baseDuration: 140 } }
        transform: Scale { origin.x: mc.grab.x; origin.y: mc.grab.y; xScale: mc.handK; yScale: mc.handK }
        Connections {
            target: root
            function onFlyRequest(a, tx, ty) { if (a === mc.modelData) { mc.gone = 0; mcBack.restart(); } }
        }
        Timer { id: mcBack; interval: 900; onTriggered: { mc.gone = 1; mc.dragDX = 0; mc.dragDY = 0; } }
        // Delete / middle click: fade out, then close the window (as WindowCard; it comes back if it stays open)
        readonly property bool closingOut: !!root.closingSet[modelData]
        property real closeK: closingOut ? 0 : 1
        Behavior on closeK { Anim { type: Anim.EmphasizedAccel } }
        onCloseKChanged: if (closeK <= 0.001 && closingOut) root.closeNow(modelData)
        Rectangle {
            anchors.fill: parent; anchors.margins: -4
            radius: 12; color: "transparent"
            border.width: 3; border.color: root.colPrimary
            opacity: mcMouse.containsMouse || root.kbdSel === mc.modelData || root.closeTo === mc.modelData ? 1 : 0
            Behavior on opacity { Anim { type: Anim.FastEffects } }
        }
        ClippingRectangle {
            anchors.fill: parent
            radius: 8
            color: root.colBar
            WindowShot {
                id: minShot
                anchors.fill: parent
                window: root.toplevelFor(mc.modelData)
            }
            IconImage {
                anchors.centerIn: parent
                implicitSize: Math.min(parent.width, parent.height) * 0.5
                visible: !minShot.hasContent
                source: ThemeIcons.path(DesktopEntries.heuristicLookup(mc.cl?.class ?? "")?.icon || "application-x-executable")
            }
        }
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.bottom; anchors.topMargin: 6   // below: the "Minimised" header sits right above the row
            width: Math.min(minTitle.implicitWidth + 16, 320); height: 22; radius: 6
            color: Qt.rgba(root.colSurfaceHigh.r, root.colSurfaceHigh.g, root.colSurfaceHigh.b, 0.92)
            visible: mcMouse.containsMouse || root.kbdSel === mc.modelData || root.closeTo === mc.modelData
            Text {
                id: minTitle
                anchors.centerIn: parent; width: parent.width - 16
                horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                text: root.labelFor(mc.cl, false)
                textFormat: Text.PlainText
                color: root.colOnSurface; font.family: Tokens.font.main; font.pixelSize: Tokens.pixelSize.smaller
            }
        }
        MouseArea {
            id: mcMouse
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton // as on a desktop
            enabled: root.p > 0.5 && !root.tracking
            property point start
            property bool justDragged: false
            property point grabAt
            function giveUp() {
                if (!mc.dragging) return;
                justDragged = true;
                mc.dragging = false; mc.dragDX = 0; mc.dragDY = 0; root.dragAddr = ""; root.dropTarget = -1; root.dropScreen = "";
            }
            Connections { target: root; enabled: mc.dragging; function onGiveUp() { mcMouse.giveUp(); } }
            onPressed: ev => {
                if (pressedButtons !== ev.button) { giveUp(); return; }
                start = mapToItem(null, ev.x, ev.y); grabAt = Qt.point(ev.x, ev.y); justDragged = false;
            }
            onPositionChanged: ev => {
                if (!pressed || justDragged || !(pressedButtons & Qt.LeftButton)) return;
                const q = mapToItem(null, ev.x, ev.y);
                const dx = q.x - start.x, dy = q.y - start.y;
                if (!mc.dragging && Math.abs(dx) + Math.abs(dy) > 10) { mc.grab = grabAt; mc.dragPtrY = q.y; mc.dragging = true; root.dragAddr = mc.modelData; }
                if (mc.dragging) { mc.dragDX = dx; mc.dragDY = dy; mc.dragPtrY = q.y; root.dragOver(mc.modelData, q.x, q.y); }
            }
            onReleased: ev => {
                if (!mc.dragging || ev.button !== Qt.LeftButton) return;
                justDragged = true;
                const q = mapToItem(null, ev.x, ev.y);
                mc.dragging = false;
                const r = root.dragEnd(mc.modelData, q.x, q.y);
                if (!r.startsWith("ok")) { mc.dragDX = 0; mc.dragDY = 0; }
            }
            onCanceled: giveUp()
            onClicked: ev => {
                if (justDragged || ev.button === Qt.RightButton) return;
                if (ev.button === Qt.MiddleButton) { root.closeCard(mc.modelData); return; }
                root.restore(mc.modelData);
            }
        }
    }
}
