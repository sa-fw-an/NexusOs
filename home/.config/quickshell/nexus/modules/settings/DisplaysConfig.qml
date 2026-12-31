import qs.modules.ii.background.widgets.place
import qs.modules.common.motion
import QtQuick
import qs.modules.common.naming
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.services
import qs.services.core
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.settings.components
import qs.modules.settings.components.time
import "../common/sun/SunTimes.js" as Sun
import qs.modules.common.act
import qs.modules.common.request

// Displays: arrangement of several displays (GNOME / macOS style), per-display mode, scale and
// orientation, brightness and night light.
// Display changes are applied by custom/displays.lua (global NXD in Hyprland) and saved to
// custom/displays-ui.lua, keyed by each monitor's description (make model serial) so a monitor
// keeps its place whichever port it is plugged into. Every change is first previewed with a
// 15 s "Keep these display settings?" countdown and reverted unless confirmed.
SettingsPage {
    id: page
    title: Translation.tr("Displays")

    readonly property var hs: HyprSettings
    readonly property string home: Quickshell.env("HOME")
    readonly property string uiFile: `${home}/.config/hypr/custom/displays-ui.lua`
    readonly property string statusFile: `${Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"}/nexus-displays-status.json`

    property var outputs: []        // every output, see readOutputs()
    property var saved: ({ monitors: {}, layouts: {} })
    property bool lidClosed: false
    property bool loaded: false
    property string selectedKey: ""
    property real brightness: -1
    // inside the shell the slider drives the Brightness service (the keys, OSD and quick settings use
    // it). Writing brightnessctl directly would leave the service on a stale value: the next brightness key jumps
    // back.
    readonly property var backlight: SettingsPages.inShell ? (Brightness.monitors.find(m => m.internal && m.ready) ?? null) : null

    // Draft arrangement for the connected set (what the canvas shows; applied with "Apply")
    property var draft: null
    property bool dirty: false

    readonly property var physical: page.outputs.filter(o => !o.virtual)
    readonly property bool multi: page.physical.length > 1
    readonly property string setKey: page.physical.map(o => o.key).sort().join("|")
    readonly property var sel: page.outputs.find(o => o.key === page.selectedKey) ?? page.outputs[0] ?? null

    Component.onCompleted: {
        page.refresh();
        brightProc.running = true;
    }
    Component.onDestruction: {
        // Settings closed during the countdown: never leave an unconfirmed setup behind
        for (const s of page.steps) Quickshell.execDetached(s.cmd); // a way back that still waits for its try
        if (page.pending && page.previous)
            Quickshell.execDetached(["flock", page.lockFile, "hyprctl", "eval", page.applyLua(page.previous.layout, page.previous.monitors)]);
        if (page.modeFromHere) DisplayMode.revert();
    }

    // ---------------------------------------------------------------- reading
    Request {
        id: readProc
        command: ["bash", "-c",
            `hyprctl eval 'if NXD then NXD.status("${page.statusFile}") end' >/dev/null 2>&1
             printf '{"monitors":'; hyprctl monitors all -j
             s=$(jq -c . "${page.statusFile}" 2>/dev/null); printf ',"status":%s' "\${s:-null}" # empty or half written: the displays are still read
             printf ',"saved":'; "$HOME/.local/bin/nexus-lua-state" read "${page.uiFile}"
             printf '}'`]
        onAnswered: text => {
            try {
                const d = JSON.parse(text);
                page.lidClosed = d.status?.lid_closed === true;
                const s = d.saved ?? {};
                page.saved = { monitors: s.monitors ?? {}, layouts: s.layouts ?? {} };
                page.outputs = page.readOutputs(d.monitors ?? []);
                if (!page.outputs.some(o => o.key === page.selectedKey))
                    page.selectedKey = (page.outputs.find(o => o.internal) ?? page.outputs[0])?.key ?? "";
                if (!page.pending) {
                    page.draft = page.layoutFromActual();
                    page.dirty = false;
                }
                page.loaded = true;
            } catch (e) {
                console.warn("[Displays] could not read displays:", e);
            }
            page.settled();
        }
    }
    function refresh() {
        page.fresh = !stepProc.running && page.steps.length === 0;
        readProc.ask();
    }
    Timer {
        id: refreshTimer
        interval: 700
        onTriggered: page.refresh()
    }
    // Hotplug while the page is open
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (["monitoradded", "monitoraddedv2", "monitorremoved", "monitorremovedv2"].includes(event.name) && !page.pending)
                hotplugTimer.restart();
        }
    }
    Timer {
        id: hotplugTimer
        interval: 1200 // after custom/displays.lua has placed the new display
        onTriggered: page.refresh()
    }
    Process { id: brightSet }
    Process {
        id: brightProc
        command: ["brightnessctl", "-m", "-c", "backlight"]
        stdout: StdioCollector {
            onStreamFinished: {
                const p = text.trim().split(",");
                if (p.length >= 4) page.brightness = Number(p[3].replace("%", "")) / 100;
            }
        }
    }

    // names come from the shared modules/common/naming/DisplayNames.qml
    function isInternal(name) { return DisplayNames.isInternal(name); }
    function isVirtual(name) { return DisplayNames.isVirtual(name); }
    function modeOf(m) {
        return `${m.width}x${m.height}@${m.refreshRate.toFixed(2)}`;
    }
    function displayName(m) { return DisplayNames.name(m); }

    // Same keys as custom/displays.lua: the description, or the connector name when it is empty
    // or shared by two connected monitors.
    function readOutputs(list) {
        const count = {};
        for (const m of list) if (m.description) count[m.description] = (count[m.description] ?? 0) + 1;
        const out = list.filter(m => m.name !== "FALLBACK").map(m => {
            const virt = page.isVirtual(m.name);
            const key = (m.description && count[m.description] === 1) ? m.description : m.name;
            const rot = (m.transform % 2) === 1;
            const lw = Math.round((rot ? m.height : m.width) / (m.scale || 1));
            const lh = Math.round((rot ? m.width : m.height) / (m.scale || 1));
            const modes = (m.availableModes ?? []).map(s => {
                const r = s.match(/^(\d+)x(\d+)@([\d.]+)Hz$/);
                return r ? { w: Number(r[1]), h: Number(r[2]), hz: Number(r[3]), raw: `${r[1]}x${r[2]}@${r[3]}` } : null;
            }).filter(Boolean);
            return {
                name: m.name, key: key, description: m.description ?? "", label: page.displayName(m),
                internal: page.isInternal(m.name), virtual: virt,
                enabled: !m.disabled, x: m.x, y: m.y, width: m.width, height: m.height, lw: lw, lh: lh,
                scale: m.scale, transform: m.transform, refreshRate: m.refreshRate, mode: page.modeOf(m),
                modes: modes, vrrCapable: m.hardwareDetails?.vrrCapable === true, vrr: m.vrr === true,
                mirrorOf: m.mirrorOf, id: m.id
            };
        });
        // Numbers: built-in first, then the others in connector order; virtual outputs last
        const order = out.slice().sort((a, b) => (a.virtual - b.virtual) || (b.internal - a.internal) || (a.id - b.id));
        order.forEach((o, i) => o.number = i + 1);
        return out;
    }

    // The arrangement as it is now, as a layout for custom/displays.lua
    function layoutFromActual() {
        const phys = page.outputs.filter(o => !o.virtual);
        const savedLay = page.saved.layouts?.[page.setKey] ?? {};
        const lay = { mode: "join", pos: {}, off: {}, primary: "" };
        const byId = {};
        for (const o of page.outputs) byId[String(o.id)] = o;
        const mirrored = phys.filter(o => o.enabled && o.mirrorOf && o.mirrorOf !== "none");
        // While the lid is closed the built-in panel is off only because of docked mode
        const docked = (o) => o.internal && page.lidClosed && !o.enabled;
        for (const o of phys) {
            if (o.enabled) lay.pos[o.key] = { x: o.x, y: o.y };
            else if (docked(o)) {
                if (savedLay.pos?.[o.key]) lay.pos[o.key] = savedLay.pos[o.key];
                if (savedLay.off?.[o.key]) lay.off[o.key] = true;
            } else lay.off[o.key] = true;
        }
        const enabled = phys.filter(o => o.enabled || docked(o));
        if (mirrored.length > 0) {
            lay.mode = "mirror";
            lay.source = byId[mirrored[0].mirrorOf]?.key ?? phys.find(o => o.internal)?.key ?? phys[0]?.key;
        } else if (phys.length > 1 && enabled.length === 1 && !(page.lidClosed && savedLay.mode !== "single")) {
            lay.mode = "single";
            lay.single = enabled[0].key;
        }
        lay.primary = (savedLay.primary && phys.some(o => o.key === savedLay.primary)) ? savedLay.primary
            : (phys.find(o => o.internal)?.key ?? phys[0]?.key ?? "");
        return page.normalize(lay);
    }

    function monitorsFromActual() {
        const out = {};
        for (const o of page.outputs.filter(o => !o.virtual)) {
            const s = page.saved.monitors?.[o.key];
            if (!o.enabled && s) out[o.key] = s;
            else if (o.enabled) {
                out[o.key] = { mode: o.mode, scale: Math.round(o.scale * 10000) / 10000, transform: o.transform };
                if (o.vrrCapable) out[o.key].vrr = o.vrr ? 1 : 0;
                if (s?.icc) out[o.key].icc = s.icc; // the compositor does not tell it
            }
        }
        return out;
    }

    function copy(v) {
        return JSON.parse(JSON.stringify(v));
    }

    // ---------------------------------------------------------------- geometry
    // Logical size of an output under the draft's per-display settings
    function sizeOf(key) {
        const o = page.outputs.find(x => x.key === key);
        if (!o) return { w: 1920, h: 1080 };
        return { w: o.lw, h: o.lh };
    }
    function isOn(lay, o) {
        if (o.virtual) return o.enabled;
        if (lay.mode === "single") return o.key === lay.single;
        if (lay.mode === "mirror") return o.key === lay.source;
        return !lay.off?.[o.key];
    }
    // Rectangles of the displays that take part in the arrangement
    function rects(lay, exceptKey) {
        const out = [];
        for (const o of page.outputs) {
            if (o.key === exceptKey || !page.isOn(lay, o)) continue;
            const p = o.virtual ? { x: o.x, y: o.y } : (lay.pos?.[o.key] ?? { x: o.x, y: o.y });
            const s = page.sizeOf(o.key);
            out.push({ key: o.key, x: p.x, y: p.y, w: s.w, h: s.h, virtual: o.virtual });
        }
        return out;
    }
    function overlaps(a, b) {
        return a.x < b.x + b.w && b.x < a.x + a.w && a.y < b.y + b.h && b.y < a.y + a.h;
    }
    function touches(a, b) {
        const sideX = (a.x + a.w === b.x || b.x + b.w === a.x) && a.y < b.y + b.h && b.y < a.y + a.h;
        const sideY = (a.y + a.h === b.y || b.y + b.h === a.y) && a.x < b.x + b.w && b.x < a.x + a.w;
        return sideX || sideY;
    }

    // Nearest edge-to-edge spot for a w×h display wanted at (x, y): touching one of `others` along a
    // shared edge, overlapping none. Edges snap into line with the neighbour when close (`tol`).
    function snap(x, y, w, h, others, tol) {
        if (others.length === 0) return { x: 0, y: 0 };
        const minShare = 40;
        const clamp = (v, lo, hi) => Math.max(lo, Math.min(hi, v));
        const align = (v, cands) => {
            let best = v, d = tol;
            for (const c of cands) if (Math.abs(v - c) < d) { d = Math.abs(v - c); best = c; }
            return best;
        };
        const cands = [];
        for (const o of others) {
            const cy = align(clamp(y, o.y - h + minShare, o.y + o.h - minShare), [o.y, o.y + o.h - h, o.y + (o.h - h) / 2]);
            const cx = align(clamp(x, o.x - w + minShare, o.x + o.w - minShare), [o.x, o.x + o.w - w, o.x + (o.w - w) / 2]);
            cands.push({ x: o.x + o.w, y: cy }, { x: o.x - w, y: cy }, { x: cx, y: o.y + o.h }, { x: cx, y: o.y - h });
        }
        let best = null, bestD = Infinity;
        for (const c of cands) {
            const r = { x: Math.round(c.x), y: Math.round(c.y), w: w, h: h };
            if (others.some(o => page.overlaps(r, o))) continue;
            const d = Math.hypot(r.x - x, r.y - y);
            if (d < bestD) { bestD = d; best = r; }
        }
        return best ? { x: best.x, y: best.y } : { x: Math.round(x), y: Math.round(y) };
    }

    // Move the top-left of the physical arrangement to 0,0 and reattach any display left floating.
    function normalize(lay) {
        if (lay.mode !== "join") return lay;
        const phys = () => page.rects(lay).filter(r => !r.virtual);
        let rs = phys();
        for (let pass = 0; pass < rs.length; pass++) {
            rs = phys();
            const loose = rs.find((r, i) => rs.length > 1 && !rs.some((o, j) => i !== j && (page.touches(r, o))));
            if (!loose) break;
            const p = page.snap(loose.x, loose.y, loose.w, loose.h, rs.filter(o => o.key !== loose.key), 0);
            lay.pos[loose.key] = p;
        }
        rs = phys();
        if (rs.length === 0) return lay;
        const minX = Math.min(...rs.map(r => r.x)), minY = Math.min(...rs.map(r => r.y));
        for (const r of rs) lay.pos[r.key] = { x: r.x - minX, y: r.y - minY };
        return lay;
    }

    // A display gets another size: its neighbours move along, or a gap no pointer can cross (or an overlap) stays
    function resized(lay, key, w, h) {
        const rs = page.rects(lay), me = rs.find(r => r.key === key);
        if (lay.mode !== "join" || !me || (me.w === w && me.h === h)) return lay;
        const far = r => Math.abs(r.x - me.x) + Math.abs(r.y - me.y);
        const others = rs.filter(r => r !== me && !r.virtual).sort((a, b) => far(a) - far(b));
        const placed = [Object.assign({}, me, { w: w, h: h })], solid = rs.filter(r => r.virtual);
        for (const r of others) {
            const to = Object.assign({}, r, { x: r.x + (r.x >= me.x + me.w ? w - me.w : 0), y: r.y + (r.y >= me.y + me.h ? h - me.h : 0) });
            if (placed.concat(solid).some(o => page.overlaps(to, o)) || !placed.some(o => page.touches(to, o)))
                Object.assign(to, page.snap(to.x, to.y, to.w, to.h, placed.concat(solid), 0));
            placed.push(to);
        }
        const minX = Math.min(...placed.map(r => r.x)), minY = Math.min(...placed.map(r => r.y));
        const out = page.copy(lay);
        for (const r of placed) out.pos[r.key] = { x: r.x - minX, y: r.y - minY };
        return out;
    }

    // ---------------------------------------------------------------- editing the draft
    function editDraft(fn) {
        const d = page.copy(page.draft);
        d.pos = d.pos ?? {};
        d.off = d.off ?? {};
        fn(d);
        page.draft = page.normalize(d);
        page.dirty = JSON.stringify(page.draft) !== JSON.stringify(page.layoutFromActual());
    }
    function moveTo(key, x, y) {
        page.editDraft(d => {
            const s = page.sizeOf(key);
            d.pos[key] = page.snap(x, y, s.w, s.h, page.rects(d, key), canvas.snapTolerance);
        });
    }
    function placeRight(d, key) {
        const rs = page.rects(d, key).filter(r => !r.virtual);
        d.pos[key] = { x: rs.length ? Math.max(...rs.map(r => r.x + r.w)) : 0, y: rs.length ? Math.min(...rs.map(r => r.y)) : 0 };
    }
    function setMode(mode) {
        page.editDraft(d => {
            d.mode = mode;
            if (mode === "single" && !d.single) d.single = page.selectedKey && !page.sel?.virtual ? page.selectedKey : page.physical[0].key;
            if (mode === "mirror" && !d.source) d.source = page.physical.find(o => o.internal)?.key ?? page.physical[0].key;
            if (mode === "join") {
                d.off = {};
                for (const o of page.physical) if (!d.pos[o.key]) page.placeRight(d, o.key);
            }
        });
    }
    function setOn(key, on) {
        page.editDraft(d => {
            if (d.mode === "single") {
                if (on && key !== d.single) {
                    d.mode = "join";
                    d.off = {};
                    for (const o of page.physical) if (o.key !== key && o.key !== d.single) d.off[o.key] = true;
                    if (!d.pos[key]) page.placeRight(d, key);
                }
                return;
            }
            if (d.mode === "mirror") d.mode = "join";
            if (on) {
                delete d.off[key];
                if (!d.pos[key]) page.placeRight(d, key);
            } else {
                d.off[key] = true;
            }
            const onList = page.physical.filter(o => !d.off[o.key]);
            if (onList.length === 1 && page.physical.length > 1) {
                d.mode = "single";
                d.single = onList[0].key;
            }
        });
    }
    function setPrimary(key) {
        page.editDraft(d => d.primary = key);
    }

    // ---------------------------------------------------------------- display mode tiles
    // Laptop screen only / Duplicate / Extend / Second screen only, shared with the Super+P panel:
    // the DisplayMode service applies the mode, counts down and keeps (saves) or reverts it.
    property int modeHover: -1
    property bool modeFromHere: false
    function tryMode(id) {
        if (page.pending || DisplayMode.confirming) return false;
        if (page.later(() => page.tryMode(id))) return true;
        if (page.dirty) page.resetDraft();
        page.modeFromHere = true;
        if (!DisplayMode.select(id)) page.modeFromHere = false;
        return page.modeFromHere;
    }
    Connections {
        target: DisplayMode
        function onConfirmingChanged() {
            if (DisplayMode.confirming) {
                if (page.modeFromHere) modeKeepDialog.open();
            } else {
                if (modeKeepDialog.opened) modeKeepDialog.close();
                page.modeFromHere = false;
            }
            refreshTimer.restart();
        }
    }

    // ---------------------------------------------------------------- Lua
    function applyLua(layout, monitors) {
        return `if NXD then NXD.apply({ layout = ${page.hs.luaValue(layout)}, monitors = ${page.hs.luaValue(monitors)} }) else error("custom/displays.lua is not loaded") end`;
    }

    // ---------------------------------------------------------------- try / keep / revert
    property var previous: null      // { layout, monitors } before the change
    property var pending: null       // { layout, monitors } being tried
    property int countdown: 0

    // One command at a time, in the order of the clicks: hyprctl may take a second, and the way back must run after the
    // try it takes back. flock keeps the same order towards commands that outlive this page.
    readonly property string lockFile: `${Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"}/nexus-displays.lock`
    property var steps: []
    function step(cmd, done) {
        page.steps.push({ cmd: ["flock", page.lockFile].concat(cmd), done: done });
        page.nextStep();
    }
    function nextStep() {
        if (stepProc.running || page.steps.length === 0) return;
        const s = page.steps.shift();
        stepProc.done = s.done;
        stepProc.command = s.cmd;
        stepProc.running = true;
    }
    Process {
        id: stepProc
        property var done: null
        onExited: code => stepProc.done(code)
        onRunningChanged: if (!stepProc.running) page.nextStep()
    }
    // Between a way back (or a save) and the next look at the displays nobody knows what a new change starts from.
    // A change made meanwhile waits, the newest one only.
    property bool settling: false
    property bool fresh: false // the answer on its way was asked for after the last step
    property var waiting: null
    function later(change) {
        if (!page.settling) return false;
        page.waiting = change;
        return true;
    }
    function settled() {
        if (!page.settling || !page.fresh) return;
        page.settling = false;
        const w = page.waiting;
        page.waiting = null;
        if (w) w();
    }
    property bool trying: false    // the try has not come back yet
    property bool keepAfter: false // "Keep" was pressed meanwhile: it is saved once it is known to work

    function tryApply(layout, monitors) {
        if (!page.loaded || page.pending) return;
        page.previous = { layout: page.layoutFromActual(), monitors: page.monitorsFromActual() };
        page.pending = { layout: page.copy(layout), monitors: page.copy(monitors), set: page.setKey };
        page.trying = true;
        page.keepAfter = false;
        page.step(["hyprctl", "eval", page.applyLua(page.pending.layout, page.pending.monitors)], page.tryDone);
        page.countdown = 15;
        keepDialog.open();
        refreshTimer.restart();
    }
    // refused: nothing changed, so there is nothing to keep and no countdown to wait for
    function tryDone(code) {
        page.trying = false;
        if (!page.pending) return; // taken back meanwhile
        if (code === 0) {
            refreshTimer.restart();
            if (page.keepAfter) page.keep();
            return;
        }
        page.pending = null;
        page.settling = true;
        keepDialog.close();
        refreshTimer.restart();
        Act.say(Translation.tr("The displays were not changed"), Translation.tr("The window manager refused these settings."));
    }
    // A per-display setting (resolution, refresh, scale, orientation, VRR) for the selected display
    function tryChange(changes, key) {
        key = key ?? page.sel?.key;
        if (page.later(() => page.tryChange(changes, key))) return;
        const o = page.outputs.find(o => o.key === key);
        if (!o || o.virtual) return;
        const mons = page.monitorsFromActual();
        mons[o.key] = Object.assign({}, mons[o.key] ?? {}, changes);
        const now = Object.assign({ scale: o.scale || 1, transform: o.transform }, changes);
        const [, mw, mh] = /^(\d+)x(\d+)/.exec(changes.mode ?? "") ?? ["", o.width, o.height];
        const size = [mw, mh].map(v => Math.round(Number(v) / now.scale));
        if (now.transform % 2 === 1) size.reverse();
        page.tryApply(page.resized(page.draft, o.key, size[0], size[1]), mons);
    }
    function applyDraft() {
        const draft = page.copy(page.draft); // reading the displays again resets it
        if (page.later(() => page.tryApply(draft, page.monitorsFromActual()))) return;
        page.tryApply(draft, page.monitorsFromActual());
    }
    function resetDraft() {
        page.draft = page.layoutFromActual();
        page.dirty = false;
    }
    function keep() {
        const p = page.pending;
        if (!p) return;
        if (page.trying) { page.keepAfter = true; return; }
        const st = page.copy(page.saved);
        st.monitors = Object.assign({}, st.monitors ?? {}, p.monitors);
        st.layouts = st.layouts ?? {};
        const primaryBefore = st.layouts[p.set]?.primary;
        st.layouts[p.set] = p.layout; // a display may have been plugged in during the countdown
        page.saved = st;
        page.pending = null;
        page.settling = true;
        page.dirty = false;
        keepDialog.close();
        const lua = "-- Generated by NexusOS Settings → Displays. Changes made by hand are overwritten; use the Settings app.\n"
            + "-- Loaded by custom/displays.lua. Displays are keyed by description (make model serial).\n"
            + `-- @state ${JSON.stringify(st)}\n\n`
            + `if NXD then\n    NXD.state = ${page.hs.luaValue(st, "    ")}\nend\n`;
        page.step(["bash", "-c",
            `printf '%s' "$1" | "$HOME/.local/bin/nexus-lua-state" write "$2" && hyprctl eval 'dofile("'"$2"'") if NXD then NXD.apply() end' >/dev/null`,
            "nexus-displays", lua, page.uiFile], code => {
                refreshTimer.restart();
                if (code !== 0) Act.say(Translation.tr("The display settings were not saved"), Translation.tr("They are lost at the next start. Is the disk full?"));
            });
        // The old Displays page saved rules per connector in settings-ui.lua: those would override these
        for (const name of Object.keys(page.hs.state.monitors ?? {})) page.hs.setMonitor(name, null);
        // Primary display: notifications pop up there (the top bar and dock show on every display)
        const prim = page.outputs.find(o => o.key === p.layout.primary);
        if (prim && page.multi && p.layout.primary !== primaryBefore) {
            Config.options.notifications.monitor.enable = true;
            Config.options.notifications.monitor.name = prim.name;
        }
        refreshTimer.restart();
    }
    function revert() {
        if (page.pending && page.previous) {
            page.settling = true;
            page.step(["hyprctl", "eval", page.applyLua(page.previous.layout, page.previous.monitors)], code => {
                refreshTimer.restart();
                if (code !== 0) Act.say(Translation.tr("The display settings from before did not come back"), Translation.tr("The window manager refused them."));
            });
        }
        page.pending = null;
        keepDialog.close();
        refreshTimer.restart();
    }

    function setDockOn(v) {
        Config.options.dock.showOn = v;
        // the dock finds the primary display through the notifications setting
        const prim = page.outputs.find(o => o.key === page.draft?.primary);
        if (v === "primary" && prim && !Config.options.notifications.monitor.enable) {
            Config.options.notifications.monitor.enable = true;
            Config.options.notifications.monitor.name = prim.name;
        }
        return v;
    }

    // Test hooks (SettingsWindow ipc pageCall)
    function testState() {
        return { outputs: page.outputs.map(o => ({ name: o.name, key: o.key, number: o.number, enabled: o.enabled, x: o.x, y: o.y })), draft: page.draft, dirty: page.dirty, pending: !!page.pending, lid: page.lidClosed };
    }
    function testMove(a) { page.moveTo(a.key, a.x, a.y); return page.draft; }
    function testMode(m) { page.setMode(m.mode); if (m.single) page.editDraft(d => d.single = m.single); return page.draft; }
    function testOn(a) { page.setOn(a.key, a.on); return page.draft; }
    function testPrimary(k) { page.setPrimary(k); return page.draft; }
    function testSelect(k) { page.selectedKey = k; return k; }
    function testApply() { page.applyDraft(); return true; }
    function testKeep() { page.keep(); return true; }
    function testRevert() { page.revert(); return true; }
    function testIdentify() { page.identify(); return true; }
    function testChange(c) { page.tryChange(c); return true; }
    function testDock(v) { return page.setDockOn(v); }
    function testModeTile(id) { return page.tryMode(id); }

    // ---------------------------------------------------------------- identify
    property bool identifying: false
    function identify() {
        page.identifying = true;
        identifyTimer.restart();
    }
    Timer {
        id: identifyTimer
        interval: 2000
        onTriggered: page.identifying = false
    }
    Variants {
        model: Screens.screens // no FALLBACK/zero-size screens (quickshell#919)
        PanelWindow {
            id: idWin
            required property var modelData
            readonly property var out: page.outputs.find(o => o.name === modelData.name) ?? null
            screen: modelData
            visible: page.identifying || idFade.running || idBox.opacity > 0
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "nexus:display-identify"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            implicitWidth: 240
            implicitHeight: 240
            mask: Region {}
            Rectangle {
                id: idBox
                anchors.fill: parent
                radius: Appearance.rounding.large
                color: Appearance.m3colors.m3surfaceContainerHigh
                border.width: 1
                border.color: Qt.alpha(Appearance.colors.colOutlineVariant, 0.6)
                opacity: page.identifying ? 1 : 0
                Behavior on opacity {
                    Anim { id: idFade; type: Anim.DefaultEffects }
                }
                ColumnLayout {
                    anchors.centerIn: parent
                    spacing: Appearance.spacing.xxs
                    StyledText {
                        Layout.alignment: Qt.AlignHCenter
                        text: idWin.out ? `${idWin.out.number}` : ""
                        font.pixelSize: 120
                        font.weight: Font.DemiBold
                        color: Appearance.colors.colOnLayer1
                    }
                    StyledText {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.maximumWidth: 210
                        elide: Text.ElideRight
                        text: idWin.out?.label ?? ""
                        font.pixelSize: Appearance.font.pixelSize.small
                        color: Appearance.colors.colSubtext
                    }
                }
            }
        }
    }

    // ---------------------------------------------------------------- UI: arrangement
    SettingsGroup {
        title: Translation.tr("Arrangement")
        description: page.multi ? Translation.tr("Drag the displays to match how they sit on your desk. Select one to change its settings.") : ""
        visible: page.loaded
        headerSuffix: [
            SettingsButton {
                label: Translation.tr("Identify")
                visible: page.outputs.length > 0
                onClicked: page.identify()
            }
        ]

        SettingsRow {
            minHeight: canvas.height + 24
            belowContent: [
                Item {
                    id: canvas
                    Layout.fillWidth: true
                    implicitHeight: 230
                    height: 230

                    readonly property real pad: 24
                    // Frozen while dragging so the scale doesn't change under the pointer
                    property var frozen: null
                    readonly property var geo: canvas.frozen ?? canvas.computeGeo()
                    readonly property real snapTolerance: 12 / (canvas.geo.f || 1)
                    function computeGeo() {
                        const lay = page.draft;
                        const items = page.outputs.map(o => canvas.rectFor(o, lay, null));
                        if (items.length === 0) return { f: 0.1, ox: 0, oy: 0 };
                        const minX = Math.min(...items.map(r => r.x)), minY = Math.min(...items.map(r => r.y));
                        const maxX = Math.max(...items.map(r => r.x + r.w)), maxY = Math.max(...items.map(r => r.y + r.h));
                        const bw = Math.max(1, maxX - minX), bh = Math.max(1, maxY - minY);
                        const f = Math.min((canvas.width - 2 * canvas.pad) / bw, (canvas.height - 2 * canvas.pad) / bh, 0.12);
                        return { f: f, ox: (canvas.width - bw * f) / 2 - minX * f, oy: (canvas.height - bh * f) / 2 - minY * f };
                    }
                    // Logical rectangle of an output on the canvas; displays that are off sit after the others
                    function rectFor(o, lay, _) {
                        const s = page.sizeOf(o.key);
                        if (!lay) return { x: o.x, y: o.y, w: s.w, h: s.h, on: o.enabled };
                        if (o.virtual) return { x: o.x, y: o.y, w: s.w, h: s.h, on: true };
                        const on = page.isOn(lay, o);
                        if (lay.mode === "mirror" && !on) {
                            const src = lay.pos?.[lay.source] ?? { x: 0, y: 0 };
                            return { x: src.x, y: src.y, w: page.sizeOf(lay.source).w, h: page.sizeOf(lay.source).h, on: false, mirror: true };
                        }
                        if (on) {
                            const p = lay.pos?.[o.key] ?? { x: o.x, y: o.y };
                            return { x: p.x, y: p.y, w: s.w, h: s.h, on: true };
                        }
                        const live = page.rects(lay).filter(r => !r.virtual);
                        const right = live.length ? Math.max(...live.map(r => r.x + r.w)) : 0;
                        const offs = page.physical.filter(x => !page.isOn(lay, x) && !(lay.mode === "mirror"));
                        const i = offs.findIndex(x => x.key === o.key);
                        let x0 = right + 400;
                        for (let j = 0; j < i; j++) x0 += page.sizeOf(offs[j].key).w + 400;
                        return { x: x0, y: 0, w: s.w, h: s.h, on: false };
                    }

                    // Snap preview while dragging
                    Rectangle {
                        id: ghost
                        visible: false
                        radius: Appearance.style.radius(6)
                        color: "transparent"
                        border.width: 1
                        border.color: Appearance.colors.colPrimary
                        opacity: 0.7
                    }

                    Repeater {
                        model: page.outputs
                        delegate: Rectangle {
                            id: tile
                            required property var modelData
                            required property int index
                            readonly property var o: modelData
                            readonly property var r: canvas.rectFor(o, page.draft, null)
                            readonly property bool selected: page.selectedKey === o.key
                            readonly property bool movable: page.multi && !o.virtual && r.on && page.draft?.mode === "join" && !page.pending
                            readonly property bool primary: page.multi && page.draft?.mode === "join" && page.draft?.primary === o.key
                            property bool dragging: false
                            property real dragX: 0
                            property real dragY: 0

                            x: dragging ? dragX : canvas.geo.ox + r.x * canvas.geo.f
                            y: dragging ? dragY : canvas.geo.oy + r.y * canvas.geo.f
                            width: Math.max(24, r.w * canvas.geo.f)
                            height: Math.max(18, r.h * canvas.geo.f)
                            z: dragging ? 10 : (r.mirror ? 1 : 2)
                            visible: !(r.mirror)
                            radius: Appearance.style.radius(6)
                            color: o.virtual ? Appearance.colors.colLayer1 : (r.on ? Appearance.colors.colLayer2 : "transparent")
                            border.width: selected ? 2 : 1
                            // Remote Desktop screens can't be moved: a fainter outline and a "Remote" label
                            border.color: selected ? Appearance.colors.colPrimary : Qt.alpha(Appearance.colors.colOutline, o.virtual ? 0.25 : (r.on ? 0.55 : 0.35))
                            opacity: r.on ? (o.virtual && !selected ? 0.75 : 1) : 0.6

                            Behavior on x { enabled: !tile.dragging; Anim { type: Anim.StandardSmall } }
                            Behavior on y { enabled: !tile.dragging; Anim { type: Anim.StandardSmall } }
                            Behavior on width { Anim { type: Anim.StandardSmall } }
                            Behavior on height { Anim { type: Anim.StandardSmall } }
                            Behavior on opacity { Anim { type: Anim.DefaultEffects } }
                            Behavior on border.color { CAnim { baseDuration: Appearance.animation.motion.defaultEffects } }

                            // Space or Enter selects it, the arrows move it to that side of the others
                            activeFocusOnTab: visible
                            Accessible.role: Accessible.Button
                            Accessible.name: `${tile.o.number}  ${tile.o.label}` + (tile.r.on ? "" : ", " + Translation.tr("Off"))
                            Accessible.onPressAction: page.selectedKey = tile.o.key
                            Keys.onPressed: event => {
                                const far = { [Qt.Key_Left]: [-1, 0], [Qt.Key_Right]: [1, 0], [Qt.Key_Up]: [0, -1], [Qt.Key_Down]: [0, 1] }[event.key];
                                if (far && tile.movable) page.moveTo(tile.o.key, tile.r.x + far[0] * 100000, tile.r.y + far[1] * 100000);
                                else if ([Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(event.key)) page.selectedKey = tile.o.key;
                                else return;
                                event.accepted = true;
                            }
                            Rectangle {
                                anchors.fill: parent
                                anchors.margins: -3
                                visible: tile.activeFocus
                                color: "transparent"
                                radius: tile.radius + 3
                                border.width: 2
                                border.color: Appearance.colors.colFocus
                            }

                            // number (top left)
                            Rectangle {
                                x: 6; y: 6
                                width: Math.max(20, numText.implicitWidth + 10); height: 20
                                radius: Appearance.style.radius(4)
                                color: tile.selected ? Appearance.colors.colPrimary : Appearance.colors.colLayer1
                                border.width: tile.selected ? 0 : 1
                                border.color: Qt.alpha(Appearance.colors.colOutlineVariant, 0.8)
                                visible: tile.height > 40 && tile.width > 50
                                Behavior on color { CAnim { baseDuration: Appearance.animation.motion.defaultEffects } }
                                StyledText {
                                    id: numText
                                    anchors.centerIn: parent
                                    text: page.draft?.mode === "mirror" && tile.o.key === page.draft.source
                                        ? page.physical.map(x => x.number).sort().join(" + ") : `${tile.o.number}`
                                    font.pixelSize: Appearance.font.pixelSize.smaller
                                    font.weight: Font.DemiBold
                                    color: tile.selected ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer1
                                }
                            }
                            ColumnLayout {
                                anchors.centerIn: parent
                                width: parent.width - 16
                                spacing: 0
                                visible: tile.height > 36
                                StyledText {
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignHCenter
                                    elide: Text.ElideRight
                                    text: page.draft?.mode === "mirror" && tile.o.key === page.draft.source && page.multi ? Translation.tr("Mirrored displays") : tile.o.label
                                    font.pixelSize: Appearance.font.pixelSize.smallie
                                    color: Appearance.colors.colOnLayer1
                                }
                                StyledText {
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignHCenter
                                    elide: Text.ElideRight
                                    visible: tile.height > 56
                                    text: !tile.r.on ? Translation.tr("Off")
                                        : `${tile.o.width} × ${tile.o.height}` + (tile.primary ? "  ·  " + Translation.tr("Primary") : "") + (tile.o.virtual ? "  ·  " + Translation.tr("Remote") : "")
                                    font.pixelSize: Appearance.font.pixelSize.smaller
                                    color: Appearance.colors.colSubtext
                                }
                            }

                            MouseArea {
                                id: tileMouse
                                preventStealing: true // the page must not take the screen for a scroll
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton // right while holding: back where it was
                                cursorShape: tile.movable ? (tile.dragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor) : (tile.o.virtual ? Qt.ArrowCursor : Qt.PointingHandCursor)
                                onPressed: mouse => { if (mouse.button === Qt.LeftButton) page.selectedKey = tile.o.key; }
                            }
                            Grab {
                                id: tileHand
                                area: tileMouse; space: canvas; item: tile; threshold: 4
                                armed: tile.movable
                                function done() {
                                    ghost.visible = false;
                                    // keep the dragged tile under the pointer's scale until the move animates
                                    tile.dragging = false;
                                    canvas.frozen = null;
                                }
                                onStarted: {
                                    canvas.frozen = canvas.geo;
                                    tile.dragX = itemX; tile.dragY = itemY;
                                    tile.dragging = true;
                                }
                                onMoved: {
                                    tile.dragX = itemX; tile.dragY = itemY;
                                    // where it would land
                                    const g = canvas.frozen, s = page.sizeOf(tile.o.key);
                                    const sp = page.snap((tile.dragX - g.ox) / g.f, (tile.dragY - g.oy) / g.f, s.w, s.h, page.rects(page.draft, tile.o.key), canvas.snapTolerance);
                                    ghost.x = g.ox + sp.x * g.f;
                                    ghost.y = g.oy + sp.y * g.f;
                                    ghost.width = tile.width;
                                    ghost.height = tile.height;
                                    ghost.visible = true;
                                }
                                onDropped: {
                                    const g = canvas.frozen;
                                    page.moveTo(tile.o.key, (tile.dragX - g.ox) / g.f, (tile.dragY - g.oy) / g.f);
                                    done();
                                }
                                onCancelled: done()
                            }
                        }
                    }

                    StyledText {
                        anchors.bottom: parent.bottom
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottomMargin: Appearance.spacing.xxs
                        visible: !page.multi
                        // only the built-in panel and Remote Desktop screens: nothing can be arranged
                        text: page.outputs.some(o => o.virtual)
                            ? Translation.tr("Remote desktop screens are managed automatically and can't be arranged. Connect a monitor to arrange it.")
                            : Translation.tr("Connect a display to arrange it")
                        width: Math.min(implicitWidth, parent.width - 16)
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.WordWrap
                        font.pixelSize: Appearance.font.pixelSize.smallie
                        color: Appearance.colors.colSubtext
                    }
                }
            ]
        }

        // Apply / Reset for arrangement changes
        SettingsRow {
            visible: page.dirty && !page.pending && !DisplayMode.confirming
            title: Translation.tr("Arrangement changed")
            subtitle: Translation.tr("You'll have 15 seconds to keep or undo it.")
            SettingsButton { label: Translation.tr("Reset"); onClicked: page.resetDraft() }
            SettingsButton { label: Translation.tr("Apply"); suggested: true; onClicked: page.applyDraft() }
        }

        // Display mode: the same four options as Super+P (services/DisplayMode.qml)
        SettingsRow {
            visible: page.physical.some(o => o.internal)
            title: Translation.tr("Mode")
            subtitle: Translation.tr("Same as Super+P. You'll have 15 seconds to keep or undo it.")
            enabled: !page.pending
            belowContent: DisplayModeTiles {
                Layout.fillWidth: true
                tileColor: Appearance.colors.colLayer1
                selectedIndex: page.modeHover
                onHovered: i => page.modeHover = i
                onActivated: id => page.tryMode(id)
            }
        }
        SettingsRow {
            visible: page.multi && page.draft?.mode === "single"
            title: Translation.tr("Use only")
            subtitle: Translation.tr("The other displays turn off.")
            SettingsComboBox {
                options: page.physical.map(o => ({ label: `${o.number}  ${o.label}`, value: o.key }))
                current: page.draft?.single ?? ""
                onSelected: v => page.editDraft(d => d.single = v)
            }
        }
        SettingsRow {
            visible: page.multi && page.draft?.mode === "mirror"
            title: Translation.tr("Mirror the image of")
            subtitle: Translation.tr("Its resolution is used on every display.")
            SettingsComboBox {
                options: page.physical.map(o => ({ label: `${o.number}  ${o.label}`, value: o.key }))
                current: page.draft?.source ?? ""
                onSelected: v => page.editDraft(d => d.source = v)
            }
        }
        SettingsRow {
            visible: page.multi && page.draft?.mode === "join"
            title: Translation.tr("Primary display")
            subtitle: Translation.tr("Notifications appear here. The top bar shows on every display.")
            SettingsComboBox {
                options: page.physical.filter(o => page.draft && page.isOn(page.draft, o)).map(o => ({ label: `${o.number}  ${o.label}`, value: o.key }))
                current: page.draft?.primary ?? ""
                onSelected: v => page.setPrimary(v)
            }
        }
        SettingsRow {
            visible: page.outputs.length > 1
            title: Translation.tr("Show dock on")
            subtitle: (Config.options.dock.showOn ?? "all") === "primary" ? Translation.tr("Only the primary display shows the dock.") : Translation.tr("Every display has its own dock, including remote desktop screens.")
            SettingsSegmented {
                options: [
                    { label: Translation.tr("All displays"), value: "all" },
                    { label: Translation.tr("Primary only"), value: "primary" }
                ]
                currentValue: Config.options.dock.showOn ?? "all"
                onSelected: v => page.setDockOn(v)
            }
        }
        SettingsRow {
            visible: page.lidClosed && page.physical.some(o => !o.internal)
            title: Translation.tr("Lid closed")
            subtitle: Translation.tr("The built-in display is off while the lid is closed and turns back on when you open it.")
        }
    }

    // ---------------------------------------------------------------- UI: selected display
    readonly property var selModes: page.sel?.modes ?? []
    readonly property var resolutions: [...new Set(page.selModes.map(m => `${m.w}x${m.h}`))]
    readonly property string currentRes: page.sel ? `${page.sel.width}x${page.sel.height}` : ""
    readonly property var rates: page.selModes.filter(m => `${m.w}x${m.h}` === page.currentRes)
    // Scales that give a whole-pixel desktop size on this resolution
    readonly property var scales: {
        if (!page.sel) return [1];
        const w = page.sel.width, h = page.sel.height;
        return [1, 1.2, 1.25, 4 / 3, 1.5, 1.6, 5 / 3, 1.75, 2, 2.5, 3].filter(s => {
            const lw = w / s, lh = h / s;
            return Math.abs(lw - Math.round(lw)) < 0.01 && Math.abs(lh - Math.round(lh)) < 0.01 && lh >= 480;
        });
    }
    readonly property bool selOn: !!page.sel && !!page.draft && page.isOn(page.draft, page.sel)
    readonly property bool showSel: !!page.sel && !page.sel.virtual && page.sel.enabled && !page.selMirrored
    readonly property bool selMirrored: !!page.sel && page.draft?.mode === "mirror" && page.sel.key !== page.draft.source

    SettingsGroup {
        title: page.sel ? (page.multi ? `${page.sel.number}  ${page.sel.label}` : page.sel.label) : ""
        description: page.sel && !page.sel.internal && !page.sel.virtual && page.sel.description ? `${page.sel.description} · ${page.sel.name}` : ""
        visible: !!page.sel

        SettingsRow {
            visible: page.sel?.virtual ?? false
            title: Translation.tr("Managed by Remote Desktop")
            subtitle: (page.sel?.virtual ? `${page.sel.width} × ${page.sel.height} at ${Math.round((page.sel.scale ?? 1) * 100)}%. ` : "")
                + Translation.tr("Resolution follows your Remote Desktop window. This screen exists while a remote session is connected and can't be moved, mirrored or made primary.")
        }
        SettingsSwitchRow {
            visible: page.multi && !(page.sel?.virtual ?? true)
            title: Translation.tr("Use this display")
            subtitle: page.selMirrored ? Translation.tr("Shows the same image as the mirrored display.") : ""
            checked: page.selOn || page.selMirrored
            enabled: !page.pending
            onToggled: v => page.setOn(page.sel.key, v)
        }

        SettingsRow {
            visible: page.showSel
            title: Translation.tr("Orientation")
            SettingsComboBox {
                implicitWidth: 200
                options: [
                    { label: Translation.tr("Landscape"), value: 0 },
                    { label: Translation.tr("Portrait"), value: 1 },
                    { label: Translation.tr("Portrait (flipped)"), value: 3 },
                    { label: Translation.tr("Landscape (flipped)"), value: 2 }
                ]
                current: page.sel?.transform ?? 0
                onSelected: v => page.tryChange({ transform: v })
            }
        }
        SettingsRow {
            visible: page.showSel
            title: Translation.tr("Resolution")
            subtitle: page.resolutions.length <= 1 ? Translation.tr("This display has one resolution.") : ""
            SettingsComboBox {
                implicitWidth: 200
                enabled: page.resolutions.length > 1
                options: page.resolutions.map(r => ({ label: r.replace("x", " × "), value: r }))
                current: page.currentRes
                onSelected: v => {
                    const best = page.selModes.filter(m => `${m.w}x${m.h}` === v).sort((a, b) => b.hz - a.hz)[0];
                    if (best) page.tryChange({ mode: best.raw });
                }
            }
        }
        SettingsRow {
            visible: page.showSel
            title: Translation.tr("Refresh rate")
            SettingsComboBox {
                implicitWidth: 200
                enabled: page.rates.length > 1
                options: page.rates.map(m => ({ label: `${m.hz.toFixed(2)} Hz`, value: m.raw }))
                current: page.rates.find(m => Math.abs(m.hz - (page.sel?.refreshRate ?? 0)) < 0.05)?.raw ?? ""
                onSelected: v => page.tryChange({ mode: v })
            }
        }
        SettingsSwitchRow {
            visible: page.showSel && (page.sel?.vrrCapable ?? false)
            title: Translation.tr("Variable refresh rate")
            subtitle: Translation.tr("Matches the refresh rate to games and video for smoother motion.")
            checked: page.sel?.vrr ?? false
            onToggled: v => page.tryChange({ vrr: v ? 1 : 0 })
        }
        ColourProfileRow {
            visible: page.showSel && !(page.sel?.virtual ?? true)
            current: page.saved.monitors?.[page.sel?.key ?? ""]?.icc ?? ""
            onSelected: path => page.tryChange({ icc: path })
        }
        SettingsRow {
            visible: page.showSel
            title: Translation.tr("Scale")
            subtitle: Translation.tr("Makes text, windows and the cursor bigger or smaller.")
            belowContent: Flow {
                Layout.fillWidth: true
                spacing: Appearance.spacing.s
                Repeater {
                    model: page.scales
                    delegate: SettingsButton {
                        required property var modelData
                        readonly property bool active: Math.abs((page.sel?.scale ?? 1) - modelData) < 0.01
                        label: `${Math.round(modelData * 100)}%`
                        suggested: active
                        onClicked: if (!active) page.tryChange({ scale: Math.round(modelData * 10000) / 10000 })
                    }
                }
            }
        }
        SettingsSliderRow {
            visible: page.showSel && (!!page.backlight || page.brightness >= 0) && (page.sel?.internal ?? false)
            title: Translation.tr("Brightness")
            from: 0.05; to: 1
            fromLabel: ""; toLabel: ""
            formatValue: v => `${Math.round(v * 100)}%`
            value: page.backlight ? page.backlight.brightness : page.brightness
            onMoved: v => {
                if (page.backlight) {
                    page.backlight.setBrightness(v);
                    return;
                }
                page.brightness = v;
                brightSet.command = ["brightnessctl", "-q", "-c", "backlight", "set", `${Math.round(v * 100)}%`];
                brightSet.running = true; // while it runs: once more afterwards, with the newest value
            }
        }
    }

    // ---------------------------------------------------------------- night light
    SettingsGroup {
        title: Translation.tr("Night light")
        description: Translation.tr("Makes the screen warmer to reduce eye strain at night.")
        SettingsSwitchRow {
            title: Translation.tr("Night light now")
            subtitle: Translation.tr("Turns night light on or off until the next scheduled change.")
            checked: Hyprsunset.temperatureActive
            onToggled: v => Hyprsunset.toggleTemperature(v)
        }
        SettingsSwitchRow {
            title: Translation.tr("Schedule")
            subtitle: !Config.options.light.night.automatic ? Translation.tr("Off")
                : (Config.options.light.night.schedule === "sun" && nightSun.sunset !== "")
                    ? Translation.tr("On from sunset (%1) to sunrise (%2)").arg(nightFrom.shown(nightSun.sunset)).arg(nightFrom.shown(nightSun.sunrise))
                    : Translation.tr("On from %1 to %2").arg(nightFrom.shown(Config.options.light.night.from)).arg(nightFrom.shown(Config.options.light.night.to))
            checked: Config.options.light.night.automatic
            onToggled: v => Config.options.light.night.automatic = v
            // today's sunset / sunrise at the time zone's reference city (SunTimes.js, NOAA)
            Process {
                id: nightSun
                property string sunset: ""
                property string sunrise: ""
                property string zone: ""
                running: true
                command: ["bash", "-c", Sun.tzCommand]
                stdout: StdioCollector {
                    onStreamFinished: {
                        const c = Sun.parseTz(this.text);
                        if (!c) return;
                        const t = Sun.sunTimes(new Date(), c.lat, c.lon);
                        nightSun.zone = c.zone;
                        nightSun.sunset = t ? Sun.hhmm(t.sunset) : "";
                        nightSun.sunrise = t ? Sun.hhmm(t.sunrise) : "";
                    }
                }
            }
        }
        CfgSegmented { // GNOME Settings › Night Light: "Sunset to Sunrise" | "Manual Schedule"
            visible: Config.options.light.night.automatic
            title: Translation.tr("Turn on")
            subtitle: Config.options.light.night.schedule === "sun" && nightSun.zone !== ""
                ? Translation.tr("Sun times for %1, from your time zone.").arg(nightSun.zone.split("/").pop().replace(/_/g, " ")) : ""
            path: "light.night.schedule"
            options: [{ label: Translation.tr("Sunset to sunrise"), value: "sun" }, { label: Translation.tr("Custom times"), value: "custom" }]
        }
        SettingsRow {
            visible: Config.options.light.night.automatic && Config.options.light.night.schedule !== "sun"
            title: Translation.tr("Times")
            TimeField {
                id: nightFrom
                value: Config.options.light.night.from
                onCommitted: v => Config.options.light.night.from = v
            }
            StyledText {
                text: Translation.tr("to")
                font.pixelSize: Appearance.font.pixelSize.smallie
                color: Appearance.colors.colSubtext
            }
            TimeField {
                value: Config.options.light.night.to
                onCommitted: v => Config.options.light.night.to = v
            }
        }
        SettingsSliderRow {
            title: Translation.tr("Colour temperature")
            from: 2500; to: 6000; stepSize: 100
            fromLabel: Translation.tr("Warmer"); toLabel: Translation.tr("Cooler")
            formatValue: v => `${Math.round(v)} K`
            value: Config.options.light.night.colorTemperature
            onMoved: v => Config.options.light.night.colorTemperature = Math.round(v)
        }
    }

    SettingsDialog {
        id: keepDialog
        title: Translation.tr("Keep these display settings?")
        description: page.countdown === 1 ? Translation.tr("Reverting in 1 second.") : Translation.tr("Reverting in %1 seconds.").arg(page.countdown)
        closePolicy: Popup.NoAutoClose
        Timer {
            interval: 1000
            repeat: true
            running: keepDialog.opened
            onTriggered: {
                page.countdown -= 1;
                if (page.countdown <= 0) page.revert();
            }
        }
        buttons: [
            Item { Layout.fillWidth: true },
            SettingsButton { label: Translation.tr("Revert"); onClicked: page.revert() },
            SettingsButton { label: Translation.tr("Keep changes"); suggested: true; onClicked: page.keep() }
        ]
    }

    SettingsDialog {
        id: modeKeepDialog
        title: Translation.tr("Keep these display settings?")
        description: `${DisplayMode.modeLabel(DisplayMode.pendingMode)}. Reverting in ${DisplayMode.countdown} second${DisplayMode.countdown === 1 ? "" : "s"}.`
        closePolicy: Popup.NoAutoClose
        buttons: [
            Item { Layout.fillWidth: true },
            SettingsButton { label: Translation.tr("Revert"); onClicked: DisplayMode.revert() },
            SettingsButton { label: Translation.tr("Keep changes"); suggested: true; onClicked: DisplayMode.keep() }
        ]
    }
}
