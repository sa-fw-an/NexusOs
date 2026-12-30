// NexusOS Snap: Windows 11-style snapping for Hyprland. Runs INSIDE Mission Control's process (one engine + one
// socket2 listener for both; `qs -c mission ipc call snap ...`).
//
// Input (Hyprland socket2, no polling):
//   snapdrag>>begin,<addr>,<cx>,<cy>,<x>,<y>,<w>,<h>,<eL>,<eT>,<eR>,<eB>,<class>   (snapdrag plugin)
//   snapdrag>>move,<cx>,<cy>        snapdrag>>end,<addr>,<cx>,<cy>
//   custom>>snap:key:<left|right|up|down>,<addr>,<x>,<y>,<w>,<h>,<fullscreen>     (SUPER+arrows)
//   custom>>snap:reach,<addr>                                                     (a click in the Dock)
//   custom>>snap:pick,<addr>,<x>,<y>,<w>,<h>,<fullscreen>                          (SUPER+Z)
//   custom>>snap:menuat,<addr>,<cx>,<cy>    (right-click on a title bar, hyprbars)    custom>>snap:menu,<addr>,...    (ALT+Space)
// Output: hl.plugin.snapdrag.place/regrab and Hyprland dispatchers over the Hyprland socket.
//
// Idle: one layer surface per screen stays mapped (mapping costs ~250 ms, too slow for a drag) but sits on
// the BACKGROUND layer under the wallpaper, renders nothing and takes no input. The screen being dragged on
// (dragMon / surfMon) only chooses which one draws, so crossing monitors mid-drag never re-maps a surface.
// Keys: in the picker 1-6 choose a layout, arrows / Tab a zone, Enter applies; in Snap Assist arrows / Tab
// choose a window, Enter places it; Esc closes both (Windows 11 Win+Z / Snap Assist).
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Widgets
import qs  // Tokens / Anim / CAnim from the mission config root (identical copies of snap's)
import qs.themeicons
import "free.js" as Free
import "reach.js" as Reach

Scope {
    id: root

    // ---------------- layouts (fractions of the work area: x, y, w, h) ----------------
    readonly property var layouts: [
        [[0, 0, .5, 1], [.5, 0, .5, 1]],
        [[0, 0, .7, 1], [.7, 0, .3, 1]],
        [[0, 0, .3, 1], [.3, 0, .7, 1]],
        [[0, 0, 1 / 3, 1], [1 / 3, 0, 1 / 3, 1], [2 / 3, 0, 1 / 3, 1]],
        [[0, 0, .5, 1], [.5, 0, .5, .5], [.5, .5, .5, .5]],
        [[0, 0, .5, .5], [.5, 0, .5, .5], [0, .5, .5, .5], [.5, .5, .5, .5]]
    ]
    readonly property var edgeFrac: ({ left: [0, 0, .5, 1], right: [.5, 0, .5, 1], tl: [0, 0, .5, .5], tr: [.5, 0, .5, .5], bl: [0, .5, .5, .5], br: [.5, .5, .5, .5] })
    // the other zones Snap assist offers after an edge snap
    readonly property var edgeRest: ({ left: ["right"], right: ["left"], tl: ["tr", "bl", "br"], tr: ["tl", "bl", "br"], bl: ["tl", "tr", "br"], br: ["tl", "tr", "bl"] })

    // ---------------- tunables ----------------
    readonly property int edge: 3          // px from a screen edge that counts as "at the edge"
    readonly property int leave: 28        // hysteresis: an edge preview stays until the cursor is this far away
    readonly property int corner: 150      // edge px near a corner that snap to a quarter
    readonly property int thumbW: 108
    readonly property int thumbSp: 20
    readonly property int panelPad: 16
    readonly property int anim: Tokens.ms(180)    // preview / panel glide (motion token scale; 0 under Reduce motion)

    // ---------------- Hyprland data ----------------
    property var mons: []
    property var offScreens: []            // outputs with DPMS off (lid closed / blanked), from the last fetch
    // a panel that was off came back (lid opened, screen woke): Hyprland sends no event for DPMS, so while any
    // screen is off ask for the monitor list every 30 s (one socket request, no process) and re-map its idle
    // overlay in the background; otherwise the first open after waking maps a new surface (~450 ms)
    function recheckOff() {
        if (root.offScreens.length === 0 || root.active) return
        const off = Hyprland.monitors.values.filter(m => m.lastIpcObject?.dpmsStatus === false).map(m => m.name)
        if (off.join() !== root.offScreens.join()) root.offScreens = off
    }
    Timer {
        interval: 30000; repeat: true
        running: root.offScreens.length > 0 && !root.active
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
    property var clients: []
    property var gapsOut: [5, 5, 5, 5]     // top right bottom left
    property int gapsIn: 4
    property int rounding: Tokens.radius.windowRounding   // replaced by Hyprland's decoration:rounding (window corners)
    property int titleBar: 0               // height of our title bars (hyprbars)
    property var ext: [1, 37, 1, 1]        // decorations around a window's content (title bar + border)

    // ---------------- state ----------------
    property bool dragging: false
    property string dragAddr: ""
    property var dragMon: null
    property real cx: 0
    property real cy: 0
    property string zone: ""               // "" | left right tl tr bl br max | panel
    property bool panelOpen: false
    property string mode: ""               // "" | "drag" | "pick" | "assist" | "menu"
    property int hoverL: -1
    property int hoverZ: -1
    property bool lingering: false         // keep the surface up while things fade out
    property string pickAddr: ""
    property int pickFs: 0
    property var pickBox: null
    property var saved: ({})               // addr -> content box before it was snapped, and the free area of its screen then
    property var snapped: ({})             // addr -> { key, frac, layout }
    // the plugin moves the shared edge of snapped windows itself (an older one, until the next login, cannot)
    function tellSnapped() { Hyprland.dispatch(`function() if hl.plugin.snapdrag and hl.plugin.snapdrag.snapped then hl.plugin.snapdrag.snapped("${Object.keys(snapped).join()}") end end`); }
    // Snap assist
    property var assistZones: []           // [{ frac, rect }]
    property var assistWins: []            // client objects
    property var assistMon: null

    readonly property bool active: mode !== "" || lingering
    readonly property bool interactive: mode === "pick" || mode === "assist" || mode === "menu"

    // ---------------- colours: NexusOS tokens (Tokens.qml: tokens.json, colors.json fallback; inotify only) ----------------
    readonly property color cAccent: Tokens.colPrimary
    readonly property color cPanel: Tokens.card.color          // layouts panel = Settings card
    readonly property color cZone: Tokens.m3surfaceContainerLow            // snap-assist zone = Settings content pane
    readonly property color cTile: Tokens.m3surfaceContainerHighest
    readonly property color cLine: Tokens.card.border
    readonly property color cText: Tokens.m3onSurface
    readonly property color cTextDim: Tokens.colOnLayer1

    // ---------------- data: one batched request on Hyprland's socket (~2 ms, no process) ----------------
    property var afterFetch: []
    function fetchThen(fn) {
        afterFetch.push(fn);
        if (!fetch.running) fetch.running = true;
    }
    Socket {
        id: fetch
        path: Quickshell.env("XDG_RUNTIME_DIR") + "/hypr/" + Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") + "/.socket.sock"
        property bool running: false
        property string buf: ""
        onRunningChanged: if (running) { buf = ""; connected = true; }
        onConnectedChanged: {
            if (connected) {
                write("[[BATCH]]j/monitors;j/clients;j/getoption general:gaps_out;j/getoption general:gaps_in;j/getoption decoration:rounding;j/getoption plugin:hyprbars:bar_height");
                flush();
            } else if (running) {
                running = false;
                root.ingest(buf.split("\n\n\n"));
            }
        }
        parser: SplitParser { splitMarker: ""; onRead: data => fetch.buf += data }
        onError: e => { if (e !== 1) { console.warn("snap: hyprland socket error", e); running = false; root.runAfter(); } }
    }
    // an answer that never comes must not hold up every later key and drag
    Timer { interval: 1500; running: fetch.running; onTriggered: { console.warn("snap: no answer from Hyprland"); fetch.running = false; fetch.connected = false; root.runAfter(); } }
    function nums(css) { return String(css).trim().split(/\s+/).map(Number); }
    function ingest(parts) {
        try {
            const l = JSON.parse(parts[0]);
            for (const x of l) if (x.transform % 2) [x.width, x.height] = [x.height, x.width];     // hyprctl reports a rotated screen unrotated
            mons = l;
        } catch (e) {}
        offScreens = mons.filter(x => x.dpmsStatus === false).map(x => x.name);
        try { clients = JSON.parse(parts[1]); } catch (e) {}
        try {
            const g = JSON.parse(parts[2]);
            const v = g.css !== undefined ? nums(g.css) : [g.int, g.int, g.int, g.int];
            gapsOut = v.length === 4 ? v : [v[0], v[0], v[0], v[0]];
        } catch (e) {}
        try { const g = JSON.parse(parts[3]); gapsIn = g.css !== undefined ? nums(g.css)[0] : g.int; } catch (e) {}
        try { rounding = JSON.parse(parts[4]).int ?? Tokens.radius.windowRounding; } catch (e) {}
        try { titleBar = JSON.parse(parts[5]).int ?? 0; } catch (e) {} // no such option without the plugin
        runAfter();
    }
    function runAfter() {
        const fns = afterFetch;
        afterFetch = [];
        for (const f of fns) f();
    }
    Component.onCompleted: fetchThen(() => {})

    // ---------------- geometry ----------------
    function monAt(x, y) {
        for (const m of mons) {
            const W = m.width / m.scale, H = m.height / m.scale;
            if (x >= m.x && x < m.x + W && y >= m.y && y < m.y + H) return m;
        }
        return mons.find(m => m.focused) ?? mons[0] ?? null;
    }
    function mW(m) { return m.width / m.scale; }
    function mH(m) { return m.height / m.scale; }
    // the area windows snap into: monitor minus reserved space (top bar) minus outer gaps
    function workArea(m) {
        const r = m.reserved ?? [0, 0, 0, 0];
        return { x: m.x + r[0] + gapsOut[3], y: m.y + r[1] + gapsOut[0],
                 w: mW(m) - r[0] - r[2] - gapsOut[1] - gapsOut[3], h: mH(m) - r[1] - r[3] - gapsOut[0] - gapsOut[2] };
    }
    function maxArea(m) {
        const r = m.reserved ?? [0, 0, 0, 0];
        return { x: m.x + r[0], y: m.y + r[1], w: mW(m) - r[0] - r[2], h: mH(m) - r[1] - r[3] };
    }
    // outer rect (title bar + border included) of a fractional zone; zones are 2*gaps_in apart like tiles
    function fracRect(m, f) {
        const A = workArea(m), g = gapsIn;
        // boundaries in a space 2g wider than the work area, so every zone is f * (A.w + 2g) - 2g wide
        const x0 = A.x + f[0] * (A.w + 2 * g);
        const x1 = A.x + (f[0] + f[2]) * (A.w + 2 * g) - 2 * g;
        const y0 = A.y + f[1] * (A.h + 2 * g);
        const y1 = A.y + (f[1] + f[3]) * (A.h + 2 * g) - 2 * g;
        return { x: Math.round(x0), y: Math.round(y0), w: Math.round(x1) - Math.round(x0), h: Math.round(y1) - Math.round(y0) };
    }
    function zoneRect(m, key) {
        if (key === "max") return maxArea(m);
        if (edgeFrac[key]) return fracRect(m, edgeFrac[key]);
        return null;
    }

    // ---------------- panel geometry (overlay-local coordinates) ----------------
    readonly property var surfMon: dragMon ?? (mons.find(m => m.focused) ?? mons[0] ?? null)
    readonly property real thumbH: {
        if (!surfMon) return 56;
        const A = workArea(surfMon);
        return Math.round(thumbW * A.h / A.w);
    }
    readonly property real panelW: 3 * thumbW + 2 * thumbSp + 2 * panelPad
    readonly property real panelH: 2 * thumbH + thumbSp + 2 * panelPad
    property real panelX: 0
    property real panelY: 0
    function dragPanelPos(m) {
        panelX = Math.round((mW(m) - panelW) / 2);
        panelY = (m.reserved?.[1] ?? 0) + 8;
    }
    // layout/zone under an overlay-local point, or [-1, -1]
    function panelHit(lx, ly) {
        const px = lx - panelX - panelPad, py = ly - panelY - panelPad;
        for (let li = 0; li < layouts.length; li++) {
            const tx = (li % 3) * (thumbW + thumbSp), ty = Math.floor(li / 3) * (thumbH + thumbSp);
            if (px < tx || px >= tx + thumbW || py < ty || py >= ty + thumbH) continue;
            const fx = (px - tx) / thumbW, fy = (py - ty) / thumbH;
            const zs = layouts[li];
            for (let zi = 0; zi < zs.length; zi++) {
                const f = zs[zi];
                if (fx >= f[0] && fx < f[0] + f[2] && fy >= f[1] && fy < f[1] + f[3]) return [li, zi];
            }
        }
        return [-1, -1];
    }

    // ---------------- drag ----------------
    function dragBegin(a) {
        const addr = a[1];
        const box = { x: +a[4], y: +a[5], w: +a[6], h: +a[7] };
        ext = [+a[8], +a[9], +a[10], +a[11]];
        lingering = false;
        endAssist(false);
        if (mode === "pick" || mode === "menu") closePick();
        dragAddr = addr;
        dragging = true;
        zone = ""; panelOpen = false; hoverL = -1; hoverZ = -1;
        cx = +a[2]; cy = +a[3];
        if (snapped[addr]) {
            // dragged out of a snap: back to the size it had before, under the cursor
            const m = monAt(cx, cy), s = m ? oldBox(addr, m) : saved[addr];
            if (s) Hyprland.dispatch(`function() hl.plugin.snapdrag.regrab(${s.w}, ${s.h}) end`);
            const sn = snapped; delete sn[addr]; snapped = sn; tellSnapped();
        } else {
            keep(addr, box);
            fetchThen(() => keep(addr, box));      // the screens as they are now
        }
        fetchThen(() => {
            if (!dragging) return;
            dragMon = monAt(cx, cy);
            mode = "drag";
            track(cx, cy);
        });
    }
    function track(x, y) {
        cx = x; cy = y;
        if (mode !== "drag") return;
        const m = monAt(x, y);
        if (!m) return;
        if (m !== dragMon) { dragMon = m; panelOpen = false; }
        const W = mW(m), H = mH(m), lx = x - m.x, ly = y - m.y;
        dragPanelPos(m);
        // snap layouts panel: opens when the cursor reaches the top centre, stays while it's over it
        const inPanelBand = lx >= panelX - 30 && lx <= panelX + panelW + 30 && ly <= panelY + panelH + 24;
        if ((ly <= edge && lx >= panelX && lx <= panelX + panelW) || (panelOpen && inPanelBand)) {
            panelOpen = true;
            const h = panelHit(lx, ly);
            hoverL = h[0]; hoverZ = h[1];
            setZone(hoverL >= 0 ? "panel" : "");
            return;
        }
        panelOpen = false; hoverL = -1; hoverZ = -1;
        const onL = lx <= edge, onR = lx >= W - 1 - edge, onT = ly <= edge;
        let z = "";
        if (onL) z = ly < corner ? "tl" : ly > H - corner ? "bl" : "left";
        else if (onR) z = ly < corner ? "tr" : ly > H - corner ? "br" : "right";
        else if (onT) z = lx < corner ? "tl" : lx > W - corner ? "tr" : "max";
        if (!z && zone && zone !== "panel") {
            // hysteresis: leaving the edge a little keeps the preview (Windows does the same)
            const nearL = lx <= leave, nearR = lx >= W - 1 - leave, nearT = ly <= leave, nearB = ly >= H - 1 - leave;
            if ((zone === "left" && nearL) || (zone === "right" && nearR) || (zone === "max" && nearT)
                || (zone === "tl" && (nearL || nearT)) || (zone === "tr" && (nearR || nearT))
                || (zone === "bl" && nearL) || (zone === "br" && nearR))
                z = zone;
        }
        setZone(z);
    }
    function setZone(z) {
        const m = dragMon;
        let r = null;
        if (z === "panel" && hoverL >= 0) r = fracRect(m, layouts[hoverL][hoverZ]);
        else if (z && z !== "panel") r = zoneRect(m, z);
        if (r) root.previewShowReq(r.x - m.x, r.y - m.y, r.w, r.h, z === "max");
        else root.previewHideReq();
        zone = z;
    }
    function dragEnd(a) {
        if (!dragging) return;
        cx = +a[2]; cy = +a[3];
        track(cx, cy);
        // let go before the screens were read: dragMon is still the one of the time before
        const addr = dragAddr, m = mode === "drag" ? dragMon : monAt(cx, cy), z = zone, L = hoverL, Z = hoverZ;
        dragStop();
        if (!m || !z) return inReach(addr, m);
        if (z === "max") {
            snapTo(addr, "max", null, -1, false);
        } else if (z === "panel" && L >= 0) {
            snapTo(addr, "L" + L + ":" + Z, layouts[L][Z], L, false, m);
            offerAssist(addr, m, layouts[L][Z], layouts[L].filter((f, i) => i !== Z));
        } else if (edgeFrac[z]) {
            snapTo(addr, z, edgeFrac[z], -1, false, m);
            offerAssist(addr, m, edgeFrac[z], edgeRest[z].map(k => edgeFrac[k]));
        }
    }
    function dragStop() {
        dragging = false;
        panelOpen = false;
        zone = "";
        mode = "";
        root.previewHideReq();
        linger();
    }
    Timer { id: lingerT; interval: Math.max(root.anim, Tokens.reduceMotion ? Tokens.reducedFade : 0) + 40; onTriggered: root.lingering = false }
    function linger() { lingering = true; lingerT.restart(); }

    // ---------------- placing windows ----------------
    // fs: the window is maximized (Hyprland "maximized" fullscreen) right now
    function snapTo(addr, key, frac, layout, fs, m) {
        if (key !== "max" && tiled(addr)) return;
        const unmax = smallLua(addr);
        if (key === "max") {
            focusStill(addr, `hl.dispatch(hl.dsp.window.fullscreen({ mode = "maximized", action = "set", window = "address:${addr}" })); `);
            return; // Hyprland itself keeps the size from before
        } else {
            const r = fracRect(m, frac);
            // a maximized window has its size from before again now: that is the one to go back to (snap:was)
            const was = fs && !snapped[addr] ? `local w = hl.get_window("address:${addr}"); if w then hl.dispatch(hl.dsp.event(string.format("snap:was,${addr},%d,%d,%d,%d", math.floor(w.at.x), math.floor(w.at.y), math.floor(w.size.x), math.floor(w.size.y)))) end; ` : "";
            Hyprland.dispatch(`function() ${fs ? unmax + was : ""}hl.plugin.snapdrag.place("${addr}", ${r.x}, ${r.y}, ${r.w}, ${r.h}) end`);
        }
        const sn = snapped; sn[addr] = { key: zoneKey(frac, key), frac: frac, layout: layout }; snapped = sn; tellSnapped();
    }
    // a layout zone that is a half or a quarter behaves like one for SUPER+arrows
    function zoneKey(frac, key) {
        if (frac) for (const k in edgeFrac) if (edgeFrac[k].every((v, i) => Math.abs(v - frac[i]) < .001)) return k;
        return key;
    }
    // focus without Hyprland moving the pointer to the middle of the window (hypr/custom/still.lua); extra runs with it.
    // With a rect (where the window goes) the pointer does go along when it is outside: the next move would take the focus away
    function focusStill(addr, extra, r) {
        const over = r ? `c and c.x >= ${r.x} and c.x < ${r.x + r.w} and c.y >= ${r.y} and c.y < ${r.y + r.h}` : "true";
        Hyprland.dispatch(`function() local c, nw = hl.get_cursor_pos(), hl.get_config("cursor.no_warps"); if ${over} then hl.config({ cursor = { no_warps = true } }) end; pcall(function() ${r ? extra : ""}hl.dispatch(hl.dsp.focus({ window = "address:${addr}" })); ${r ? "" : extra}end); hl.config({ cursor = { no_warps = nw == true or nw == 1 } }) end`);
    }
    // never seen unsnapped: the default floating size, centred (custom/rules.lua)
    function usualBox(m) {
        const A = maxArea(m), w = Math.round(mW(m) * .62), h = Math.round(mH(m) * .68);
        return { x: Math.round(A.x + (A.w - w) / 2), y: Math.round(A.y + (A.h - h) / 2), w: w, h: h };
    }
    // the size a window had before it was maximized, when that was not a size at all (it opened maximized): the usual one
    function keepOld(addr, box) {
        const m = monAt(box.x + box.w / 2, box.y + box.h / 2), A = m ? maxArea(m) : null;
        if (A && box.w >= A.w - 8 && box.h >= A.h - titleBar - 8) { const sv = saved; delete sv[addr]; saved = sv; }
        else keep(addr, box);
    }
    function keep(addr, box) {
        const m = monAt(box.x + box.w / 2, box.y + box.h / 2), sv = saved;
        sv[addr] = { x: box.x, y: box.y, w: box.w, h: box.h, area: m ? maxArea(m) : null };
        saved = sv;
    }
    // where it goes back to on screen m: its old place, or, when the screen is another one or has changed, the same place there as far as it fits
    function oldBox(addr, m) {
        const s = saved[addr], o = s?.area, A = maxArea(m);
        if (!s) return usualBox(m);
        if (!o || o.x === A.x && o.y === A.y && o.w === A.w && o.h === A.h) return s;
        const top = Math.max(0, Math.min(titleBar, s.y - o.y)), w = Math.min(s.w, A.w), h = Math.min(s.h, A.h - top);
        return { x: Math.round(A.x + Math.max(0, Math.min(s.x - o.x, A.w - w))), y: Math.round(A.y + Math.max(top, Math.min(s.y - o.y, A.h - h))), w: Math.round(w), h: Math.round(h) };
    }
    // back from maximised, or from real full screen
    function smallLua(addr) {
        return `local f = hl.get_window("address:${addr}"); hl.dispatch(hl.dsp.window.fullscreen({ mode = f and (f.fullscreen or 0) & 2 ~= 0 and "fullscreen" or "maximized", action = "unset", window = "address:${addr}" })); `;
    }
    // a tile stays in its place: only a floating window can go into a zone (the plugin refuses the others)
    function tiled(addr) { return clients.find(c => c.address === addr)?.floating === false; }
    function restore(addr, fs, box, m) {
        if (fs) {
            // Hyprland puts a maximized window back where it was by itself, also into the zone it was snapped to
            Hyprland.dispatch(`function() ${smallLua(addr)}end`);
            return;
        }
        const sn = snapped; delete sn[addr]; snapped = sn; tellSnapped();
        const s = oldBox(addr, m);
        Hyprland.dispatch(`function() hl.plugin.snapdrag.place("${addr}", ${s.x}, ${s.y}, ${s.w}, ${s.h}, true) end`);
    }

    // A window left with its title bar behind the top bar, or nearly off the screen, comes back as far as it must (reach.js).
    // m: the screen it was dropped on; null = the one it is on
    function inReach(addr, m) {
        fetchThen(() => {
            const c = clients.find(x => x.address === addr);
            if (!c || !c.floating || c.fullscreen || dragging) return;
            const at = mons.find(x => x.id === (m ? m.id : c.monitor));
            if (!at) return;
            const own = (c.tags ?? []).some(t => /^nx-(nobar|csd)\*?$/.test(t));
            const p = Reach.reach({ x: c.at[0], y: c.at[1], w: c.size[0], h: c.size[1] }, own ? 0 : titleBar, [at, ...mons.filter(x => x !== at)].map(maxArea));
            if (p) Hyprland.dispatch(`function() hl.plugin.snapdrag.place("${addr}", ${p.x}, ${p.y}, ${c.size[0]}, ${c.size[1]}, true) end`);
        });
    }

    // ---------------- keyboard (SUPER+arrows), Windows rules ----------------
    readonly property var keyMap: ({
        left:  { right: "restore", tr: "tl", br: "bl", tl: "tl", bl: "bl", left: "left", max: "left", "": "left" },
        right: { left: "restore", tl: "tr", bl: "br", tr: "tr", br: "br", right: "right", max: "right", "": "right" },
        up:    { left: "tl", right: "tr", bl: "left", br: "right", tl: "tl", tr: "tr", max: "max", "": "max" },
        down:  { max: "restore", left: "bl", right: "br", tl: "left", tr: "right", bl: "bl", br: "br", "": "minimize" }
    })
    function onKey(dir, a) {
        const addr = a[1], box = { x: +a[2], y: +a[3], w: +a[4], h: +a[5] }, fs = +a[6] !== 0;
        if (mode === "pick" || mode === "menu") closePick();
        endAssist(false);
        fetchThen(() => {
            const m = monAt(box.x + box.w / 2, box.y + box.h / 2);
            if (!m) return;
            let cur = fs ? "max" : (snapped[addr]?.key ?? "");
            if (cur === "max" && !fs) cur = "";
            let next = keyMap[dir][cur];
            if (next === undefined) next = dir === "down" ? "restore" : keyMap[dir][""];   // layout zones
            if (next === cur && (fs || !edgeFrac[cur])) return;       // the same zone again: it may have been moved out of it
            if (!fs && !snapped[addr] && !tiled(addr)) keep(addr, box);
            if (next === "restore") restore(addr, fs, box, m);
            else if (next === "minimize") Hyprland.dispatch(`function() if NXMIN and NXMIN.minimize then NXMIN.minimize("${addr}") else hl.dispatch(hl.dsp.window.move({ workspace = "special:minimized", follow = false, window = "address:${addr}" })) end end`);
            else if (next === "max") snapTo(addr, "max", null, -1, fs, m);
            else snapTo(addr, next, edgeFrac[next], -1, fs, m);
        });
    }

    // ---------------- SUPER+Z picker ----------------
    function openPick(a) {
        const addr = a[1], box = { x: +a[2], y: +a[3], w: +a[4], h: +a[5] }, fs = +a[6] !== 0;
        endAssist(false);
        fetchThen(() => {
            if (tiled(addr)) return;
            const m = monAt(box.x + box.w / 2, box.y + box.h / 2);
            if (!m) return;
            dragMon = m;
            pickAddr = addr; pickFs = fs ? 1 : 0; pickBox = box;
            // under the window's maximize button, like Windows 11 (clamped to the screen)
            const bx = box.x + box.w - 52 - m.x, by = box.y - m.y + 4;
            panelX = Math.round(Math.max(8, Math.min(mW(m) - panelW - 8, bx - panelW / 2)));
            panelY = Math.round(Math.max((m.reserved?.[1] ?? 0) + 8, Math.min(mH(m) - panelH - 8, by)));
            hoverL = -1; hoverZ = -1;
            lingering = false;
            mode = "pick";
            panelOpen = true;
        });
    }
    function closePick() {
        if (mode !== "pick" && mode !== "menu") return;
        mode = ""; panelOpen = false; hoverL = -1; hoverZ = -1;
        root.previewHideReq();
        linger();
    }
    // ---------------- window menu (WindowMenu.qml) ----------------
    property var menuWin: null             // hyprctl's client
    property var menuItems: []
    property int menuAt: -1
    property real menuX: 0
    property real menuY: 0
    // px, py: the pointer; without them (ALT+Space) the menu hangs under the title bar
    function openMenu(addr, px, py) {
        if (mode === "menu" && menuWin?.address === addr && px === undefined) { closePick(); return; }
        if (dragging) return;
        endAssist(false);
        fetchThen(() => {
            const c = clients.find(x => x.address === addr);
            const m = c ? (px === undefined ? mons.find(x => x.id === c.monitor) : monAt(px, py)) : null;
            if (!m) return;
            const has = t => (c.tags ?? []).some(x => x === t || x === t + "*"), dialog = has("nx-modal"), big = c.fullscreen !== 0;
            menuWin = c;
            menuItems = [
                { id: "min", icon: "minimize", text: "Minimize", off: dialog },
                { id: "max", icon: big ? "close_fullscreen" : "open_in_full", text: big ? "Restore" : "Maximize", off: dialog },
                { line: true },
                { id: "left", icon: "splitscreen_left", text: "Snap to the left", off: dialog || !c.floating },
                { id: "right", icon: "splitscreen_right", text: "Snap to the right", off: dialog || !c.floating },
                { id: "layouts", icon: "dashboard", text: "Snap layouts…", off: dialog || !c.floating },
                { line: true },
                { id: "pin", icon: "keep", text: "Keep on all desktops", on: c.pinned, off: !c.floating || big },
                { id: "prev", icon: "arrow_back", text: "Move to the previous desktop", off: c.pinned || !(c.workspace?.id > 1) },
                { id: "next", icon: "arrow_forward", text: "Move to the next desktop", off: c.pinned || !(c.workspace?.id > 0) },
                { line: true },
                { id: "close", icon: "close", text: "Close" }
            ];
            const w = 268, h = menuItems.reduce((t, i) => t + (i.line ? 9 : 34), 12);
            const x = (px ?? c.at[0]) - m.x, y = (py ?? Math.max(c.at[1], m.y + (m.reserved?.[1] ?? 0) + 4)) - m.y;
            menuX = Math.round(Math.max(8, Math.min(mW(m) - w - 8, x)));
            menuY = Math.round(Math.max(8, y + h > mH(m) - 8 ? Math.min(mH(m) - h - 8, y - h) : y));
            menuAt = px === undefined ? 0 : -1;
            dragMon = m;
            lingering = false;
            mode = "menu";
        });
    }
    function menuStep(by) {
        const n = menuItems.length;
        let i = menuAt < 0 && by < 0 ? n : menuAt;
        for (let k = 0; k < n; k++) {
            i = (i + by + n) % n;
            if (!menuItems[i].line && !menuItems[i].off) { menuAt = i; return; }
        }
    }
    // once the menu has given the keyboard back: Hyprland then focuses the window under the pointer, on the desktop left behind
    Timer { id: menuCarry; property string lua: ""; interval: 120; onTriggered: Hyprland.dispatch(lua) }
    function menuPick(id) {
        const c = menuWin, addr = c.address, fs = c.fullscreen !== 0, m = mons.find(x => x.id === c.monitor) ?? dragMon;
        const box = { x: c.at[0], y: c.at[1], w: c.size[0], h: c.size[1] };
        closePick();
        if (id === "min") Hyprland.dispatch(`function() if NXMIN and NXMIN.minimize then NXMIN.minimize("${addr}") else hl.dispatch(hl.dsp.window.move({ workspace = "special:minimized", follow = false, window = "address:${addr}" })) end end`);
        else if (id === "max") { if (fs) restore(addr, true, box, m); else snapTo(addr, "max", null, -1, false, m); }
        else if (id === "left" || id === "right") {
            if (!fs && !snapped[addr]) keep(addr, box);
            snapTo(addr, id, edgeFrac[id], -1, fs, m);
            offerAssist(addr, m, edgeFrac[id], edgeRest[id].map(k => edgeFrac[k]));
        } else if (id === "layouts") openPick(["pick", addr, box.x, box.y, box.w, box.h, c.fullscreen]);
        else if (id === "pin") Hyprland.dispatch(`hl.dsp.window.pin({ window = "address:${addr}" })`);
        else if (id === "prev" || id === "next") { menuCarry.lua = `function() hl.dispatch(hl.dsp.focus({ window = "address:${addr}" })); NXCARRY.carry("r${id === "prev" ? "-1" : "+1"}") end`; menuCarry.restart(); }
        else if (id === "close") Hyprland.dispatch(`hl.dsp.window.close({ window = "address:${addr}" })`);
    }

    // [x, y, w, h] as fractions -> words, for screen readers ("Layout 2: left, 67 percent wide")
    function zoneName(f, l, z) {
        const h = f[2] > .99 ? "" : f[0] < .01 ? "left" : f[0] + f[2] > .99 ? "right" : "middle";
        const v = f[3] > .99 ? "" : f[1] < .01 ? "top" : f[1] + f[3] > .99 ? "bottom" : "centre";
        return "Layout " + (l + 1) + ": " + ([v, h].filter(x => x).join(" ") || "full screen") + ", " + Math.round(f[2] * 100) + " percent wide";
    }
    function pickHover(l, z) {
        hoverL = l; hoverZ = z;
        if (l < 0) { root.previewHideReq(); return; }
        const m = dragMon, r = fracRect(m, layouts[l][z]);
        root.previewShowReq(r.x - m.x, r.y - m.y, r.w, r.h, false);
    }
    function pickApply(l, z) {
        const addr = pickAddr, m = dragMon, fs = pickFs !== 0;
        if (!fs && !snapped[addr] && pickBox) keep(addr, pickBox);
        closePick();
        snapTo(addr, "L" + l + ":" + z, layouts[l][z], l, fs, m);
        offerAssist(addr, m, layouts[l][z], layouts[l].filter((f, i) => i !== z));
    }

    // ---------------- keyboard in the picker and in Snap Assist (Windows 11 Win+Z / Snap Assist) ----------------
    property int assistSel: 0
    function snapKey(event) {
        const k = event.key;
        if (mode === "menu") {
            if (k === Qt.Key_Down || k === Qt.Key_Tab) menuStep(1);
            else if (k === Qt.Key_Up || k === Qt.Key_Backtab) menuStep(-1);
            else if (k === Qt.Key_Home) { menuAt = -1; menuStep(1); }
            else if (k === Qt.Key_End) { menuAt = -1; menuStep(-1); }
            else if (k === Qt.Key_Return || k === Qt.Key_Enter || k === Qt.Key_Space) { if (menuItems[menuAt] && !menuItems[menuAt].off) menuPick(menuItems[menuAt].id); }
            else return;
            event.accepted = true;
        } else if (mode === "pick") {
            // digit row by physical key (xkb keycodes 10..15 = 1..6), so it also works on AZERTY
            const sc = event.nativeScanCode ?? 0;
            const dg = sc >= 10 && sc <= 15 ? sc - 9 : (k >= Qt.Key_1 && k <= Qt.Key_6 ? k - Qt.Key_0 : 0);
            let L = hoverL, Z = hoverZ;
            if (dg > 0 && dg <= layouts.length) { L = dg - 1; Z = 0; }
            else if (k === Qt.Key_Return || k === Qt.Key_Enter || k === Qt.Key_Space) {
                event.accepted = true;
                if (L >= 0) pickApply(L, Z);
                return;
            } else if (k === Qt.Key_Right || k === Qt.Key_Tab || k === Qt.Key_Left || k === Qt.Key_Backtab) {
                if (L < 0) { L = 0; Z = 0; }
                else { const n = layouts[L].length; Z = (Z + ((k === Qt.Key_Left || k === Qt.Key_Backtab) ? n - 1 : 1)) % n; }
            } else if (k === Qt.Key_Down || k === Qt.Key_Up) {
                if (L < 0) { L = 0; Z = 0; }
                else { L = (L + (k === Qt.Key_Down ? 3 : layouts.length - 3)) % layouts.length; Z = Math.min(Z, layouts[L].length - 1); }
            } else return;
            event.accepted = true;
            pickHover(L, Z);
        } else if (mode === "assist") {
            const n = assistWins.length;
            if (!n) return;
            if (k === Qt.Key_Return || k === Qt.Key_Enter || k === Qt.Key_Space) {
                event.accepted = true;
                assistPick(assistWins[Math.min(assistSel, n - 1)]);
                return;
            }
            let d = 0;
            if (k === Qt.Key_Right || k === Qt.Key_Down || k === Qt.Key_Tab) d = 1;
            else if (k === Qt.Key_Left || k === Qt.Key_Up || k === Qt.Key_Backtab) d = -1;
            else return;
            assistSel = (assistSel + d + n) % n;
            event.accepted = true;
        }
    }

    // tests / scripting: qs -c mission ipc call snap state | key <1..6|left|right|up|down|tab|enter|esc>
    IpcHandler {
        target: "snap"
        function state(): string {
            return JSON.stringify({ mode: root.mode, screen: root.surfMon?.name ?? "", layout: root.hoverL, zone: root.hoverZ,
                                    assistWins: root.assistWins.length, assistSel: root.assistSel, menu: root.mode === "menu" ? root.menuItems[root.menuAt]?.id ?? "" : null,
                                    reduce: Tokens.reduceMotion, motionScale: Tokens.motionScale });
        }
        function key(name: string): void {
            if (name === "esc") { root.closePick(); root.endAssist(true); return; }
            const map = { left: Qt.Key_Left, right: Qt.Key_Right, up: Qt.Key_Up, down: Qt.Key_Down, tab: Qt.Key_Tab, enter: Qt.Key_Return,
                          "1": Qt.Key_1, "2": Qt.Key_2, "3": Qt.Key_3, "4": Qt.Key_4, "5": Qt.Key_5, "6": Qt.Key_6 };
            if (map[name] !== undefined) root.snapKey({ key: map[name], accepted: false });
        }
    }

    // ---------------- Snap assist ----------------
    // own: the zone the window went into; fracs: the others. Only zones that are still free are offered (free.js)
    function offerAssist(addr, m, own, fracs) {
        fetchThen(() => {
            if (dragging || mode === "pick") return;      // already busy with the next window
            const me = clients.find(c => c.address === addr);
            const ws = me?.workspace?.id ?? m.activeWorkspace?.id;
            let wins = clients.filter(c => c.mapped && !c.hidden && c.address !== addr && c.workspace?.id === ws
                                             && c.floating && !c.fullscreen && c.monitor === m.id && !c.pinned
                                             && !(c.tags ?? []).some(t => /^nx-modal\*?$/.test(t)));   // a dialog belongs to its window
            const open = Free.free(own, fracs, wins.map(c => ({ id: c.address, x: c.at[0], y: c.at[1], w: c.size[0], h: c.size[1] })), f => fracRect(m, f));
            wins = wins.filter(c => open.wins.includes(c.address));
            fracs = open.zones;
            if (!me || !wins.length || !fracs.length) return;
            wins.sort((a, b) => a.focusHistoryID - b.focusHistoryID);
            assistMon = m;
            dragMon = m;
            assistWins = wins;
            assistZones = fracs.map(f => ({ frac: f, rect: fracRect(m, f) }));
            assistSel = 0;
            lingering = false;
            mode = "assist";
        });
    }
    function assistPick(c) {
        const z = assistZones[0];
        if (!z) return endAssist(true);
        const r = z.rect;
        if (!snapped[c.address]) keep(c.address, { x: c.at[0], y: c.at[1], w: c.size[0], h: c.size[1] });
        focusStill(c.address, `hl.plugin.snapdrag.place("${c.address}", ${r.x}, ${r.y}, ${r.w}, ${r.h}); `, r);
        const sn = snapped; sn[c.address] = { key: zoneKey(z.frac, "assist"), frac: z.frac, layout: -1 }; snapped = sn; tellSnapped();
        const rest = assistWins.filter(w => w.address !== c.address);
        const zs = assistZones.slice(1);
        if (!rest.length || !zs.length) return endAssist(true);
        assistWins = rest;
        assistZones = zs;
        assistSel = 0;
    }
    function endAssist(fade) {
        if (mode !== "assist") return;
        mode = "";
        assistZones = [];
        if (!fade) assistWins = [];     // instant end; a faded end keeps the cards until the panel is gone
        else linger();
    }

    // ---------------- events ----------------
    Connections {
        target: Hyprland
        function onRawEvent(ev) {
            if (ev.name === "snapdrag") {
                const a = ev.data.split(",");
                if (a[0] === "move") { if (root.dragging) root.track(+a[1], +a[2]); }
                else if (a[0] === "begin") root.dragBegin(a);
                else if (a[0] === "end") root.dragEnd(a);
                return;
            }
            if (ev.name === "custom") {
                const d = ev.data;
                if (!d.startsWith("snap:")) return;
                const a = d.slice(5).split(",");
                if (a[0].startsWith("key:")) root.onKey(a[0].slice(4), a);
                else if (a[0] === "was") root.keepOld(a[1], { x: +a[2], y: +a[3], w: +a[4], h: +a[5] });
                else if (a[0] === "reach") root.inReach(a[1], null);
                else if (a[0] === "menu") root.openMenu(a[1]);
                else if (a[0] === "menuat") root.openMenu(a[1], +a[2], +a[3]);
                else if (a[0] === "pick") { if (root.mode === "pick") root.closePick(); else root.openPick(a); }
                return;
            }
            if (ev.name === "closewindow") {
                const addr = "0x" + ev.data;
                if (root.dragging && root.dragAddr === addr) root.dragStop();
                if (root.snapped[addr]) { const sn = root.snapped; delete sn[addr]; root.snapped = sn; root.tellSnapped(); }
                if (root.saved[addr]) { const sv = root.saved; delete sv[addr]; root.saved = sv; }
                if (root.mode === "menu" && root.menuWin?.address === addr || root.mode === "pick" && root.pickAddr === addr) root.closePick();
                if (root.mode === "assist") {
                    const at = root.assistWins.findIndex(w => w.address === addr);
                    root.assistWins = root.assistWins.filter(w => w.address !== addr);
                    if (!root.assistWins.length) root.endAssist(true);
                    // one before the chosen one closed: the same window stays chosen
                    else root.assistSel = Math.min(at >= 0 && at < root.assistSel ? root.assistSel - 1 : root.assistSel, root.assistWins.length - 1);
                }
            } else if (ev.name === "configreloaded" || ev.name === "monitoraddedv2" || ev.name === "monitorremovedv2") {
                // the picker, menu or assist was on a screen that is gone
                root.fetchThen(() => { if (root.interactive && !root.mons.some(m => m.name === root.dragMon?.name)) { root.closePick(); root.endAssist(false); } });
            } else if (root.mode === "assist" && (ev.name === "workspacev2" || ev.name === "openwindow")) {
                root.endAssist(true);
            }
        }
    }

    function toplevelFor(addr) {
        const vals = ToplevelManager.toplevels.values;
        for (let i = 0; i < vals.length; i++)
            if ("0x" + vals[i].HyprlandToplevel?.address === addr) return vals[i];
        return null;
    }

    // ---------------- the overlay ----------------
    signal previewShowReq(real x, real y, real w, real h, bool isMax)
    signal previewHideReq()

    // one pre-mapped overlay per screen (Variants over Quickshell.screens, as in nexus-splash and end-4's
    // Overview); `mine` = the screen Snap is working on
    Variants {
        model: Quickshell.screens
        PanelWindow {
            id: win
            required property var modelData
            readonly property bool mine: modelData.name === (root.surfMon?.name ?? Quickshell.screens[0]?.name)
            // same rule as Mission's overlays (smoke layers:stray-overlays): on an output whose panel is off, Qt gets no
            // frame callbacks, so the double-buffered Overlay -> Background switch never commits; an idle window there
            // is "parked" (unmapped; destroying the surface needs no commit). A parked window maps again only when Snap
            // becomes active on it, so the new surface is created directly on the Overlay layer (re-mapping on Background
            // first and switching in the same instant left the first picker after the lid opened under the wallpaper).
            readonly property bool off: root.offScreens.includes(modelData.name)
            property bool parked: false
            onOffChanged: if (off && !(root.active && mine)) parked = true; else if (!off && !root.active) parked = false
            Connections {
                target: root
                function onActiveChanged() {
                    if (root.active && win.mine) win.parked = false;
                    else if (!root.active && win.off) win.parked = true;
                }
            }
            visible: (root.active && win.mine) || !win.parked
            screen: modelData
            color: "transparent"
            anchors { top: true; left: true; bottom: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            mask: root.interactive && win.mine ? null : noInput
            Region { id: noInput }
            WlrLayershell.layer: root.active && win.mine ? WlrLayer.Overlay : WlrLayer.Background
            WlrLayershell.namespace: "snap"
            WlrLayershell.keyboardFocus: root.interactive && win.mine ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            Item {
                id: content
                anchors.fill: parent
                visible: root.active && win.mine
                focus: true
                // the keyboard stays here, so what the arrow keys choose has to be said
                Accessible.role: Accessible.Pane
                Accessible.name: "Snap"
                readonly property string a11yCur: !win.mine ? "" : root.mode === "menu" ? (root.menuItems[root.menuAt]?.text ?? "")
                    : root.mode === "pick" && root.layouts[root.hoverL]?.[root.hoverZ] ? root.zoneName(root.layouts[root.hoverL][root.hoverZ], root.hoverL, root.hoverZ)
                    : root.mode === "assist" ? (root.assistWins[root.assistSel]?.title || root.assistWins[root.assistSel]?.class || "") : ""
                onA11yCurChanged: if (a11yCur.length > 0) Accessible.announce(a11yCur)
                Keys.onEscapePressed: { root.closePick(); root.endAssist(true); }
                Keys.onPressed: event => root.snapKey(event)

                // click outside the picker / assist dismisses it
                MouseArea {
                    anchors.fill: parent
                    enabled: root.interactive
                    acceptedButtons: Qt.AllButtons
                    onClicked: { root.closePick(); root.endAssist(true); }
                }

                // ---- snap preview: where the window will go ----
                Rectangle {
                    id: preview
                    property bool on: false
                    property bool instant: false
                    visible: opacity > 0
                    opacity: on ? 1 : 0
                    radius: root.rounding
                    color: Qt.rgba(root.cAccent.r, root.cAccent.g, root.cAccent.b, 0.16)
                    border.width: 1
                    border.color: Qt.rgba(root.cAccent.r, root.cAccent.g, root.cAccent.b, 0.55)
                    Behavior on opacity { Anim { type: Anim.DefaultEffects } }
                    Behavior on x { enabled: !preview.instant; Anim { type: Anim.StandardSmall; baseDuration: 180 } }
                    Behavior on y { enabled: !preview.instant; Anim { type: Anim.StandardSmall; baseDuration: 180 } }
                    Behavior on width { enabled: !preview.instant; Anim { type: Anim.StandardSmall; baseDuration: 180 } }
                    Behavior on height { enabled: !preview.instant; Anim { type: Anim.StandardSmall; baseDuration: 180 } }
                    function show(x, y, w, h, isMax) {
                        radius = isMax ? 0 : root.rounding;
                        if (!on || opacity < 0.05) {
                            // grow out of the cursor
                            instant = true;
                            const s = 120;
                            const lx = root.cx - (root.dragMon?.x ?? 0), ly = root.cy - (root.dragMon?.y ?? 0);
                            preview.x = Math.max(x, Math.min(x + w - s, lx - s / 2));
                            preview.y = Math.max(y, Math.min(y + h - s, ly - s / 2));
                            preview.width = Math.min(s, w); preview.height = Math.min(s, h);
                            instant = false;
                        }
                        preview.x = x; preview.y = y; preview.width = w; preview.height = h;
                        on = true;
                    }
                    function hide() { on = false; }
                    Connections {
                        target: root
                        function onPreviewShowReq(x, y, w, h, isMax) { if (win.mine) preview.show(x, y, w, h, isMax); else preview.hide(); }
                        function onPreviewHideReq() { preview.hide(); }
                    }
                }

                // ---- Snap layouts panel (drag to top centre, or SUPER+Z) ----
                Rectangle {
                    id: panel
                    readonly property bool shown: root.panelOpen && (root.mode === "drag" || root.mode === "pick") && win.mine
                    x: root.panelX
                    y: root.panelY + (shown || Tokens.reduceMotion ? 0 : -14)
                    width: root.panelW
                    height: root.panelH
                    opacity: shown ? 1 : 0
                    visible: opacity > 0
                    radius: Tokens.card.radius
                    color: root.cPanel
                    border.width: 1
                    border.color: Tokens.m3outline // 3:1 against a window of the same colour behind it
                    Behavior on opacity { Anim { type: Anim.DefaultEffects } }
                    Behavior on y { Anim { type: Anim.StandardSmall; baseDuration: 180 } }

                    // swallow clicks on the panel background (don't dismiss)
                    MouseArea { anchors.fill: parent; enabled: root.mode === "pick" }

                    Repeater {
                        model: root.layouts.length
                        delegate: Item {
                            id: thumb
                            required property int index
                            x: root.panelPad + (index % 3) * (root.thumbW + root.thumbSp)
                            y: root.panelPad + Math.floor(index / 3) * (root.thumbH + root.thumbSp)
                            width: root.thumbW
                            height: root.thumbH
                            Repeater {
                                model: root.layouts[thumb.index]
                                delegate: Rectangle {
                                    id: tile
                                    required property var modelData
                                    required property int index
                                    readonly property bool hot: root.hoverL === thumb.index && root.hoverZ === index
                                    readonly property real g: 2
                                    x: modelData[0] * thumb.width + (modelData[0] > .001 ? g : 0)
                                    y: modelData[1] * thumb.height + (modelData[1] > .001 ? g : 0)
                                    width: (modelData[0] + modelData[2]) * thumb.width - (modelData[0] + modelData[2] < .999 ? g : 0) - x
                                    height: (modelData[1] + modelData[3]) * thumb.height - (modelData[1] + modelData[3] < .999 ? g : 0) - y
                                    radius: Tokens.radius.unsharpenmore
                                    color: hot ? root.cAccent : root.cTile
                                    border.width: hot ? 0 : 1
                                    border.color: Tokens.m3outline // the fill alone has 1.3:1
                                    Accessible.role: Accessible.Button
                                    Accessible.name: root.zoneName(modelData, thumb.index, index)
                                    Accessible.selected: hot
                                    Accessible.onPressAction: if (root.mode === "pick") root.pickApply(thumb.index, index)
                                    Behavior on color { CAnim { baseDuration: Tokens.motion.fastEffects } }
                                    MouseArea {
                                        anchors.fill: parent
                                        enabled: root.mode === "pick"
                                        hoverEnabled: true
                                        onEntered: root.pickHover(thumb.index, tile.index)
                                        onExited: if (root.hoverL === thumb.index && root.hoverZ === tile.index) root.pickHover(-1, -1)
                                        onClicked: root.pickApply(thumb.index, tile.index)
                                    }
                                }
                            }
                        }
                    }
                }

                // ---- window menu ----
                WindowMenu {
                    x: root.menuX; y: root.menuY
                    shown: root.mode === "menu" && win.mine
                    entries: root.menuItems
                    current: root.menuAt
                    onPointed: i => root.menuAt = i
                    onPicked: id => { if (root.mode === "menu") root.menuPick(id); }
                }

                // ---- Snap assist: pick a window for the next free zone ----
                Rectangle {
                    id: assist
                    readonly property var zn: root.assistZones[0] ?? null
                    readonly property var mo: root.assistMon
                    readonly property bool shown: root.mode === "assist" && !!zn && !!mo && win.mine   // only the working screen builds cards
                    // geometry and cards are retained while the panel fades out (DMS FadePresence: retained = shown || opacity > 0)
                    readonly property var liveR: zn && mo ? ({ x: zn.rect.x - mo.x, y: zn.rect.y - mo.y, w: zn.rect.w, h: zn.rect.h }) : null
                    property var r: ({ x: 0, y: 0, w: 0, h: 0 })
                    onLiveRChanged: if (liveR) r = liveR
                    readonly property bool retained: shown || opacity > 0.001
                    x: r.x; y: r.y; width: r.w; height: r.h
                    radius: root.rounding
                    opacity: shown ? 1 : 0
                    visible: opacity > 0
                    color: root.cZone
                    border.width: 1
                    border.color: root.cLine
                    Behavior on opacity { Anim { type: Anim.DefaultEffects } }
                    MouseArea { anchors.fill: parent; enabled: assist.shown; onClicked: root.endAssist(true) }   // a click beside the pictures closes it
                    onOpacityChanged: if (opacity <= 0.001 && !shown && root.mode !== "assist") root.assistWins = []

                    readonly property int n: root.assistWins.length
                    readonly property int cols: Math.max(1, Math.min(n, Math.floor((width - 32 + 16) / (160 + 16)), Math.ceil(Math.sqrt(n * width / Math.max(1, height)))))
                    readonly property int rows: Math.max(1, Math.ceil(n / cols))
                    readonly property real cardW: Math.min(320, (width - 32 - (cols - 1) * 16) / cols)
                    readonly property real cardH: Math.min(cardW * 0.72 + 30, (height - 32 - (rows - 1) * 16) / rows)

                    Grid {
                        anchors.centerIn: parent
                        columns: assist.cols
                        spacing: 16
                        Repeater {
                            model: assist.retained ? root.assistWins : []
                            delegate: Item {
                                id: card
                                required property var modelData
                                required property int index
                                readonly property bool hot: cardMouse.containsMouse || root.assistSel === index
                                readonly property var entry: DesktopEntries.heuristicLookup(modelData.class ?? "")
                                readonly property string icon: entry?.icon ? ThemeIcons.path(entry.icon, true) : ""
                                Accessible.role: Accessible.Button
                                Accessible.name: modelData.title || modelData.class
                                Accessible.selected: hot
                                Accessible.onPressAction: root.assistPick(modelData)
                                width: assist.cardW
                                height: assist.cardH
                                Rectangle {
                                    id: shotFrame
                                    anchors { left: parent.left; right: parent.right; top: parent.top; bottom: label.top; bottomMargin: 8 }
                                    radius: Tokens.radius.verysmall
                                    color: root.cTile
                                    border.width: card.hot ? 2 : 0
                                    Behavior on border.width { Anim { type: Anim.FastEffects } }
                                    border.color: root.cAccent
                                    clip: true
                                    WindowShot {
                                        id: shot
                                        anchors.fill: parent
                                        anchors.margins: 2
                                        window: root.toplevelFor(card.modelData.address)
                                    }
                                    IconImage {
                                        anchors.centerIn: parent
                                        implicitSize: Math.min(parent.width, parent.height) * 0.4
                                        visible: !shot.hasContent && card.icon !== ""
                                        source: card.icon
                                    }
                                }
                                Row {
                                    id: label
                                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                                    height: 20
                                    spacing: 6
                                    IconImage {
                                        visible: card.icon !== ""
                                        implicitSize: 16
                                        anchors.verticalCenter: parent.verticalCenter
                                        source: card.icon
                                    }
                                    Text {
                                        width: parent.width - (card.icon !== "" ? 22 : 0)
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: card.modelData.title || (DesktopEntries.heuristicLookup(card.modelData.class ?? "")?.name ?? card.modelData.class)
                                        textFormat: Text.PlainText
                                        elide: Text.ElideRight
                                        color: card.hot ? root.cText : root.cTextDim
                                        Behavior on color { CAnim { baseDuration: Tokens.motion.fastEffects } }
                                        font.family: Tokens.font.main; font.pixelSize: Tokens.pixelSize.smallie
                                    }
                                }
                                MouseArea {
                                    id: cardMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    onEntered: root.assistSel = card.index
                                    onClicked: root.assistPick(card.modelData)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
