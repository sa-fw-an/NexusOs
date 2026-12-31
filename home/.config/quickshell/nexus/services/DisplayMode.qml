pragma Singleton
pragma ComponentBehavior: Bound

import "../modules/common/hypr/Lua.js" as Lua
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.modules.common
import qs.modules.common.act
import qs.modules.common.request

/**
 * NexusOS display mode ("Project", Windows SUPER+P style): Laptop screen only / Duplicate /
 * Extend / Second screen only. Shared by the SUPER+P panel (modules/ii/displayMode), the
 * sidebar quick toggle and Settings → Displays.
 *
 * Changes go through custom/displays.lua (global NXD in Hyprland) exactly like the Displays page:
 * NXD.apply({ layout, monitors }) previews, a 15 s "Keep these display settings?" countdown
 * reverts unless kept, and Keep saves the layout for the connected set in custom/displays-ui.lua
 * (same file and format, re-read right before writing so the Displays page's edits are kept).
 * Hotplug and lid are handled by displays.lua: if the external display goes away in
 * "Second screen only", the set changes and the laptop panel comes back on its own.
 * Remote Desktop outputs (RDP-N) are ignored: never turned off, mirrored or used as a target.
 *
 * Dry run: `qs -c nexus ipc call displayMode setDryRun true` - nothing is applied or saved, the
 * hyprctl commands and Lua are logged (console + $XDG_RUNTIME_DIR/nexus-displaymode-dryrun.log).
 * `ipc call displayMode plan <mode> [monitorsJson]` returns what a mode would do (no side effects),
 * with fake `hyprctl monitors all -j` output if given.
 */
Singleton {
    id: root

    readonly property string home: Quickshell.env("HOME")
    readonly property string uiFile: `${home}/.config/hypr/custom/displays-ui.lua`
    readonly property string runtimeDir: Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"
    readonly property string statusFile: `${runtimeDir}/nexus-displays-status.json`
    readonly property string dryRunLog: `${runtimeDir}/nexus-displaymode-dryrun.log`
    readonly property string settingsScript: Quickshell.shellPath("scripts/settings/open.sh")

    readonly property var modes: [
        { id: "internal", label: "Laptop screen only", icon: "laptop" },
        { id: "duplicate", label: "Duplicate", icon: "screen_share" },
        { id: "extend", label: "Extend", icon: "select_window_2" },
        { id: "external", label: "Second screen only", icon: "tv" }
    ]
    function modeLabel(id) {
        return Translation.tr(root.modes.find(m => m.id === id)?.label ?? "");
    }

    // ------------------------------------------------------------ state
    property bool dryRun: Quickshell.env("NEXUS_DISPLAYMODE_DRYRUN") === "1"
    onDryRunChanged: if (!root.dryRun && root.simulating) { root.simulating = false; root.pending = null; root.previous = null; countdownTimer.stop(); root.refresh(); }
    property bool simulating: false // dry run with fake displays (ipc simulate)
    property bool loaded: false
    property var ctx: ({ outputs: [], saved: { monitors: {}, layouts: {} }, lid: false })
    readonly property var outputs: ctx.outputs
    readonly property var physical: root.outputs.filter(o => !o.virtual)
    readonly property var externals: root.physical.filter(o => !o.internal)
    readonly property bool hasExternal: root.externals.length > 0
    readonly property bool lidClosed: ctx.lid
    readonly property string current: root.currentMode(root.ctx)
    readonly property string setKey: root.setKeyOf(root.ctx)

    // try / keep / revert
    property var previous: null      // { layout, monitors }
    property var pending: null       // { layout, monitors, mode, setKey }
    readonly property bool confirming: root.pending !== null
    readonly property string pendingMode: root.pending?.mode ?? ""
    property int countdown: 0
    readonly property int confirmSeconds: 15

    // SUPER+P panel
    property bool panelOpen: false

    signal changed()

    Component.onCompleted: root.refresh()

    // ------------------------------------------------------------ pure logic (ctx = { outputs, saved, lid })
    function isInternal(name) { return /^(eDP|LVDS|DSI)/.test(name); }
    function isVirtual(name) { return /^RDP-\d+$/.test(name) || name === "FALLBACK"; }

    // Same keys as custom/displays.lua and the Displays page: the description, or the connector
    // name when it is empty or shared by two connected monitors.
    function readOutputs(list) {
        const count = {};
        for (const m of list) if (m.description) count[m.description] = (count[m.description] ?? 0) + 1;
        const out = list.filter(m => m.name !== "FALLBACK").map(m => {
            const rot = ((m.transform ?? 0) % 2) === 1;
            const sc = m.scale > 0 ? m.scale : 1;
            return {
                name: m.name, id: m.id ?? 0,
                key: (m.description && count[m.description] === 1) ? m.description : m.name,
                internal: root.isInternal(m.name), virtual: root.isVirtual(m.name),
                enabled: !m.disabled, x: m.x ?? 0, y: m.y ?? 0,
                width: m.width ?? 0, height: m.height ?? 0, scale: sc, transform: m.transform ?? 0,
                lw: Math.round((rot ? m.height : m.width) / sc), lh: Math.round((rot ? m.width : m.height) / sc),
                refreshRate: m.refreshRate ?? 60, availableModes: m.availableModes ?? [],
                vrrCapable: m.hardwareDetails?.vrrCapable === true, vrr: m.vrr === true,
                mirrorOf: String(m.mirrorOf ?? "none")
            };
        });
        out.sort((a, b) => (a.virtual - b.virtual) || (b.internal - a.internal) || (a.id - b.id));
        return out;
    }
    function phys(c) { return c.outputs.filter(o => !o.virtual); }
    function setKeyOf(c) { return root.phys(c).map(o => o.key).sort().join("|"); }

    function currentMode(c) {
        const p = root.phys(c);
        if (p.length === 0) return "";
        if (p.some(o => o.enabled && o.mirrorOf !== "none" && o.mirrorOf !== "")) return "duplicate";
        const intOn = p.some(o => o.internal && o.enabled);
        const extOn = p.some(o => !o.internal && o.enabled);
        if (intOn && extOn) return "extend";
        if (extOn) return "external";
        if (intOn) return "internal";
        return "";
    }

    // Why a mode can't be picked right now ("" = it can)
    function disabledReason(id, c) {
        c = c ?? root.ctx;
        const p = root.phys(c);
        if (!p.some(o => o.internal)) return id === "extend" ? "" : Translation.tr("No built-in display");
        if (id === "internal") return c.lid && p.some(o => !o.internal) ? Translation.tr("Lid is closed") : "";
        if (!p.some(o => !o.internal)) return Translation.tr("Connect a display");
        if (id === "duplicate" && c.lid) return Translation.tr("Lid is closed");
        return "";
    }

    // The arrangement as it is now (port of the Displays page's layoutFromActual)
    function layoutFromActual(c) {
        const p = root.phys(c);
        const savedLay = c.saved.layouts?.[root.setKeyOf(c)] ?? {};
        const lay = { mode: "join", pos: {}, off: {}, primary: "" };
        const byId = {};
        for (const o of c.outputs) byId[String(o.id)] = o;
        const docked = o => o.internal && c.lid && !o.enabled;
        for (const o of p) {
            if (o.enabled) lay.pos[o.key] = { x: o.x, y: o.y };
            else if (docked(o)) {
                if (savedLay.pos?.[o.key]) lay.pos[o.key] = savedLay.pos[o.key];
                if (savedLay.off?.[o.key]) lay.off[o.key] = true;
            } else lay.off[o.key] = true;
        }
        const enabled = p.filter(o => o.enabled || docked(o));
        const mirrored = p.filter(o => o.enabled && o.mirrorOf !== "none" && o.mirrorOf !== "");
        if (mirrored.length > 0) {
            lay.mode = "mirror";
            lay.source = byId[mirrored[0].mirrorOf]?.key ?? p.find(o => o.internal)?.key ?? p[0]?.key;
            lay.off = {};
        } else if (p.length > 1 && enabled.length === 1 && !(c.lid && savedLay.mode !== "single")) {
            lay.mode = "single";
            lay.single = enabled[0].key;
            lay.off = {};
        }
        lay.primary = (savedLay.primary && p.some(o => o.key === savedLay.primary)) ? savedLay.primary
            : (p.find(o => o.internal)?.key ?? p[0]?.key ?? "");
        return lay;
    }

    function monitorsFromActual(c) {
        const out = {};
        for (const o of root.phys(c)) {
            const s = c.saved.monitors?.[o.key];
            if (!o.enabled && s) out[o.key] = s;
            else if (o.enabled) {
                out[o.key] = { mode: `${o.width}x${o.height}@${o.refreshRate.toFixed(2)}`,
                    scale: Math.round(o.scale * 10000) / 10000, transform: o.transform };
                if (o.vrrCapable) out[o.key].vrr = o.vrr ? 1 : 0;
                if (s?.icc) out[o.key].icc = s.icc;
            }
        }
        return out;
    }

    // Logical size a display will have when on (saved mode/scale, else its current or best mode)
    function sizeOf(o, c) {
        const s = c.saved.monitors?.[o.key] ?? {};
        let w = 0, h = 0;
        const r = /^(\d+)x(\d+)/.exec(s.mode ?? "");
        if (r) { w = Number(r[1]); h = Number(r[2]); }
        else if (o.enabled && o.width > 0) { w = o.width; h = o.height; }
        else {
            const best = (o.availableModes ?? []).map(x => /^(\d+)x(\d+)/.exec(x)).filter(Boolean)
                .map(x => ({ w: Number(x[1]), h: Number(x[2]) })).sort((a, b) => b.w * b.h - a.w * a.h)[0];
            if (best) { w = best.w; h = best.h; }
            else if (o.width > 0) { w = o.width; h = o.height; }
            else { w = 1920; h = 1080; }
        }
        const t = s.transform ?? o.transform ?? 0;
        if (t % 2 === 1) [w, h] = [h, w];
        const sc = typeof s.scale === "number" && s.scale > 0 ? s.scale : (o.scale > 0 ? o.scale : 1);
        return { w: Math.round(w / sc), h: Math.round(h / sc) };
    }

    // Positions with every display on, side by side: the saved ones when they cover every display
    // and don't overlap, otherwise the laptop at 0,0 and the others to its right, top-aligned.
    function extendPositions(c) {
        const p = root.phys(c);
        const savedPos = c.saved.layouts?.[root.setKeyOf(c)]?.pos ?? {};
        const rect = (o, pos) => Object.assign({ x: pos.x, y: pos.y }, root.sizeOf(o, c));
        const overlap = (a, b) => a.x < b.x + b.w && b.x < a.x + a.w && a.y < b.y + b.h && b.y < a.y + a.h;
        const ok = pos => p.every(o => pos[o.key]) && p.every((a, i) => p.every((b, j) => j <= i || !overlap(rect(a, pos[a.key]), rect(b, pos[b.key]))));
        if (ok(savedPos)) {
            const out = {};
            for (const o of p) out[o.key] = { x: savedPos[o.key].x, y: savedPos[o.key].y };
            return out;
        }
        // as they are now, if all are on, side by side and not mirrored
        if (p.every(o => o.enabled && o.mirrorOf === "none")) {
            const now = {};
            for (const o of p) now[o.key] = { x: o.x, y: o.y };
            if (ok(now)) return now;
        }
        const out = {};
        let x = 0;
        for (const o of p) { // internal first, then connector order
            out[o.key] = { x: x, y: 0 };
            x += root.sizeOf(o, c).w;
        }
        return out;
    }

    // Layout for custom/displays.lua NXD.apply({ layout = ... })
    function layoutFor(id, c) {
        const p = root.phys(c);
        const intKey = p.find(o => o.internal)?.key ?? "";
        const exts = p.filter(o => !o.internal);
        const savedLay = c.saved.layouts?.[root.setKeyOf(c)] ?? {};
        const pos = root.extendPositions(c);
        const savedPrimary = p.some(o => o.key === savedLay.primary) ? savedLay.primary : "";
        // the external that "Second screen only" keeps: the saved primary if external, else the first
        const mainExt = exts.find(o => o.key === savedPrimary) ?? exts[0] ?? null;
        switch (id) {
        case "internal":
            return { mode: "single", single: intKey, pos: pos, off: {}, primary: intKey };
        case "duplicate":
            return { mode: "mirror", source: intKey, pos: pos, off: {}, primary: intKey };
        case "extend":
            return { mode: "join", pos: pos, off: {}, primary: savedLay.mode === "single" || !savedPrimary ? intKey : savedPrimary };
        case "external":
            if (!mainExt) return null;
            if (exts.length === 1)
                return { mode: "single", single: mainExt.key, pos: pos, off: {}, primary: mainExt.key };
            {
                const off = {};
                off[intKey] = true;
                return { mode: "join", pos: pos, off: off, primary: mainExt.key };
            }
        }
        return null;
    }

    function applyLua(layout, monitors) {
        return `if NXD then NXD.apply({ layout = ${Lua.luaValue(layout)}, monitors = ${Lua.luaValue(monitors)} }) else error("custom/displays.lua is not loaded") end`;
    }
    function stateFileContent(st) {
        return "-- Generated by NexusOS Settings → Displays. Changes made by hand are overwritten; use the Settings app.\n"
            + "-- Loaded by custom/displays.lua. Displays are keyed by description (make model serial).\n"
            + `-- @state ${JSON.stringify(st)}\n\n`
            + `if NXD then\n    NXD.state = ${Lua.luaValue(st, "    ")}\nend\n`;
    }
    function mergedState(saved, setKey, p) {
        const st = JSON.parse(JSON.stringify(saved ?? {}));
        st.monitors = Object.assign({}, st.monitors ?? {}, p.monitors);
        st.layouts = st.layouts ?? {};
        st.layouts[setKey] = p.layout;
        return st;
    }

    // Everything a mode would do, without doing it
    function plan(id, c) {
        c = c ?? root.ctx;
        const reason = root.disabledReason(id, c);
        const cur = root.currentMode(c);
        const res = { mode: id, current: cur, setKey: root.setKeyOf(c), disabled: reason };
        if (reason) return res;
        const layout = root.layoutFor(id, c);
        const monitors = root.monitorsFromActual(c);
        res.layout = layout;
        res.applyCmd = ["hyprctl", "eval", root.applyLua(layout, monitors)];
        res.revertCmd = ["hyprctl", "eval", root.applyLua(root.layoutFromActual(c), monitors)];
        res.keepFile = root.uiFile;
        res.keepState = root.mergedState(c.saved, res.setKey, { layout: layout, monitors: monitors });
        res.keepCmd = ["hyprctl", "eval", `dofile("${root.uiFile}") if NXD then NXD.apply() end`];
        return res;
    }

    // ------------------------------------------------------------ reading
    Request {
        id: readProc
        command: ["bash", "-c",
            `hyprctl eval 'if NXD then NXD.status("${root.statusFile}") end' >/dev/null 2>&1
             printf '{"monitors":'; hyprctl monitors all -j
             s=$(jq -c . "${root.statusFile}" 2>/dev/null); printf ',"status":%s' "\${s:-null}" # empty or half written: the displays are still read
             printf ',"saved":'; "$HOME/.local/bin/nexus-lua-state" read "${root.uiFile}"
             printf '}'`]
        onAnswered: text => {
            try {
                const d = JSON.parse(text);
                const s = d.saved ?? {};
                const c = { outputs: root.readOutputs(d.monitors ?? []),
                    saved: { monitors: s.monitors ?? {}, layouts: s.layouts ?? {} },
                    lid: d.status?.lid_closed === true };
                root.ctx = c;
                root.loaded = true;
                // the connected set changed during the countdown: displays.lua already applied
                // the saved layout for the new set, so there is nothing left to keep or revert
                if (root.pending && root.pending.setKey !== root.setKeyOf(c)) {
                    root.log("connected displays changed during the countdown: dropped");
                    root.pending = null;
                    root.previous = null;
                    countdownTimer.stop(); // at its end it would also drop a change that waits
                }
                root.changed();
            } catch (e) {
                console.warn("[DisplayMode] could not read displays:", e);
            }
            root.settled();
        }
    }
    function refresh() {
        if (root.simulating) return;
        root.fresh = !stepProc.running && root.steps.length === 0 && !keepReadProc.p;
        readProc.ask();
    }
    Timer { id: refreshTimer; interval: 700; onTriggered: root.refresh() }
    Timer { id: hotplugTimer; interval: 1200; onTriggered: root.refresh() } // after displays.lua placed it
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (["monitoradded", "monitoraddedv2", "monitorremoved", "monitorremovedv2"].includes(event.name))
                hotplugTimer.restart();
        }
    }

    // ------------------------------------------------------------ doing
    function log(msg) {
        console.info(`[DisplayMode]${root.dryRun ? " DRY-RUN" : ""} ${msg}`);
    }
    function run(cmd, what) { // dry run only
        root.log(`${what}: ${JSON.stringify(cmd)}`);
        Quickshell.execDetached(["bash", "-c", 'printf "%s %s\\n%s\\n\\n" "$(date +%T)" "$1" "$2" >> "$3"',
            "nexus-displaymode", what, cmd.join(" "), root.dryRunLog]);
    }

    // One command at a time, in the order of the clicks: hyprctl may take a second, and the way back must run after the
    // try it takes back. flock keeps the same order towards commands that outlive this service.
    readonly property string lockFile: `${Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"}/nexus-displays.lock`
    property var steps: []
    function step(cmd, done) {
        root.steps.push({ cmd: ["flock", root.lockFile].concat(cmd), done: done });
        root.nextStep();
    }
    function nextStep() {
        if (stepProc.running || root.steps.length === 0) return;
        const s = root.steps.shift();
        stepProc.done = s.done;
        stepProc.command = s.cmd;
        stepProc.running = true;
    }
    Process {
        id: stepProc
        property var done: null
        onExited: code => stepProc.done(code)
        onRunningChanged: if (!stepProc.running) root.nextStep()
    }
    // Between a way back (or a save) and the next look at the displays nobody knows what a new change starts from.
    // A change made meanwhile waits, the newest one only.
    property bool settling: false
    property bool fresh: false // the answer on its way was asked for after the last step
    property var waiting: null
    function later(change) {
        if (!root.settling) return false;
        root.waiting = change;
        return true;
    }
    function settled() {
        if (!root.settling || !root.fresh) return;
        root.settling = false;
        const w = root.waiting;
        root.waiting = null;
        if (w) w();
    }
    property bool trying: false    // the try has not come back yet
    property bool keepAfter: false // "Keep" was pressed meanwhile: it is saved once it is known to work

    // Try a mode: applied now, reverted after 15 s unless kept
    function select(id) {
        if (!root.loaded || root.pending) return false;
        if (root.later(() => root.select(id))) return true;
        if (root.disabledReason(id)) return false;
        if (id === root.current) return false;
        const layout = root.layoutFor(id, root.ctx);
        if (!layout) return false;
        const mons = root.monitorsFromActual(root.ctx);
        root.previous = { layout: root.layoutFromActual(root.ctx), monitors: mons };
        root.pending = { layout: layout, monitors: mons, mode: id, setKey: root.setKey };
        root.log(`try ${id}`);
        if (root.dryRun) root.run(["hyprctl", "eval", root.applyLua(layout, mons)], `apply ${id}`);
        else {
            root.trying = true;
            root.keepAfter = false;
            root.step(["hyprctl", "eval", root.applyLua(layout, mons)], root.tryDone);
        }
        root.countdown = root.confirmSeconds;
        countdownTimer.restart();
        refreshTimer.restart();
        return true;
    }
    // refused: nothing changed, so there is nothing to keep and no countdown to wait for
    function tryDone(code) {
        root.trying = false;
        if (!root.pending) return; // taken back meanwhile
        if (code === 0) {
            refreshTimer.restart();
            if (root.keepAfter) root.keep();
            return;
        }
        root.settling = true;
        countdownTimer.stop();
        root.pending = null;
        root.previous = null;
        refreshTimer.restart();
        Act.say(Translation.tr("The displays were not changed"), Translation.tr("The window manager refused these settings."));
    }
    function keep() {
        if (!root.pending) return;
        if (root.trying) { root.keepAfter = true; return; }
        root.settling = !root.dryRun;
        countdownTimer.stop();
        keepReadProc.p = root.pending;
        root.pending = null;
        root.previous = null;
        keepReadProc.running = true;
    }
    function revert() {
        countdownTimer.stop();
        root.waiting = null;
        if (root.pending && root.previous) {
            const back = ["hyprctl", "eval", root.applyLua(root.previous.layout, root.previous.monitors)];
            if (root.dryRun) root.run(back, "revert");
            else {
                root.settling = true;
                root.step(back, code => {
                    refreshTimer.restart();
                    if (code !== 0) Act.say(Translation.tr("The display settings from before did not come back"), Translation.tr("The window manager refused them."));
                });
            }
        }
        root.pending = null;
        root.previous = null;
        refreshTimer.restart();
    }

    Timer {
        id: countdownTimer
        interval: 1000
        repeat: true
        onTriggered: {
            root.countdown -= 1;
            if (root.countdown <= 0) root.revert();
        }
    }

    // Keep: re-read the saved state (the Displays page may have saved since), merge, write, reload
    Process {
        id: keepReadProc
        property var p: null
        command: [`${root.home}/.local/bin/nexus-lua-state`, "read", root.uiFile]
        stdout: StdioCollector {
            onStreamFinished: {
                let saved = null;
                try { saved = JSON.parse(text); } catch (e) { saved = null; }
                const p = keepReadProc.p;
                if (!p) return;
                keepReadProc.p = null;
                const primaryBefore = (saved ?? root.ctx.saved).layouts?.[p.setKey]?.primary;
                const st = root.mergedState(saved ?? root.ctx.saved, p.setKey, p);
                const content = root.stateFileContent(st);
                const cmd = ["bash", "-c",
                    `printf '%s' "$1" | "$HOME/.local/bin/nexus-lua-state" write "$2" && hyprctl eval 'dofile("'"$2"'") if NXD then NXD.apply() end' >/dev/null`,
                    "nexus-displays", content, root.uiFile];
                if (root.dryRun) {
                    root.log(`keep ${p.mode}: would write ${root.uiFile}:\n${content}`);
                    root.run(["hyprctl", "eval", `dofile("${root.uiFile}") if NXD then NXD.apply() end`], `keep ${p.mode} (write ${root.uiFile}, then)`);
                } else {
                    root.ctx = Object.assign({}, root.ctx, { saved: st });
                    root.step(cmd, code => {
                        refreshTimer.restart();
                        if (code !== 0) Act.say(Translation.tr("The display settings were not saved"), Translation.tr("They are lost at the next start. Is the disk full?"));
                    });
                    // a new primary display: notifications pop up there (same as the Displays page). Otherwise the user's choice stays
                    const prim = root.physical.find(o => o.key === p.layout.primary);
                    if (prim && root.physical.length > 1 && p.layout.primary !== primaryBefore) {
                        Config.options.notifications.monitor.enable = true;
                        Config.options.notifications.monitor.name = prim.name;
                    }
                }
                root.log(`kept ${p.mode}`);
                refreshTimer.restart();
            }
        }
    }

    // ------------------------------------------------------------ panel
    function openPanel() {
        root.refresh();
        root.panelOpen = true;
    }
    function closePanel() {
        root.panelOpen = false;
    }
    function openSettings() {
        root.panelOpen = false;
        Quickshell.execDetached([root.settingsScript, "displays"]);
    }

    FileView { id: testFile; blockLoading: true; printErrors: false }
    function readTestFile(path) {
        testFile.path = "";
        testFile.path = path;
        return JSON.parse(testFile.text());
    }
    function planFiles(mode, monitorsFile, savedFile, lid) {
        try {
            const real = !monitorsFile || monitorsFile === "-";
            const s = (savedFile && savedFile !== "-") ? root.readTestFile(savedFile) : (real ? root.ctx.saved : {});
            const c = {
                outputs: real ? root.ctx.outputs : root.readOutputs(root.readTestFile(monitorsFile)),
                saved: { monitors: s.monitors ?? {}, layouts: s.layouts ?? {} },
                lid: lid === "closed" ? true : lid === "open" ? false : (real ? root.ctx.lid : false)
            };
            return JSON.stringify(root.plan(mode, c), null, 2);
        } catch (e) {
            return `error: ${e}`;
        }
    }

    IpcHandler {
        target: "displayMode"
        function open(): void { root.openPanel(); }
        function close(): void { root.closePanel(); }
        function toggle(): void { if (root.panelOpen) root.closePanel(); else root.openPanel(); }
        function current(): string { return root.current; }
        function state(): string {
            return JSON.stringify({ current: root.current, setKey: root.setKey, lid: root.lidClosed, dryRun: root.dryRun,
                confirming: root.confirming, pendingMode: root.pendingMode, countdown: root.countdown,
                outputs: root.outputs.map(o => ({ name: o.name, key: o.key, enabled: o.enabled, virtual: o.virtual, mirrorOf: o.mirrorOf })),
                reasons: root.modes.map(m => `${m.id}: ${root.disabledReason(m.id) || "ok"}`) });
        }
        function setDryRun(on: bool): bool { root.dryRun = on; return root.dryRun; }
        // What a mode would do, nothing is applied. monitorsFile: optional path to a fake
        // `hyprctl monitors all -j`; savedFile: optional path to a fake saved state (the @state JSON)
        // ("-" = live). lid: "closed" / "open" to pretend, anything else ("live") = as it is.
        function plan(mode: string, monitorsFile: string, savedFile: string): string {
            return root.planFiles(mode, monitorsFile, savedFile, "");
        }
        function planLid(mode: string, monitorsFile: string, savedFile: string, lid: string): string {
            return root.planFiles(mode, monitorsFile, savedFile, lid);
        }
        function select(mode: string): bool { return root.select(mode); }
        // Dry run only: pretend these displays are connected (path to fake `hyprctl monitors all -j`,
        // "-" = back to the real ones). The panel and Settings then show the fake set.
        function simulate(monitorsFile: string): string {
            if (monitorsFile === "-") { root.simulating = false; root.refresh(); return "real displays"; }
            if (!root.dryRun) return "refused: setDryRun true first";
            try {
                root.ctx = { outputs: root.readOutputs(root.readTestFile(monitorsFile)), saved: root.ctx.saved, lid: false };
                root.simulating = true;
                return `simulating ${root.setKey}, current ${root.current}`;
            } catch (e) {
                return `error: ${e}`;
            }
        }
        function keep(): void { root.keep(); }
        function revert(): void { root.revert(); }
        function refresh(): void { root.refresh(); }
    }
}
