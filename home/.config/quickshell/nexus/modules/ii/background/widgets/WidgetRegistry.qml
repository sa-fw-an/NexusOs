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
 * Entry: { id, name, description, icon, category, component, defaultWidth, defaultHeight, legacy }
 *   component  Component of a DeskWidget subclass (instance widgets). Legacy entries (clock,
 *              weather) keep their own config key + loader in Background.qml and have no component.
 * Instance: { uid, type, x, y, size: "s"|"m"|"l", skin: ""|"cookie"|"ink" }  ("" = follow global skin)
 *
 * Adding a widget: subclass kit/DeskWidget (set card + polls), add a Component + entry below.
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
    property Component audioBarsComponent: Component { AudioBarsWidget {} }

    readonly property var entries: [
        { id: "bigTime", name: "Big time", icon: "schedule", category: "Time", component: bigTimeComponent,
          description: "Hours over minutes, digits that morph, date in a cookie.", defaultWidth: 232, defaultHeight: 300 },
        { id: "today", name: "Today", icon: "calendar_month", category: "Time", component: todayComponent,
          description: "This month with today highlighted and your next to-dos.", defaultWidth: 300, defaultHeight: 330 },
        { id: "vitals", name: "Vitals", icon: "monitor_heart", category: "System", component: vitalsComponent,
          description: "CPU, memory and disk rings that warm with temperature, or history graphs.", defaultWidth: 300, defaultHeight: 200,
          sizes: [{ id: "s", text: "Small" }, { id: "m", text: "Medium" }, { id: "l", text: "Large" }, { id: "g", text: "Graphs" }] },
        { id: "serverStatus", name: "Server status", icon: "dns", category: "System", component: serverStatusComponent,
          description: "Uptime, load, services, remote clients and battery.", defaultWidth: 300, defaultHeight: 365 },
        { id: "network", name: "Network", icon: "lan", category: "System", component: networkComponent,
          description: "Wi-Fi, local IP, live speed, internet and tunnel status.", defaultWidth: 300, defaultHeight: 330 },
        { id: "charge", name: "Charge", icon: "battery_android_bolt", category: "System", component: chargeComponent,
          description: "Battery as a cookie filled with liquid.", defaultWidth: 268, defaultHeight: 128 },
        { id: "sky", name: "Sky", icon: "partly_cloudy_day", category: "Info", component: skyComponent,
          description: "Weather in a cookie that changes shape with the sky.", defaultWidth: 300, defaultHeight: 200 },
        { id: "beat", name: "Beat", icon: "album", category: "Media", component: beatComponent,
          description: "Spinning cookie album art with a visualiser ring, or a wide visualiser panel.", defaultWidth: 300, defaultHeight: 144,
          sizes: [{ id: "s", text: "Small" }, { id: "m", text: "Medium" }, { id: "l", text: "Large · visualiser" }] },
        { id: "audioBars", name: "Audio bars", icon: "graphic_eq", category: "Media", component: audioBarsComponent,
          description: "Chunky bars for what is playing.", defaultWidth: 300, defaultHeight: 170 },
        { id: "clock", name: "Clock", icon: "nest_clock_farsight_analog", category: "Time", component: null, legacy: true,
          description: "The cookie clock (one per desktop).", defaultWidth: 230, defaultHeight: 230 },
        { id: "weather", name: "Weather", icon: "cloud", category: "Info", component: null, legacy: true,
          description: "Classic weather bubble (one per desktop).", defaultWidth: 200, defaultHeight: 200 }
    ]
    readonly property var skins: [
        { id: "cookie", name: "Cookie", description: "Lock-screen / cookie-clock family." },
        { id: "ink", name: "Ink", description: "Retro window: title strip, crisp borders, hard shadow, monospace." }
    ]
    function entry(id) { return entries.find(e => e.id === id) ?? null; }

    // ---------------------------------------------------------------- instances
    // The registry keeps the authoritative list in memory and writes it to config.json. A config
    // file reload that lands right after a write (the adapter re-reads the file it just wrote) would
    // otherwise bring back an older list, so external changes are adopted only when we have not
    // written recently, and our latest list is re-asserted once things settle.
    property var instances: []
    property real lastWrite: 0
    function configList() { return Array.from(Config.options.background.widgets.instances ?? []).map(i => Object.assign({}, i)); }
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
    function addInstance(type, x, y) {
        const e = entry(type);
        if (!e) return "";
        if (e.legacy) { Config.options.background.widgets[type].enable = true; return type; }
        const uid = newUid(type);
        setInstances([...instances, { uid: uid, type: type, x: Math.round(x), y: Math.round(y), size: "m", skin: "" }]);
        scheduleResolve(uid, "self");
        return uid;
    }
    function updateInstance(uid, patch) {
        setInstances(instances.map(i => i.uid === uid ? Object.assign({}, i, patch) : i));
        if (patch.x !== undefined || patch.y !== undefined || patch.size !== undefined) scheduleResolve(uid, "others");
    }

    // ---------------------------------------------------------------- no overlaps
    // Widgets report their real size; after a place / move / resize the layout is resolved so no two
    // cards (nor the legacy clock) overlap: a newly added widget moves itself to free space, a moved or
    // resized one keeps its spot and pushes the overlapping neighbours down (or into the next column).
    readonly property int gap: 24 // floating shapes breathe; also between cards
    property var sizes: ({})
    function reportSize(uid, w, h) {
        const old = sizes[uid];
        if (old && Math.abs(old.w - w) < 1 && Math.abs(old.h - h) < 1) return;
        const grew = old && (w > old.w + 1 || h > old.h + 1);
        sizes[uid] = { w: w, h: h };
        bumpLayout(); // per-screen layouts recompute with the real size
        if (grew) scheduleResolve(uid, "others");
    }

    // ---------------------------------------------------------------- per-screen layout (display only)
    // Positions are stored in the frame of the screen they were placed on (refW / refH; older entries:
    // the laptop panel, 1920x1080). On another screen each widget keeps its distance to the nearest edges
    // (a bottom-left widget stays bottom-left, like an anchor), is clamped inside the 16 px edge, and
    // is then nudged to the nearest free spot so no two cards (nor the clock) overlap. Earlier
    // instances keep their place. Nothing is written back: the big screen keeps its own layout.
    // (KDE Plasma containment "relative position" + the store's no-overlap rule, applied per output.)
    // test hooks for press / drag without input injection (see DeskWidget.simHold)
    property string simHoldUid: ""
    property bool simHoldDrag: false
    function simulate(uid, ms, drag) {
        if (!instance(uid)) return "no such widget";
        simHoldDrag = drag;
        simHoldUid = uid;
        simTimer.interval = Math.max(50, Math.min(5000, ms));
        simTimer.restart();
        return "ok";
    }
    Timer { id: simTimer; onTriggered: { root.simHoldUid = ""; root.simHoldDrag = false; } }
    property int layoutGen: 0
    function bumpLayout() { layoutGen = layoutGen + 1; }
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
        const edge = 16, step = 16, ref = refSize();
        const fixed = [];
        const cr = clockRect();
        if (cr) fixed.push(cr);
        const out = {};
        const free = r => !fixed.some(f => hits(r, f));
        for (const i of instances) {
            const r = rectOf(i);
            const rw = i.refW ?? ref.w, rh = i.refH ?? ref.h;
            let x = r.x + r.w / 2 > rw / 2 ? W - (rw - r.x) : r.x;
            let y = r.y + r.h / 2 > rh / 2 ? H - (rh - r.y) : r.y;
            const cx = v => Math.max(edge, Math.min(W - r.w - edge, v));
            const cy = v => Math.max(edge, Math.min(H - r.h - edge, v));
            x = cx(x); y = cy(y);
            let best = { x: x, y: y, w: r.w, h: r.h };
            if (!free(best)) {
                // nearest free spot on a 16 px grid, searched ring by ring around the anchored place
                let found = null, bestDist = Infinity;
                const maxD = Math.max(W, H);
                for (let d = step; d < maxD; d += step) {
                    for (let dx = -d; dx <= d; dx += step) {
                        for (let dy = -d; dy <= d; dy += step) {
                            if (Math.abs(dx) !== d && Math.abs(dy) !== d) continue;
                            const c = { x: x + dx, y: y + dy, w: r.w, h: r.h };
                            const inside = c.x >= edge && c.y >= edge && c.x + c.w <= W - edge && c.y + c.h <= H - edge;
                            const dist = dx * dx + dy * dy;
                            if (inside && dist < bestDist && free(c)) {
                                bestDist = dist;
                                found = c;
                            }
                        }
                    }
                    if (found) break;
                }
                if (found) best = found;
            }
            fixed.push(best);
            out[i.uid] = { x: Math.round(best.x), y: Math.round(best.y) };
        }
        return out;
    }

    function rectOf(i) {
        const s = sizes[i.uid] ?? { w: entry(i.type)?.defaultWidth ?? 300, h: entry(i.type)?.defaultHeight ?? 200 };
        return { x: i.x, y: i.y, w: s.w, h: s.h };
    }
    function clockRect() {
        const c = Config.options.background.widgets.clock;
        return c?.enable ? { x: c.x - 8, y: c.y - 8, w: 250, h: 262 } : null; // cookie + its date bubbles
    }
    function hits(a, b) {
        return a.x < b.x + b.w + gap && b.x < a.x + a.w + gap && a.y < b.y + b.h + gap && b.y < a.y + a.h + gap;
    }
    function freeSpot(r, fixed) {
        const scr = Quickshell.screens[0];
        const H = scr?.height ?? 1080, top = 56;
        let c = Object.assign({}, r);
        for (let n = 0; n < 200; n++) {
            const ob = fixed.find(f => hits(c, f));
            if (!ob) return c;
            c.y = ob.y + ob.h + gap;
            if (c.y + c.h > H - gap) { c.y = top; c.x = ob.x - c.w - gap; if (c.x < gap) return r; }
        }
        return r;
    }
    function resolve(uid, mode) {
        const list = instances.slice();
        const me = list.find(i => i.uid === uid);
        if (!me) return;
        const cr = clockRect();
        const fixed = cr ? [cr] : [];
        const moves = {};
        if (mode === "self") {
            for (const i of list) if (i.uid !== uid) fixed.push(rectOf(i));
            const r = rectOf(me), f = freeSpot(r, fixed);
            if (f.x !== r.x || f.y !== r.y) moves[uid] = f;
        } else {
            fixed.push(rectOf(me));
            for (const i of list) {
                if (i.uid === uid) continue;
                const r = rectOf(i), f = freeSpot(r, fixed);
                if (f.x !== r.x || f.y !== r.y) moves[i.uid] = f;
                fixed.push(f);
            }
        }
        if (Object.keys(moves).length === 0) return;
        setInstances(instances.map(i => moves[i.uid] ? Object.assign({}, i, { x: Math.round(moves[i.uid].x), y: Math.round(moves[i.uid].y) }) : i));
    }
    property var pendingResolve: null
    function scheduleResolve(uid, mode) { pendingResolve = { uid: uid, mode: mode }; resolveTimer.restart(); }
    Timer {
        id: resolveTimer
        interval: 450 // let the widget report its real size first
        onTriggered: { const p = root.pendingResolve; root.pendingResolve = null; if (p) root.resolve(p.uid, p.mode); }
    }
    // re-flow once after load: later entries give way to earlier ones
    Timer {
        id: reflowOnLoad
        interval: 2500
        onTriggered: if (root.instances.length > 0) root.resolve(root.instances[0].uid, "others")
    }
    function removeInstance(uid) {
        const e = entry(uid);
        if (e?.legacy) { Config.options.background.widgets[uid].enable = false; return; }
        setInstances(instances.filter(i => i.uid !== uid));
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
        if (w.instancesMigrated) { syncModel(); reflowOnLoad.restart(); return; }
        const list = [];
        for (const t of ["serverStatus", "network", "audioBars"]) {
            const c = w[t];
            if (c && c.enable) list.push({ uid: `${t}-1`, type: t, x: Math.round(c.x), y: Math.round(c.y), size: "m", skin: c.skin ?? "" });
        }
        setInstances([...instances, ...list]);
        w.instancesMigrated = true;
        syncModel();
        reflowOnLoad.restart();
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
        serverStatus: ["cpu", "ram", "disk", "temp", "battery"],
        vitals: ["cpu", "ram", "disk", "temp"],
        network: ["net"],
        sky: ["weather"],
        weather: ["weather"],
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
    function globalSkin() { return Config.options.background.widgets.skin ?? "cookie"; }
    function setGlobalSkin(name) { Config.options.background.widgets.skin = name; }
    function skinOf(uid) { const i = instance(uid); return (i?.skin ?? "").length > 0 ? i.skin : globalSkin(); }

    // ---------------------------------------------------------------- menu + store + settings
    signal menuRequested(string uid, string screenName, real x, real y)
    signal menuCloseRequested()
    function requestMenu(uid, screenName, x, y) { menuRequested(uid, screenName, x, y); }
    function menuEntriesFor(uid) {
        const i = instance(uid);
        if (!i) return [];
        const e = entry(i.type);
        const skin = skinOf(uid);
        const size = i.size ?? "m";
        const sizes = e?.sizes ?? [{ id: "s", text: Translation.tr("Small") }, { id: "m", text: Translation.tr("Medium") }, { id: "l", text: Translation.tr("Large") }];
        const sizeIcons = { s: "photo_size_select_small", m: "crop_square", l: "photo_size_select_large", g: "monitoring" };
        return [
            { header: e?.name ?? Translation.tr("Widget") },
            { header: Translation.tr("Style"), small: true },
            { icon: "cookie", text: "Cookie", checked: skin === "cookie", run: () => root.updateInstance(uid, { skin: "cookie" }) },
            { icon: "ink_pen", text: "Ink", checked: skin === "ink", run: () => root.updateInstance(uid, { skin: "ink" }) },
            { header: Translation.tr("Size"), small: true },
            ...sizes.map(z => ({ icon: sizeIcons[z.id] ?? "crop_square", text: Translation.tr(z.text), checked: size === z.id, run: () => root.updateInstance(uid, { size: z.id }) })),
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
        function list(): string { return JSON.stringify({ skin: root.globalSkin(), instances: root.instances, catalogue: root.entries.map(e => e.id) }); }
        function add(type: string, x: int, y: int): string { return root.addInstance(type, x, y); }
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
        function simulateDrag(uid: string, ms: int): string { return root.simulate(uid, ms, true); }
        function polling(): string { return JSON.stringify({ serverUsers: HomeServerData.serverUsers, netUsers: HomeServerData.netUsers, widgets: HomeServerData.widgetCount }); }
    }
}
