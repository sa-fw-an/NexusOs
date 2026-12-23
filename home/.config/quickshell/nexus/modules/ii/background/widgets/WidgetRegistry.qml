pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common
import qs.modules.ii.background.widgets.kit
import qs.modules.ii.background.widgets.homeserver
import qs.modules.ii.background.widgets.desk

/**
 * NexusOS desktop widget registry: the one place that lists every widget, plus the placed
 * instances (Config background.widgets.instances) and the Widget Store / widget menu state.
 *
 * Entry: { id, name, description, icon, category, sizes, component, legacy }
 *   component  Component of a DeskWidget subclass. The clock is "legacy": it keeps its own config key
 *              and loader in Background.qml and has no component.
 * Instance: { uid, type, x, y, size: "s"|"m"|"l", skin: ""|"flat"|"ink"|"cookie" }  ("" = follow global skin)
 *
 * Grid: cells of 160 px with 16 px gaps. S = 1x1, M = 2x1, L = 2x2 (iOS small / medium / large), placed on
 * half cells (88 px), so any two widgets line up. Everything about size and place goes through boxOf / snap.
 *
 * Adding a widget: subclass kit/DeskWidget (type, icon, title, body), add a Component + entry below.
 */
Singleton {
    id: root

    // ---------------------------------------------------------------- catalogue
    property Component serverStatusComponent: Component { ServerStatusWidget {} }
    property Component networkComponent: Component { NetworkWidget {} }
    property Component vitalsComponent: Component { VitalsWidget {} }
    property Component bigTimeComponent: Component { BigTimeWidget {} }
    property Component skyComponent: Component { SkyWidget {} }
    property Component beatComponent: Component { BeatWidget {} }
    property Component chargeComponent: Component { ChargeWidget {} }
    property Component todayComponent: Component { TodayWidget {} }

    readonly property var entries: [
        { id: "bigTime", name: Translation.tr("Time"), icon: "schedule", category: "Time", component: bigTimeComponent, sizes: ["s", "m"],
          description: Translation.tr("The time in large digits, with the date.") },
        { id: "today", name: Translation.tr("Calendar"), icon: "calendar_month", category: "Time", component: todayComponent, sizes: ["s", "m", "l"],
          description: Translation.tr("Today, this month and your next to-dos.") },
        { id: "sky", name: Translation.tr("Weather"), icon: "partly_cloudy_day", category: "Info", component: skyComponent, sizes: ["s", "m", "l"],
          description: Translation.tr("Current weather, the next hours and the next days.") },
        { id: "beat", name: Translation.tr("Music"), icon: "music_note", category: "Media", component: beatComponent, sizes: ["s", "m", "l"],
          description: Translation.tr("What is playing, with controls. Large adds a visualiser.") },
        { id: "vitals", name: Translation.tr("System"), icon: "monitor_heart", category: "System", component: vitalsComponent, sizes: ["s", "m", "l"],
          description: Translation.tr("CPU, memory and disk. Large adds history graphs.") },
        { id: "charge", name: Translation.tr("Battery"), icon: "battery_android_full", category: "System", component: chargeComponent, sizes: ["s", "m"],
          description: Translation.tr("Charge, time left, power and battery health.") },
        { id: "network", name: Translation.tr("Network"), icon: "lan", category: "System", component: networkComponent, sizes: ["s", "m", "l"],
          description: Translation.tr("Live speed, Wi-Fi, addresses and the tunnel.") },
        { id: "serverStatus", name: Translation.tr("Server"), icon: "dns", category: "System", component: serverStatusComponent, sizes: ["s", "m", "l"],
          description: Translation.tr("Uptime, load, services and who is connected.") },
        { id: "clock", name: Translation.tr("Clock"), icon: "nest_clock_farsight_analog", category: "Time", component: null, legacy: true, sizes: [],
          description: Translation.tr("The cookie clock. One per desktop.") }
    ]
    readonly property var skins: [
        { id: "flat", name: Translation.tr("Flat"), icon: "crop_din", description: "Same card as Settings." },
        { id: "ink", name: Translation.tr("Ink"), icon: "ink_pen", description: "Paper and ink: title strip, crisp border, monospace." },
        { id: "cookie", name: Translation.tr("Cookie"), icon: "cookie", description: "Shapes in the language of the cookie clock." }
    ]
    function entry(id) { return entries.find(e => e.id === id) ?? null; }

    // ---------------------------------------------------------------- instances
    // The registry keeps the authoritative list in memory and writes it to config.json. A config
    // file reload that lands right after a write (the adapter re-reads the file it just wrote) would
    // otherwise bring back an older list, so external changes are adopted only when we have not
    // written recently, and our latest list is re-asserted once things settle.
    property var instances: []
    property real lastWrite: 0
    // older names: "Audio bars" is now the large Music widget, the "Graphs" size of System is its large size
    function current(i) {
        const o = Object.assign({}, i);
        if (o.type === "audioBars") { o.type = "beat"; o.size = "l"; }
        if (o.size === "g") o.size = "l";
        return o;
    }
    function configList() { return Array.from(Config.options.background.widgets.instances ?? []).map(root.current); }
    function instance(uid) { return instances.find(i => i.uid === uid) ?? null; }
    function setInstances(list) {
        instances = list;
        lastWrite = Date.now();
        Config.options.background.widgets.instances = list;
        reassert.restart();
    }
    Timer {
        id: reassert
        interval: 1600
        onTriggered: {
            if (JSON.stringify(root.configList()) !== JSON.stringify(root.instances))
                Config.options.background.widgets.instances = root.instances;
        }
    }
    Connections {
        target: Config.options.background.widgets
        function onInstancesChanged() {
            if (Date.now() - root.lastWrite > 1500) root.instances = root.configList();
        }
    }
    function newUid(type) { return `${type}-${Date.now().toString(36)}${Math.floor(Math.random() * 1296).toString(36)}`; }
    // x < 0: the first free place, near the top right
    function addInstance(type, x, y, screenName) {
        const size = type === "audioBars" ? "l" : "m";
        if (type === "audioBars") type = "beat";
        const e = entry(type);
        if (!e) return "";
        if (e.legacy) { Config.options.background.widgets[type].enable = true; return type; }
        const uid = newUid(type), scr = Quickshell.screens.find(s => s.name === screenName) ?? Quickshell.screens[0];
        const W = scr?.width ?? 1920, H = scr?.height ?? 1080;
        const i = { uid: uid, type: type, x: x < 0 ? W : x, y: x < 0 ? 0 : y, size: size, skin: "", refW: W, refH: H };
        const b = rectOf(i), others = instances.map(o => rectOf(o)).concat(clockRects());
        const p = nearest({ x: i.x, y: i.y, w: b.w, h: b.h }, others, W, H);
        i.x = p.x; i.y = p.y;
        setInstances([...instances, i]);
        console.info(`[Widgets] added ${uid}`);
        return uid;
    }
    // the changed widget keeps its place; neighbours it now covers move to the nearest free cells
    function updateInstance(uid, patch) {
        let list = instances.map(i => i.uid === uid ? Object.assign({}, i, patch) : i);
        const me = list.find(i => i.uid === uid);
        if (me && (patch.x !== undefined || patch.y !== undefined || patch.size !== undefined || patch.skin !== undefined)) {
            const W = me.refW ?? 1920, H = me.refH ?? 1080;
            const spot = nearest(rectOf(me), clockRects(), W, H);
            const fixed = [...clockRects(), spot], moved = {};
            moved[uid] = spot;
            for (const i of list) {
                if (i.uid === uid) continue;
                const p = nearest(rectOf(i), fixed, W, H);
                fixed.push(p); moved[i.uid] = p;
            }
            list = list.map(i => Object.assign({}, i, { x: moved[i.uid].x, y: moved[i.uid].y }));
        }
        setInstances(list);
    }

    // ---------------------------------------------------------------- the grid
    // (Fixed sizes: Apple HIG widget families. Snap + bounds: DankMaterialShell DesktopPluginGeometry.)
    readonly property int cell: 160
    readonly property int gap: 16
    readonly property int step: (cell + gap) / 2
    readonly property int topY: 56 // 40 px bar + 16
    function originX(W) { return 16 + ((W - 2 * 16 + gap) % step) / 2; } // equal margins left and right
    function sizeOf(type, size) {
        const all = entry(type)?.sizes ?? ["s", "m", "l"], z = size === "g" ? "l" : (size ?? "m");
        return all.includes(z) ? z : all.includes("m") ? "m" : "s";
    }
    function boxOf(type, size, skin) {
        const one = cell, mid = cell + step, two = 2 * cell + gap, z = sizeOf(type, size);
        if (skin === "cookie" && entry(type)?.component) return z === "s" ? { w: one, h: one } : z === "m" ? { w: mid, h: mid } : { w: two, h: two };
        return z === "s" ? { w: one, h: one } : z === "m" ? { w: two, h: one } : { w: two, h: two };
    }
    function snap(x, y, w, h, W, H) {
        const ox = originX(W), cols = Math.max(0, Math.floor((W - ox - 16 - w) / step)), rows = Math.max(0, Math.floor((H - topY - 16 - h) / step));
        return { x: Math.round(ox + step * Math.max(0, Math.min(cols, Math.round((x - ox) / step)))),
                 y: topY + step * Math.max(0, Math.min(rows, Math.round((y - topY) / step))), w: w, h: h };
    }
    // the free grid place nearest to r (r itself, snapped, when nothing is there)
    function nearest(r, fixed, W, H) {
        const first = snap(r.x, r.y, r.w, r.h, W, H);
        const free = c => !fixed.some(f => hits(c, f));
        if (free(first)) return first;
        let best = null, dist = Infinity;
        const ox = originX(W);
        for (let x = ox; x + r.w <= W - 16; x += step) {
            for (let y = topY; y + r.h <= H - 16; y += step) {
                const c = { x: Math.round(x), y: y, w: r.w, h: r.h }, d = (x - first.x) * (x - first.x) + (y - first.y) * (y - first.y);
                if (d < dist && free(c)) { dist = d; best = c; }
            }
        }
        return best ?? first;
    }

    // ---------------------------------------------------------------- per-screen layout (display only)
    // Positions are stored in the frame of the screen they were placed on (refW / refH; older entries:
    // the laptop panel, 1920x1080). On another screen each widget keeps its distance to the nearest edges
    // (a bottom-left widget stays bottom-left, like an anchor), is snapped to that screen's grid, and
    // is then moved to the nearest free cells so no two cards (nor the clock) overlap. Earlier
    // instances keep their place. Nothing is written back: the big screen keeps its own layout.
    // (KDE Plasma containment "relative position" + the store's no-overlap rule, applied per output.)
    // test hooks for press / drag without input injection (see DeskWidget.simHold)
    property string simHoldUid: ""
    property bool simHoldDrag: false
    property int simMs: 0
    property point simTo
    property var dragFrames: []
    function dragStats() {
        const d = dragFrames.slice(1).map((t, i) => t - dragFrames[i]);
        return JSON.stringify({ frames: dragFrames.length, within17: d.filter(v => v <= 17).length / Math.max(1, d.length), over33: d.filter(v => v > 33).length, max: Math.max(0, ...d), slowAt: d.map((v, i) => v > 20 ? `${dragFrames[i] - dragFrames[0]}+${v}` : "").filter(v => v) });
    }
    function simulate(uid, ms, drag) {
        if (!instance(uid)) return "no such widget";
        simHoldDrag = drag;
        simMs = Math.max(50, Math.min(5000, ms));
        simHoldUid = uid;
        simTimer.interval = Math.max(50, Math.min(5000, ms));
        simTimer.restart();
        return "ok";
    }
    function simulateTo(uid, ms, x, y) { // a drag that really moves (default 176 px left and down), then drops
        const i = instance(uid);
        if (!i) return "no such widget";
        dragFrames = [];
        simTo = Qt.point(x < 0 ? Math.max(0, i.x - 176) : x, y < 0 ? i.y + 176 : y);
        return simulate(uid, ms, true);
    }
    Timer { id: simTimer; onTriggered: { root.simHoldUid = ""; root.simHoldDrag = false; } }
    property int layoutGen: 0
    function bumpLayout() { layoutGen = layoutGen + 1; }
    readonly property string styleKey: skinName(null) // the cookie style has other boxes
    onStyleKeyChanged: bumpLayout()
    readonly property var layoutCache: ({ gen: -1, maps: {} }) // mutated in place (no notify)
    // frame of entries saved before refW / refH existed: the laptop panel they were laid out on. A fixed
    // value, so the layout doesn't shift when outputs come and go (lid closed = only RDP-1 left).
    function refSize() { return { w: 1920, h: 1080 }; }
    function placedOn(uid, W, H) {
        const gen = root.layoutGen; // dependency
        const c = root.layoutCache;
        if (c.gen !== gen) { c.gen = gen; c.maps = {}; }
        const key = `${Math.round(W)}x${Math.round(H)}`;
        if (!c.maps[key]) c.maps[key] = layoutFor(W, H);
        return c.maps[key][uid] ?? null;
    }
    function layoutFor(W, H) {
        const ref = refSize(), fixed = clockRects(), out = {};
        for (const i of instances) {
            const r = rectOf(i), rw = i.refW ?? ref.w, rh = i.refH ?? ref.h;
            const x = r.x + r.w / 2 > rw / 2 ? W - (rw - r.x) : r.x;
            const y = r.y + r.h / 2 > rh / 2 ? H - (rh - r.y) : r.y;
            const p = nearest({ x: x, y: y, w: r.w, h: r.h }, fixed, W, H);
            fixed.push(p);
            out[i.uid] = { x: p.x, y: p.y };
        }
        return out;
    }

    function rectOf(i) {
        const b = boxOf(i.type, i.size, skinName(i));
        return { x: i.x, y: i.y, w: b.w, h: b.h };
    }
    function clockRects() {
        const c = Config.options.background.widgets.clock;
        return c?.enable ? [{ x: c.x, y: c.y, w: 234, h: 246 }] : []; // cookie + its date bubbles
    }
    function hits(a, b) {
        return a.x < b.x + b.w + gap && b.x < a.x + a.w + gap && a.y < b.y + b.h + gap && b.y < a.y + a.h + gap;
    }
    function removeInstance(uid) {
        const e = entry(uid);
        if (e?.legacy) { Config.options.background.widgets[uid].enable = false; return; }
        const i = instance(uid);
        if (!i) return;
        lastRemoved = i;
        setInstances(instances.filter(o => o.uid !== uid));
        console.info(`[Widgets] removed ${uid} from ${i.x},${i.y}`);
    }
    // the last removed widget can be put back (Widgets sheet, desktopWidgets restore)
    property var lastRemoved: null
    function restoreRemoved() {
        if (!lastRemoved) return "";
        const i = lastRemoved;
        lastRemoved = null;
        setInstances([...instances, i]);
        updateInstance(i.uid, { x: i.x, y: i.y });
        return i.uid;
    }
    function countOf(type) {
        const e = entry(type);
        if (e?.legacy) return Config.options.background.widgets[type]?.enable ? 1 : 0;
        return instances.filter(i => i.type === type).length;
    }

    // ListModel of uids so Background's Repeater only creates/destroys what changed
    property ListModel instanceModel: ListModel {}
    function syncModel() {
        const want = instances.filter(i => entry(i.type) && !entry(i.type).legacy);
        const wantIds = want.map(i => i.uid);
        for (let r = instanceModel.count - 1; r >= 0; r--)
            if (!wantIds.includes(instanceModel.get(r).uid)) instanceModel.remove(r);
        for (const i of want) {
            let found = false;
            for (let r = 0; r < instanceModel.count; r++) if (instanceModel.get(r).uid === i.uid) { found = true; break; }
            if (!found) instanceModel.append({ uid: i.uid, type: i.type });
        }
    }
    onInstancesChanged: { syncModel(); bumpLayout(); }

    // One-time migration from the single-key widgets (serverStatus / network / audioBars)
    function migrate() {
        const w = Config.options.background.widgets;
        instances = configList();
        if (w.instancesMigrated) { syncModel(); return; }
        const list = [];
        for (const t of ["serverStatus", "network", "audioBars"]) {
            const c = w[t];
            if (c && c.enable) list.push({ uid: `${t}-1`, type: t, x: Math.round(c.x), y: Math.round(c.y), size: "m", skin: c.skin ?? "" });
        }
        setInstances([...instances, ...list.map(root.current)]);
        w.instancesMigrated = true;
        syncModel();
    }
    Connections {
        target: Config
        function onReadyChanged() { if (Config.ready) root.migrate(); }
    }
    Component.onCompleted: if (Config.ready) migrate()

    // ---------------------------------------------------------------- "no redundant information"
    // What each widget type shows. The bar can hide its own copy:  WidgetRegistry.shows("cpu")
    // kinds: cpu, ram, disk, temp, net, weather, battery, media, time, calendar
    readonly property var provides: ({
        serverStatus: [],
        vitals: ["cpu", "ram", "disk", "temp"],
        network: ["net"],
        sky: ["weather"],
        charge: ["battery"],
        beat: ["media"],
        bigTime: ["time"],
        today: ["calendar"]
    })
    // true when a placed widget shows `kind` and the user wants the bar to step aside (default on)
    function hasType(type) { return instances.some(i => i.type === type); }
    function shows(kind) {
        if (!(Config.options.background.widgets.dedupeBar ?? true)) return false;
        if (kind === "weather" && Config.options.background.widgets.weather.enable) return true;
        return instances.some(i => (provides[i.type] ?? []).includes(kind));
    }

    // ---------------------------------------------------------------- skins
    function globalSkin() { return Config.options.background.widgets.skin ?? "flat"; }
    function setGlobalSkin(name) { Config.options.background.widgets.skin = name; }
    // the widget's own style, else the shell theme's (Ink / Terminal / Pixel ask for "ink"), else the global one
    function skinName(i) { return i?.skin || Appearance.style?.widgetSkin || globalSkin(); }
    function skinOf(uid) { return skinName(instance(uid)); }

    // ---------------------------------------------------------------- menu + store + settings
    signal menuRequested(string uid, string screenName, real x, real y)
    signal menuCloseRequested()
    function requestMenu(uid, screenName, x, y) { menuRequested(uid, screenName, x, y); }
    function menuEntriesFor(uid) {
        const i = instance(uid);
        if (!i) return [];
        const e = entry(i.type);
        const skin = skinOf(uid);
        const size = sizeOf(i.type, i.size);
        const names = { s: Translation.tr("Small"), m: Translation.tr("Medium"), l: Translation.tr("Large") };
        const icons = { s: "photo_size_select_small", m: "crop_16_9", l: "crop_square" };
        return [
            { header: e?.name ?? Translation.tr("Widget") },
            { header: Translation.tr("Size"), small: true },
            ...(e?.sizes ?? []).map(z => ({ icon: icons[z], text: names[z], checked: size === z, run: () => root.updateInstance(uid, { size: z }) })),
            { header: Translation.tr("Style"), small: true },
            ...skins.map(k => ({ icon: k.icon, text: k.name, checked: skin === k.id, run: () => root.updateInstance(uid, { skin: k.id }) })),
            { separator: true },
            { icon: "widgets", text: Translation.tr("Widgets…"), run: () => root.openStore() },
            { icon: "tune", text: Translation.tr("Widget settings…"), run: () => root.openSettings() },
            { icon: "delete", text: Translation.tr("Remove"), run: () => root.removeInstance(uid) }
        ];
    }
    property bool foldTest: false // IPC `foldTest true|false`: preview the Focus-mode fold without Focus mode
    property bool storeOpen: false
    property string storeScreen: ""
    function openStore(screenName) {
        storeScreen = screenName || ActiveScreen.name || (Quickshell.screens[0]?.name ?? "");
        storeOpen = true;
    }
    function closeStore() { storeOpen = false; }
    function openSettings() { Quickshell.execDetached(["qs", "-c", "nexus", "ipc", "call", "settings", "open", "Desktop"]); }

    // qs -c nexus ipc call desktopWidgets <fn>
    IpcHandler {
        target: "desktopWidgets"
        function dragStats(): string { return root.dragStats(); }
        function restore(): string { return root.restoreRemoved(); }
        function list(): string { return JSON.stringify({ skin: root.globalSkin(), instances: root.instances, catalogue: root.entries.map(e => e.id) }); }
        function add(type: string, x: int, y: int): string { return root.addInstance(type, x, y, ""); }
        function remove(uid: string): void { root.removeInstance(uid); }
        function set(uid: string, key: string, value: string): void { const p = {}; p[key] = (key === "x" || key === "y") ? Number(value) : value; root.updateInstance(uid, p); }
        function skin(name: string): void { root.setGlobalSkin(name); }
        function store(): void { root.storeOpen ? root.closeStore() : root.openStore(""); }
        function storeOn(screenName: string): void { root.openStore(screenName); }
        function closeStore(): void { root.closeStore(); }
        function menuOn(uid: string, screenName: string, x: int, y: int): void { root.requestMenu(uid, screenName, x, y); }
        function closeMenu(): void { root.menuCloseRequested(); }
        function foldTest(on: bool): void { root.foldTest = on; }
        function previewPalette(mode: string): void { Kit.previewPalette = mode === "light" ? "light" : "off"; }
        function perf(name: string, on: bool): void { if (name === "swell") Kit.perfSwell = on; else if (name === "spin") Kit.perfSpin = on; }
        function layout(w: int, h: int): string { return JSON.stringify(root.layoutFor(w, h)); } // per-screen placement check
        function simulateHold(uid: string, ms: int): string { return root.simulate(uid, ms, false); }
        function simulateDrag(uid: string, ms: int): string { return root.simulateTo(uid, ms, -1, -1); }
        function simulateDragTo(uid: string, ms: int, x: int, y: int): string { return root.simulateTo(uid, ms, x, y); }
        function polling(): string { return JSON.stringify({ serverUsers: HomeServerData.serverUsers, netUsers: HomeServerData.netUsers, widgets: HomeServerData.widgetCount }); }
    }
}
