pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import qs.services.core
import qs.modules.common
import qs.modules.ii.background.widgets.kit
import qs.modules.ii.background.widgets.homeserver
import qs.modules.ii.background.widgets.desk
import qs.modules.ii.background.widgets.place
import "place/place.js" as Place

/**
 * NexusOS desktop widget registry: the one place that lists every widget, plus the placed
 * instances (Config background.widgets.instances) and the Widget Store / widget menu state.
 *
 * Entry: { id, name, description, icon, category, sizes, component, legacy }
 *   component  Component of a DeskWidget subclass. The clock is "legacy": it keeps its own config key
 *              and loader in Background.qml and has no component.
 * Instance: { uid, type, x, y, refW, refH, at, size: "s"|"m"|"l", skin: ""|"flat"|"ink"|"cookie" }  ("" = follow global skin)
 *   x, y are its place on the screen size it was added on (refW x refH); `at` holds its place on other sizes,
 *   { "1536x864": { x, y } }, written when something is moved there.
 *
 * Grid: cells of 160 px with 16 px gaps. S = 1x1, M = 2x1, L = 2x2 (iOS small / medium / large), placed on
 * half cells (88 px), so any two widgets line up. The rules are in place/place.js, a move in progress is `session`.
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
    property Component screenTimeComponent: Component { ScreenTimeWidget {} }
    property Component agendaComponent: Component { AgendaWidget {} }
    property Component setupComponent: Component { DeskWidget { type: host?.instanceType ?? "" } } // a widget that only the current setup has

    readonly property var entries: ownEntries.concat(Setups.widgetTypes.map(t => Object.assign({ icon: "widgets", category: "Info", sizes: ["s", "m", "l"], description: "" }, t, { component: setupComponent })))
    Binding { target: Setups; property: "ownWidgets"; value: root.ownEntries.map(e => e.id) } // what an imported setup may use
    readonly property var ownEntries: [
        { id: "bigTime", name: Translation.tr("Time"), icon: "schedule", category: "Time", component: bigTimeComponent, sizes: ["s", "m"],
          description: Translation.tr("The time in large digits, with the date.") },
        { id: "today", name: Translation.tr("Calendar"), icon: "calendar_month", category: "Time", component: todayComponent, sizes: ["s", "m", "l"],
          description: Translation.tr("Today, this month and your next to-dos.") },
        { id: "agenda", name: Translation.tr("Agenda"), icon: "event", category: "Time", component: agendaComponent, sizes: ["s", "m", "l"],
          description: Translation.tr("The next events of your calendars and your reminders.") },
        { id: "sky", name: Translation.tr("Weather"), icon: "partly_cloudy_day", category: "Info", component: skyComponent, sizes: ["s", "m", "l"],
          description: Translation.tr("Current weather, the next hours and the next days.") },
        { id: "beat", name: Translation.tr("Music"), icon: "music_note", category: "Media", component: beatComponent, sizes: ["s", "m", "l"],
          description: Translation.tr("What is playing, with controls. Large adds a visualiser.") },
        { id: "vitals", name: Translation.tr("System"), icon: "monitor_heart", category: "System", component: vitalsComponent, sizes: ["s", "m", "l"],
          description: Translation.tr("CPU, memory and disk. Large adds history graphs.") },
        { id: "charge", name: Translation.tr("Battery"), icon: "battery_android_full", category: "System", component: chargeComponent, sizes: ["s", "m"],
          description: Translation.tr("Charge, time left, power and battery health.") },
        { id: "screenTime", name: Translation.tr("Screen time"), icon: "hourglass", category: "Info", component: screenTimeComponent, sizes: ["s", "m", "l"],
          description: Translation.tr("How long you used your apps today, and when.") },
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
    function plain(v) { // text to compare by, whatever the order of the keys
        return JSON.stringify(v, (k, o) => o && typeof o === "object" && !Array.isArray(o) ? Object.keys(o).sort().reduce((r, q) => { r[q] = o[q]; return r; }, {}) : o);
    }
    function instance(uid) { return instances.find(i => i.uid === uid) ?? null; }
    // Removed, but still shrinking away on the desktop: uid -> { inst, maps }. It takes no room and no clicks.
    property var leaving: ({})
    Timer { id: leaveEnd; interval: Appearance.animation.motion.scaled(Appearance.animation.motion.exit) + 50; onTriggered: { root.leaving = {}; root.syncModel(); } }
    property bool started: false // the widgets of the last session are there: from now on a new one is shown coming
    function setInstances(list) {
        const gone = instances.filter(i => !list.some(o => o.uid === i.uid) && entry(i.type)?.component);
        if (gone.length > 0) {
            const l = Object.assign({}, leaving);
            for (const i of gone) l[i.uid] = { inst: i, maps: Object.assign({}, layoutCache.maps) };
            leaving = l;
            leaveEnd.restart();
        }
        if (list.some(i => leaving[i.uid])) { // put back meanwhile
            const l = Object.assign({}, leaving);
            for (const i of list) delete l[i.uid];
            leaving = l;
        }
        instances = list;
        lastWrite = Date.now();
        Config.options.background.widgets.instances = list;
        reassert.restart();
    }
    Timer {
        id: reassert
        interval: 1600
        onTriggered: {
            if (root.plain(root.configList()) !== root.plain(root.instances))
                Config.options.background.widgets.instances = root.instances;
        }
    }
    Connections {
        target: Config.options.background.widgets
        function onInstancesChanged() {
            if (Date.now() - root.lastWrite <= 1500) return;
            const list = root.configList();
            if (root.plain(list) === root.plain(root.instances)) return; // our own write, read back
            root.instances = list;
            root.past = []; // changed by someone else: the old steps no longer fit
        }
    }
    function newUid(type) { return `${type}-${Date.now().toString(36)}${Math.floor(Math.random() * 1296).toString(36)}`; }
    // x < 0: the first free place, near the top right. "" when there is no room.
    function addInstance(type, x, y, screenName) {
        let size = type === "audioBars" ? "l" : "m";
        if (type === "audioBars") type = "beat";
        const e = entry(type);
        if (!e) return "";
        if (e.legacy) {
            if (!Config.options.background.widgets[type].enable) remember(Translation.tr("Undo add"));
            Config.options.background.widgets[type].enable = true;
            return type;
        }
        const f = frameOn(screenName);
        let p = null;
        for (const z of [size, "s"]) {
            const b = boxOf(type, z, skinName(null));
            p = Place.drop({ x: x < 0 ? f.W : x, y: x < 0 ? 0 : y, w: b.w, h: b.h }, rectsOn(f.W, f.H, ""), clockRects(f.W, f.H), f, false)?.to ?? null;
            size = z;
            if (p) break;
        }
        if (!p) { say("", Translation.tr("No room left on the desktop. Remove a widget or make one smaller.")); return ""; }
        return insert(type, size, p, {}, f);
    }
    function insert(type, size, p, moved, f) {
        const uid = newUid(type), places = {};
        remember(Translation.tr("Undo add"));
        for (const k in moved) places[k] = moved[k];
        setInstances([...placed(instances, places, f), { uid: uid, type: type, x: p.x, y: p.y, size: size, skin: "", refW: f.W, refH: f.H }]);
        console.info(`[Widgets] added ${uid}`);
        return uid;
    }
    // Change one widget. It keeps its place; only the neighbours it now covers give way. false: no room, nothing changed.
    function updateInstance(uid, patch, screenName) {
        const me = instance(uid);
        if (!me) return false;
        const next = Object.assign({}, me, patch);
        delete next.x; delete next.y;
        const geometry = patch.x !== undefined || patch.y !== undefined || patch.size !== undefined || patch.skin !== undefined;
        if (!geometry) { setInstances(instances.map(i => i.uid === uid ? Object.assign({}, i, patch) : i)); return true; }
        const f = screenName === undefined ? frameFor(me.refW ?? 1920, me.refH ?? 1080) : frameOn(screenName);
        const now = rectOn(uid, f.W, f.H), b = boxOf(me.type, next.size, skinName(next));
        const r = Place.drop({ x: patch.x ?? now.x, y: patch.y ?? now.y, w: b.w, h: b.h }, rectsOn(f.W, f.H, uid), clockRects(f.W, f.H), f, true, now);
        if (!r) { say(uid, Translation.tr("No room for this size.")); return false; }
        remember(patch.size !== undefined ? Translation.tr("Undo resize") : patch.skin !== undefined ? Translation.tr("Undo style") : Translation.tr("Undo move"));
        save(uid, patch, r, f);
        return true;
    }
    // save a finished move: every widget keeps the place it is shown at on this screen
    function save(uid, patch, r, f) {
        const places = Object.assign({}, r.moved);
        places[uid] = { x: r.to.x, y: r.to.y };
        const more = Object.assign({}, patch);
        delete more.x; delete more.y;
        setInstances(placed(instances.map(i => i.uid === uid ? Object.assign({}, i, more) : i), places, f));
    }
    function placed(list, places, f) {
        const key = `${f.W}x${f.H}`, now = layoutFor(f.W, f.H);
        return list.map(i => {
            const p = places[i.uid] ?? now[i.uid];
            if (!p) return i;
            const home = (i.refW ?? 1920) === f.W && (i.refH ?? 1080) === f.H;
            if (home) return i.x === p.x && i.y === p.y ? i : Object.assign({}, i, { x: p.x, y: p.y });
            return Object.assign({}, i, { at: Object.assign({}, i.at ?? {}, { [key]: { x: p.x, y: p.y } }) });
        });
    }

    // ---------------------------------------------------------------- undo (moves, sizes, styles, add, remove; clock too)
    property var past: []
    readonly property bool canUndo: past.length > 0
    readonly property string undoText: past.length > 0 ? past[past.length - 1].text : ""
    function remember(text) {
        const c = Config.options.background.widgets.clock;
        past = [...past.slice(-19), { text: text, instances: instances, clock: { enable: c.enable, x: c.x, y: c.y } }];
    }
    function undo() {
        if (past.length === 0) return "";
        const last = past[past.length - 1], c = Config.options.background.widgets.clock;
        session.end();
        past = past.slice(0, -1);
        for (const k of ["enable", "x", "y"]) if (c[k] !== last.clock[k]) c[k] = last.clock[k];
        if (last.instances !== instances) setInstances(last.instances);
        if (lastRemoved && instance(lastRemoved.uid)) lastRemoved = null;
        return last.text;
    }

    // ---------------------------------------------------------------- the grid
    // (Fixed sizes: Apple HIG widget families.)
    readonly property int cell: Place.CELL
    readonly property int gap: Place.GAP
    readonly property int step: Place.STEP
    // free of the bar and of the Dock (Dock.qml: icon * 1.28 + 8 px margin), plus 16 px
    readonly property var insets: {
        const o = Config.options, dock = o.dock.enable ? Math.round(o.dock.height * 1.28) + 8 : 0;
        const low = o.bar.bottom && !o.bar.vertical, bar = o.bar.vertical ? 0 : 40;
        return { top: (low ? 0 : bar) + 16, bottom: Math.max(dock, low ? bar : 0) + 16 };
    }
    onInsetsChanged: bumpLayout()
    function frameFor(W, H) { return Place.frame(Math.round(W), Math.round(H), insets.top, insets.bottom); }
    function frameOn(screenName) {
        const s = Quickshell.screens.find(q => q.name === screenName) ?? ActiveScreen.screen ?? Quickshell.screens[0];
        return frameFor(s?.width ?? 1920, s?.height ?? 1080);
    }
    function sizeOf(type, size) {
        const all = entry(type)?.sizes ?? ["s", "m", "l"], z = size === "g" ? "l" : (size ?? "m");
        return all.includes(z) ? z : all.includes("m") ? "m" : "s";
    }
    function boxOf(type, size, skin) {
        const own = skin === "setup" ? Setups.box(type, sizeOf(type, size)) : null;
        if (own) return own;
        const one = cell, mid = cell + step, two = 2 * cell + gap, z = sizeOf(type, size);
        if (skin === "cookie" && entry(type)?.component) return z === "s" ? { w: one, h: one } : z === "m" ? { w: mid, h: mid } : { w: two, h: two };
        return z === "s" ? { w: one, h: one } : z === "m" ? { w: two, h: one } : { w: two, h: two };
    }
    function boxesOf(type, skin) { return (entry(type)?.sizes ?? []).map(z => Object.assign({ size: z }, boxOf(type, z, skin))); }

    // ---------------------------------------------------------------- a move in progress
    // One at a time: a widget that is dragged, resized by its corner, moved with the keys, or dragged out of the store.
    readonly property MoveSession session: MoveSession {}
    // what: "move" | "size" | "keys"; "add" with type and rect (the store)
    function beginMove(what, uid, screenName, type, rect) {
        if (session.on) session.end();
        const f = frameOn(screenName), i = instance(uid);
        if (what !== "add" && !i) return false;
        session.begin({ mode: what, uid: uid, screenName: screenName, frame: f, others: rectsOn(f.W, f.H, uid), fixed: clockRects(f.W, f.H),
            size: what === "add" ? "m" : placedOn(uid, f.W, f.H)?.size ?? sizeOf(i.type, i.size), rect: what === "add" ? rect : rectOn(uid, f.W, f.H), isNew: what === "add" });
        return true;
    }
    function resizeTo(w, h) { // the size whose corner is nearest
        const i = instance(session.uid);
        if (!i || !session.on) return;
        const b = Place.sizeAt(w, h, boxesOf(i.type, skinName(i)), session.size);
        if (!b || b.size === session.size) return;
        session.size = b.size;
        session.moveTo(session.from.x, session.from.y, b.w, b.h);
    }
    function resizeEnd(pull) { // pulled past the largest or smallest size: say so, instead of doing nothing
        const i = instance(session.uid), sizes = entry(i?.type)?.sizes ?? [];
        if (!session.on || Math.abs(pull) < 24 || session.size !== (pull > 0 ? sizes[sizes.length - 1] : sizes[0])) return;
        const text = pull > 0 ? Translation.tr("This is the largest size.") : Translation.tr("This is the smallest size.");
        if (note?.uid === session.uid && note.text === text) noteOff.restart(); else say(session.uid, text);
    }
    function resizeStep(d) { // keys: one size up or down, at the shown place
        const i = instance(session.uid), all = i ? boxesOf(i.type, skinName(i)) : [];
        const b = all[all.findIndex(q => q.size === session.size) + d], at = session.to ?? session.cell;
        if (!b) return;
        session.size = b.size;
        session.moveTo(at.x, at.y, b.w, b.h);
    }
    // what is shown is what is saved
    function finishMove(type) {
        if (!session.on) return "";
        const s = session, r = s.to ? { to: s.to, moved: s.moved } : null, uid = s.uid, f = s.frame, mode = s.mode, size = s.size, from = s.from;
        let out = uid;
        if (!r) say(uid, mode === "add" ? Translation.tr("No room left on the desktop. Remove a widget or make one smaller.") : Translation.tr("No room for this size."));
        else if (mode === "add") out = insert(type, size, r.to, r.moved, f);
        else if (!Place.same(r.to, from)) {
            const i = instance(uid), sized = i && (r.to.w !== from.w || r.to.h !== from.h);
            remember(sized ? Translation.tr("Undo resize") : Translation.tr("Undo move"));
            save(uid, sized ? { size: size } : {}, r, f);
        }
        s.end();
        return out;
    }
    function cancelMove() { session.end(); }
    // a short line under a widget ("" = in the store)
    property var note: null
    function say(uid, text) { note = { uid: uid, text: text }; noteOff.restart(); }
    Timer { id: noteOff; interval: 3000; onTriggered: root.note = null }

    // the clock is not on the grid: see Place.magnet
    property size clockSize: Qt.size(234, 246)
    property var clockHeld: null // the ClockWidget being moved
    function clockPlace(x, y, w, h, W, H) { return Place.magnet({ x: x, y: y, w: w, h: h }, rectsOn(W, H, ""), frameFor(W, H)); }
    function moveClock(x, y) {
        const c = Config.options.background.widgets.clock;
        if (c.x === x && c.y === y) return;
        remember(Translation.tr("Undo move"));
        c.x = x; c.y = y;
    }
    Connections { // cards never lie under the clock
        target: Config.options.background.widgets.clock
        function onXChanged() { root.bumpLayout(); }
        function onYChanged() { root.bumpLayout(); }
        function onEnableChanged() { root.bumpLayout(); }
    }

    // ---------------------------------------------------------------- per-screen layout (display only)
    // A widget has one place per screen size (KDE Plasma containment: one layout per resolution). On a size it was
    // never moved on, it keeps its distance to the nearest edges; then whoever has a free place keeps it and the
    // others go to the nearest free one. Nothing is written back until something is moved there.
    // Test driver (no input injection): plays pointer positions through the same functions as a real pointer
    // (place/Grab.qml), then rests 600 ms so neighbours can give way, and drops or cancels.
    property string simUid: ""
    property string simWhat: ""  // "hold" | "move" | "cancel" | "size"
    property string simScreen: ""
    property int simMs: 0
    property point simTo
    property var dragFrames: ({}) // uid -> frame times; only while the driver runs
    function countFrame(uid) { (dragFrames[uid] ?? (dragFrames[uid] = [])).push(Date.now()); }
    // the carried widget while it moves, and the neighbours while they move (a still widget draws no frames)
    function dragStats() {
        const out = {};
        for (const uid in dragFrames) {
            const t = dragFrames[uid], d = [];
            for (let i = 1; i < t.length; i++) if (uid !== simLast || t[i] - t[0] < simMs) { if (t[i] - t[i - 1] < 120) d.push(t[i] - t[i - 1]); }
            if (d.length > 5) out[uid] = { carried: uid === simLast, frames: d.length, within17: Math.round(100 * d.filter(v => v <= 17).length / d.length), over33: d.filter(v => v > 33).length, max: Math.max(...d) };
        }
        return JSON.stringify(out);
    }
    property string simLast: ""
    function simulate(uid, what, ms, x, y) {
        if (!instance(uid)) return "no such widget";
        dragFrames = {};
        simLast = uid;
        simMs = Math.max(50, Math.min(5000, ms));
        simWhat = what; simTo = Qt.point(x, y); simScreen = ActiveScreen.name;
        simUid = uid;
        simTimer.interval = what === "hold" ? simMs : simMs + 600;
        simTimer.restart();
        return "ok";
    }
    Timer { id: simTimer; onTriggered: root.simUid = "" }
    property int layoutGen: 0
    function bumpLayout() { layoutGen = layoutGen + 1; }
    readonly property string styleKey: skinName(null) // the cookie style has other boxes
    onStyleKeyChanged: bumpLayout()
    readonly property var layoutCache: ({ gen: -1, maps: {} }) // mutated in place (no notify)
    function placedOn(uid, W, H) {
        const gen = root.layoutGen; // dependency
        const c = root.layoutCache;
        if (c.gen !== gen) { c.gen = gen; c.maps = {}; }
        const key = `${Math.round(W)}x${Math.round(H)}`;
        if (!c.maps[key]) c.maps[key] = layoutFor(W, H);
        return c.maps[key][uid] ?? leaving[uid]?.maps[key]?.[uid] ?? null;
    }
    // what is drawn: the layout, with neighbours that give way to the move in progress on that screen
    function shownOn(uid, W, H, screenName) {
        const p = placedOn(uid, W, H);
        if (!p || !session.on || session.screenName !== screenName) return p;
        if (session.uid === uid) return session.mode === "keys" && session.to ? { x: session.to.x, y: session.to.y, size: p.size } : p;
        const m = session.moved[uid];
        return m ? { x: m.x, y: m.y, size: p.size } : p;
    }
    function rectOn(uid, W, H) {
        const i = instance(uid), p = placedOn(uid, W, H), b = boxOf(i.type, p?.size ?? i.size, skinName(i));
        return { uid: uid, x: p?.x ?? i.x, y: p?.y ?? i.y, w: b.w, h: b.h };
    }
    function rectsOn(W, H, except) { return instances.filter(i => i.uid !== except && entry(i.type)?.component).map(i => rectOn(i.uid, W, H)); }
    function layoutFor(W, H) {
        const f = frameFor(W, H), key = `${f.W}x${f.H}`, order = ["l", "m", "s"];
        const items = instances.filter(i => entry(i.type)?.component).map(i => {
            const skin = skinName(i), b = boxOf(i.type, i.size, skin), rw = i.refW ?? 1920, rh = i.refH ?? 1080, own = i.at?.[key];
            const p = own ?? Place.carry({ x: i.x, y: i.y, w: b.w, h: b.h }, rw, rh, f);
            return { uid: i.uid, x: p.x, y: p.y, w: b.w, h: b.h, own: !!own || (rw === f.W && rh === f.H),
                smaller: boxesOf(i.type, skin).filter(q => order.indexOf(q.size) > order.indexOf(sizeOf(i.type, i.size))).reverse() };
        });
        return Place.layout([...items.filter(i => i.own), ...items.filter(i => !i.own)], clockRects(W, H), f);
    }
    function clockRects(W, H) {
        const c = Config.options.background.widgets.clock, s = clockSize;
        return c?.enable ? [{ x: Math.max(0, Math.min(c.x, W - s.width)), y: Math.max(0, Math.min(c.y, H - s.height)), w: s.width, h: s.height }] : [];
    }
    function removeInstance(uid) {
        const e = entry(uid);
        if (e?.legacy) { remember(Translation.tr("Undo remove")); Config.options.background.widgets[uid].enable = false; return; }
        const i = instance(uid);
        if (!i) return;
        if (session.on) session.end();
        remember(Translation.tr("Undo remove"));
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
        const f = frameOn(""), b = boxOf(i.type, i.size, skinName(i));
        const p = Place.drop({ x: i.at?.[`${f.W}x${f.H}`]?.x ?? i.x, y: i.at?.[`${f.W}x${f.H}`]?.y ?? i.y, w: b.w, h: b.h }, rectsOn(f.W, f.H, ""), clockRects(f.W, f.H), f, false);
        if (!p) { lastRemoved = i; say("", Translation.tr("No room left on the desktop. Remove a widget or make one smaller.")); return ""; }
        remember(Translation.tr("Undo add"));
        setInstances([...instances, i]);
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
            if (!wantIds.includes(instanceModel.get(r).uid) && !leaving[instanceModel.get(r).uid]) instanceModel.remove(r);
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
        if (w.instancesMigrated) { syncModel(); Qt.callLater(() => root.started = true); return; }
        const list = [];
        for (const t of ["serverStatus", "network", "audioBars"]) {
            const c = w[t];
            if (c && c.enable) list.push({ uid: `${t}-1`, type: t, x: Math.round(c.x), y: Math.round(c.y), size: "m", skin: c.skin ?? "" });
        }
        setInstances([...instances, ...list.map(root.current)]);
        w.instancesMigrated = true;
        syncModel();
        Qt.callLater(() => root.started = true);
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
    // the setup's own face, unless this widget was given another look
    function skinName(i) { return i?.skin || (Setups.face(i?.type ?? "") !== "" ? "setup" : "") || Appearance.style?.widgetSkin || globalSkin(); }
    function skinOf(uid) { return skinName(instance(uid)); }

    // ---------------------------------------------------------------- menu + store + settings
    signal menuRequested(string uid, string screenName, real x, real y)
    signal menuCloseRequested()
    property string menuScreen: ""
    function requestMenu(uid, screenName, x, y) { menuScreen = screenName; menuRequested(uid, screenName, x, y); }
    // the clock (and the old weather shape) are not instances: their menu writes their own config
    function ownMenu(uid) {
        const c = Config.options.background.widgets[uid], clock = uid === "clock";
        return [
            { header: clock ? Translation.tr("Clock") : Translation.tr("Weather") },
            ...(clock ? [
                { header: Translation.tr("Style"), small: true },
                { icon: "schedule", text: Translation.tr("Analog"), checked: c.style === "cookie", run: () => c.style = "cookie" },
                { icon: "123", text: Translation.tr("Digital"), checked: c.style === "digital", run: () => c.style = "digital" },
                { separator: true }] : []),
            ...(root.canUndo ? [{ icon: "undo", text: root.undoText, run: () => root.undo() }] : []),
            { icon: "widgets", text: Translation.tr("Widgets…"), run: () => root.openStore() },
            { icon: "tune", text: clock ? Translation.tr("Clock settings…") : Translation.tr("Widget settings…"), run: () => root.openSettings() },
            { icon: "delete", text: Translation.tr("Remove"), run: () => { if (clock) root.removeInstance(uid); else c.enable = false; } }
        ];
    }
    function menuEntriesFor(uid) {
        if (uid === "clock" || uid === "weather") return ownMenu(uid);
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
            ...(e?.sizes ?? []).map(z => ({ icon: icons[z], text: names[z], checked: size === z, run: () => root.updateInstance(uid, { size: z }, root.menuScreen) })),
            { header: Translation.tr("Style"), small: true },
            ...skins.map(k => ({ icon: k.icon, text: k.name, checked: skin === k.id, run: () => root.updateInstance(uid, { skin: k.id }, root.menuScreen) })),
            { separator: true },
            { icon: "open_with", text: Translation.tr("Move with the keys"), run: () => root.beginMove("keys", uid, root.menuScreen) },
            ...(root.canUndo ? [{ icon: "undo", text: root.undoText, run: () => root.undo() }] : []),
            { icon: "widgets", text: Translation.tr("Widgets…"), run: () => root.openStore() },
            { icon: "tune", text: Translation.tr("Widget settings…"), run: () => root.openSettings() },
            { icon: "delete", text: Translation.tr("Remove"), run: () => root.removeInstance(uid) }
        ];
    }
    property bool foldTest: false // IPC `foldTest true|false`: preview the Focus-mode fold without Focus mode
    property bool storeOpen: false
    property string storeScreen: ""
    function openStore(screenName) {
        session.end();
        storeScreen = screenName || ActiveScreen.name || (Quickshell.screens[0]?.name ?? "");
        storeOpen = true;
    }
    function closeStore() { storeOpen = false; }
    Connections {
        target: Screens
        function onScreensChanged() { if (root.storeOpen && !Screens.has(root.storeScreen)) root.closeStore(); }
    }
    function openSettings() { Quickshell.execDetached(["qs", "-c", "nexus", "ipc", "call", "settings", "open", "Desktop"]); }

    // qs -c nexus ipc call desktopWidgets <fn>
    IpcHandler {
        target: "desktopWidgets"
        function dragStats(): string { return root.dragStats(); }
        function restore(): string { return root.restoreRemoved(); }
        function undo(): string { return root.undo(); }
        function keys(uid: string, screenName: string): bool { return root.beginMove("keys", uid, screenName || ActiveScreen.name); } // then arrows, Enter, Esc
        function shown(): string { return JSON.stringify({ on: root.session.on, mode: root.session.mode, uid: root.session.uid, to: root.session.to, moved: root.session.moved, note: root.note }); }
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
        function simulateHold(uid: string, ms: int): string { return root.simulate(uid, "hold", ms, 0, 0); }
        function simulateDrag(uid: string, ms: int): string { const i = root.instance(uid); return root.simulate(uid, "move", ms, Math.max(0, (i?.x ?? 0) - 176), (i?.y ?? 0) + 176); }
        function simulateDragTo(uid: string, ms: int, x: int, y: int): string { return root.simulate(uid, "move", ms, x, y); }
        function simulateCancel(uid: string, ms: int, x: int, y: int): string { return root.simulate(uid, "cancel", ms, x, y); }
        function simulateResize(uid: string, ms: int, w: int, h: int): string { return root.simulate(uid, "size", ms, w, h); }
        function polling(): string { return JSON.stringify({ serverUsers: HomeServerData.serverUsers, netUsers: HomeServerData.netUsers, widgets: HomeServerData.widgetCount }); }
    }
}
