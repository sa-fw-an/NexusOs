pragma Singleton
pragma ComponentBehavior: Bound

import "../modules/common/hypr/Lua.js" as Lua
import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.store
import qs.modules.common.act

/**
 * Backend for the Settings app's input pages (mouse, touchpad, keyboard, gestures, shortcuts).
 * Everything the user changes is kept in ONE generated file, ~/.config/hypr/custom/settings-ui.lua,
 * which Hyprland loads last at startup (from custom/keybinds.lua). Each change rewrites that file
 * atomically and re-runs it in the live compositor with `hyprctl eval`, so it applies immediately.
 * The file carries its own state as JSON on the `-- @state` line; runtime helpers live in
 * custom/settings-ui-lib.lua (global NX table).
 */
Singleton {
    id: root

    readonly property string home: Quickshell.env("HOME")
    readonly property string filePath: `${home}/.config/hypr/custom/settings-ui.lua`
    readonly property string runtimeDir: Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"
    readonly property string exportPath: `${runtimeDir}/nexus-settings-live.json`
    readonly property string bindsPath: `${runtimeDir}/nexus-settings-binds.json`

    // Options read back from Hyprland so the pages show real current values
    readonly property list<string> liveKeys: [
        "input.sensitivity", "input.accel_profile", "input.natural_scroll", "input.scroll_factor",
        "input.left_handed", "input.scroll_method",
        "input.touchpad.natural_scroll", "input.touchpad.scroll_factor", "input.touchpad.tap_to_click",
        "input.touchpad.tap_and_drag", "input.touchpad.clickfinger_behavior", "input.touchpad.disable_while_typing",
        "input.touchpad.middle_button_emulation", "input.touchpad.drag_lock",
        "input.touchdevice.enabled",
        "input.kb_layout", "input.kb_variant", "input.kb_options", "input.repeat_delay", "input.repeat_rate",
        "input.numlock_by_default",
        "input.touchpad.drag_3fg",
        "input.follow_mouse", "general.resize_on_border", "binds.workspace_back_and_forth",
        "misc.animate_manual_resizes", "animations.enabled", "cursor.hide_on_key_press",
        "decoration.dim_inactive", "cursor.inactive_timeout", "cursor.zoom_factor"
    ]

    // only keys whose first segment is a real Hyprland config section are ever written to
    // settings-ui.lua or sent to `hyprctl eval`. Shell options (nightServer.*, livingGrade.*, ...) once
    // leaked in through set() and made Hyprland report "unknown config key" at startup.
    readonly property list<string> hyprSections: ["general", "decoration", "input", "misc", "gestures",
        "animations", "cursor", "xwayland", "render", "plugin", "binds", "dwindle", "master", "group",
        "ecosystem", "debug", "device"]
    function isHyprKey(key) {
        const k = String(key ?? "");
        const head = k.split(".")[0];
        return k.indexOf(".") > 0 && root.hyprSections.indexOf(head) >= 0;
    }
    // Returns a copy of `options` without non-Hyprland keys (each one is rejected with a warning).
    function hyprOnly(options, where) {
        const out = {};
        for (const k of Object.keys(options ?? {})) {
            if (root.isHyprKey(k)) out[k] = options[k];
            else console.warn(`[HyprSettings] rejected non-Hyprland key "${k}" (${where}); not written`);
        }
        return out;
    }

    property bool ready: false
    property var state: ({})          // what the user set through the app (persisted)
    property var live: ({ options: {}, devices: [] })
    property var bindDump: ({ binds: [], gestures: [] })
    property bool bindsLoaded: false
    property int modalCount: 0        // open dialogs in the Settings window (they own Escape)
    readonly property bool modalOpen: modalCount > 0

    signal navigateRequested(string pageName)
    property string pendingShortcutQuery: ""
    function requestShortcutChange(query) {
        root.pendingShortcutQuery = query;
    }
    function navigateTo(pageName) {
        root.navigateRequested(pageName);
    }

    // ------------------------------------------------------------------ devices
    readonly property var devices: live.devices ?? []
    readonly property var padName: /touchpad|trackpad|glidepoint|bcm5974/i // the last two: ALPS and older MacBooks
    readonly property string touchpadName: devices.find(d => d.type === "pointer" && root.padName.test(d.name))?.name ?? ""
    readonly property bool hasTouchpad: touchpadName.length > 0
    // External mice: pointers that are not part of the built-in touchpad
    readonly property var externalMice: {
        const tp = touchpadName.replace(/-(touchpad|trackpad|glidepoint)$/i, "");
        return devices.filter(d => d.type === "pointer" && !root.padName.test(d.name)
            && !(tp.length > 0 && d.name.startsWith(tp)));
    }
    readonly property bool hasMouse: externalMice.length > 0
    readonly property bool hasTouchscreen: devices.some(d => d.type === "touch")

    // ------------------------------------------------------------------ values
    function value(key, fallback) {
        const s = root.state.options ?? {};
        if (s[key] !== undefined) return s[key];
        const l = root.live.options ?? {};
        if (l[key] !== undefined && l[key] !== null) return l[key];
        return fallback;
    }

    function set(key, val) {
        if (!root.isHyprKey(key)) { root.hyprOnly({ [key]: val }, "set"); return; }
        const s = Object.assign({}, root.state);
        s.options = Object.assign({}, s.options ?? {});
        s.options[key] = val;
        root.state = s;
        root.scheduleWrite();
    }

    // Apply an option now without saving it (Accessibility → Zoom: like SUPER+Plus/Minus, it does not
    // survive a restart).
    function setLive(key, val) {
        if (!root.isHyprKey(key)) { root.hyprOnly({ [key]: val }, "setLive"); return; }
        const l = Object.assign({}, root.live);
        l.options = Object.assign({}, l.options ?? {});
        l.options[key] = val;
        root.live = l;
        liveProc.waiting = Object.assign({}, liveProc.waiting, { [key]: val });
        liveProc.next();
    }
    Process { // one after the other: a slider sends many, and side by side an older value could arrive last
        id: liveProc
        property var waiting: ({})
        function next() {
            if (liveProc.running || Object.keys(liveProc.waiting).length === 0) return;
            liveProc.command = ["timeout", "5", "hyprctl", "eval", `hl.config(${root.luaValue(root.nest(liveProc.waiting))})`];
            liveProc.waiting = ({});
            liveProc.running = true;
        }
        onRunningChanged: if (!liveProc.running) liveProc.next()
    }

    function setMany(entries) {
        const s = Object.assign({}, root.state);
        s.options = Object.assign({}, s.options ?? {}, root.hyprOnly(entries, "setMany"));
        root.state = s;
        root.scheduleWrite();
    }

    // Per-device touchpad settings (speed and acceleration are separate from external mice)
    function touchpadValue(key, fallback) {
        const t = root.state.touchpad ?? {};
        if (t[key] !== undefined) return t[key];
        if (key === "natural_scroll") return root.value("input.touchpad.natural_scroll", fallback);
        if (key === "sensitivity") return root.value("input.sensitivity", fallback);
        if (key === "accel_profile") return root.value("input.accel_profile", fallback);
        return fallback;
    }

    function setTouchpad(key, val) {
        const s = Object.assign({}, root.state);
        s.touchpad = Object.assign({}, s.touchpad ?? {});
        s.touchpad[key] = val;
        root.state = s;
        root.scheduleWrite();
    }

    // How finger speed becomes pointer speed, against the plateau of libinput's own "adaptive" profile at the same slider value:
    // 0.65 up to 8 mm/s, so the pointer stops where the finger stops, 1 from 40 to 70 mm/s, then rising up to 110 mm/s, so swipes
    // stay long. The slope between 8 and 40 is gentle because a steep one makes the pointer uneven.
    // The points are in the touchpad's own units, so without its resolution "adaptive" stays.
    property real touchpadRes: 0 // units per mm
    function touchpadCurve(speed) {
        const base = 1000 / 25.4 * 0.2968 * 0.9; // px per mm of libinput's touchpad filter at speed 0
        const pointer = v => base * (Math.pow(speed + 1, 2.38) * 0.95 + 0.05) * Math.max(0.65 + 0.35 * Math.min(Math.max(v - 8, 0) / 32, 1), Math.min(v, 110) / 70);
        const scroll = v => base * Math.min(Math.max(v, 75), 225) / 75; // the shape ChromeOS uses for touchpads: a quick flick goes up to 3 times as far
        const points = ratio => `${(8 * root.touchpadRes / 1000).toFixed(4)} `
            + Array.from({ length: 33 }, (_, i) => (ratio(i * 8) * i * 8 / 1000).toFixed(4)).join(" ");
        return { accel_profile: `custom ${points(pointer)}`, scroll_points: points(scroll) };
    }
    onTouchpadNameChanged: {
        resProc.running = touchpadName.length > 0;
        Qt.callLater(root.addCurve); // a saved resolution does not change any more
    }
    onTouchpadResChanged: {
        if (ready && touchpadRes > 0 && state.touchpadRes !== touchpadRes) state = Object.assign({}, state, { touchpadRes: touchpadRes });
        Qt.callLater(root.addCurve);
    }
    onReadyChanged: Qt.callLater(root.addCurve)
    function load() {} // shell.qml: being loaded is enough to write a missing curve
    function addCurve() {
        if (!root.ready || !(root.touchpadRes > 0) || root.touchpadName.length === 0 || root.touchpadValue("accel_profile", "") === "flat") return;
        const curve = root.touchpadCurve(Number(root.touchpadValue("sensitivity", 0)) || 0), now = stateFile.text();
        if (!now.includes("-- @touchpad-curve 2") || !now.includes(curve.accel_profile) || !now.includes(curve.scroll_points)) root.scheduleWrite();
    }
    Process {
        id: resProc
        command: ["python3", "-Ic", `
import fcntl, glob, struct, sys
for p in glob.glob("/run/udev/data/c13:*"): # packages/71-nexusos-touchpad.rules, readable by everybody
    for line in open(p):
        if line.startswith("E:NEXUS_TOUCHPAD_RES="):
            print(line.split("=")[1].strip())
            sys.exit()
for p in glob.glob("/sys/class/input/event*/device/name"):
    if open(p).read().strip().lower().replace(" ", "-") == sys.argv[1]:
        with open("/dev/input/" + p.split("/")[4], "rb") as f:
            x, y = (struct.unpack("6i", fcntl.ioctl(f, 0x80184540 + axis, bytes(24)))[5] for axis in (0, 1))
        print(x if x > 0 and abs(x - y) <= x / 10 else 0)
        break
`, root.touchpadName]
        stdout: StdioCollector { onStreamFinished: { const res = Number(text.trim()); if (res > 0) root.touchpadRes = res; } } // unread: the saved one stays
    }

    // Touchpad gestures (custom/gestures.lua, NXG.apply). slots: "[super+]<fingers>:<left|right|up|down|in|out|any>"
    // -> action id; cmds: the same key -> the user's own command. Must match NXG.DEFAULTS.
    readonly property var gestureDefaults: ({
        slots: {
            "3:left": "desktop", "3:right": "desktop", "3:up": "mission", "3:down": "appwindows",
            "4:left": "desktop", "4:right": "desktop", "4:up": "mission", "4:down": "showdesktop",
            "4:in": "apps", "4:out": "showdesktop"
        },
        cmds: {}, ends: "new", distance: 450, flick: 0.5, invert: true, follow: true
    })
    readonly property var gestures: root.fullGestures(root.state)
    function fullGestures(st) {
        const g = st.gestures;
        const out = Object.assign({}, root.gestureDefaults);
        // saved by the earlier page: options of their own and two lists of finger counts
        const o = st.options ?? {};
        out.distance = o["gestures.workspace_swipe_distance"] ?? out.distance;
        out.invert = o["gestures.workspace_swipe_invert"] ?? out.invert;
        if (g?.slots) return Object.assign(out, g);
        if (g) {
            const slots = Object.assign({}, out.slots);
            for (const f of [3, 4]) {
                slots[`${f}:left`] = slots[`${f}:right`] = (g.swipe ?? []).includes(f) ? "desktop" : "none";
                slots[`${f}:up`] = slots[`${f}:down`] = (g.mission ?? []).includes(f) ? "mission" : "none";
            }
            out.slots = slots;
        }
        return out;
    }
    function setGestures(changes) {
        const s = Object.assign({}, root.state);
        s.gestures = Object.assign(root.fullGestures(s), changes);
        s.options = Object.assign({}, s.options ?? {});
        delete s.options["gestures.workspace_swipe_distance"];
        delete s.options["gestures.workspace_swipe_invert"];
        root.state = s;
        root.scheduleWrite();
    }
    // nothing of the user's own any more: the defaults of custom/gestures.lua
    function resetGestures() { root.setGestures(root.gestureDefaults); }
    // "Try it here": Hyprland says what it recognised (custom event nxg:<slot>|<0 or 1>) instead of doing it
    function tryGestures(on) {
        Quickshell.execDetached(["hyprctl", "eval", `if not NXG then pcall(dofile, "${root.home}/.config/hypr/custom/gestures.lua") end if NXG then NXG.now = NXG.now or NXG.DEFAULTS NXG.try(${on}) end`]);
    }

    // Monitors: { "eDP-1": { mode: "1920x1080@60.05", scale: 1.25, transform: 0 } }
    function setMonitor(name, spec) {
        const st = Object.assign({}, root.state);
        st.monitors = Object.assign({}, st.monitors ?? {});
        if (spec) st.monitors[name] = spec;
        else delete st.monitors[name];
        root.state = st;
        root.scheduleWrite();
    }
    function monitorLua(name, spec) {
        return `hl.monitor(${root.luaValue({ output: name, mode: spec.mode, position: spec.position ?? "auto", scale: spec.scale, transform: spec.transform ?? 0 })})`;
    }

    // Hot corner: { corner: "top-left" | ... | "", action: "mission" | "spotlight" | "notifications" }
    readonly property var hotCorner: root.state.hotCorner ?? { corner: "", action: "mission" }
    function setHotCorner(corner, action) {
        const st = Object.assign({}, root.state);
        st.hotCorner = { corner: corner, action: action };
        root.state = st;
        root.scheduleWrite();
    }

    // Startup apps: [{ name, cmd, enabled }] run once when Hyprland starts
    readonly property var startup: Array.isArray(root.state.startup) ? root.state.startup : []
    function setStartup(list) {
        const st = Object.assign({}, root.state);
        st.startup = list;
        root.state = st;
        root.scheduleWrite();
    }

    // Shortcut overrides: [{op:"move",from,to} | {op:"disable",key} | {op:"add",key,cmd,name}]
    readonly property var bindOverrides: Array.isArray(root.state.binds) ? root.state.binds : []

    function setBindOverrides(list) {
        const s = Object.assign({}, root.state);
        s.binds = list;
        root.state = s;
        root.scheduleWrite();
    }

    // Cursor theme + size (Settings → Accessibility): applied now and again at every Hyprland start
    // (after hyprland/execs.lua's default `hyprctl setcursor ... 24`)
    function setCursor(theme, size) {
        const st = Object.assign({}, root.state);
        st.cursor = { theme: theme, size: size };
        root.state = st;
        root.scheduleWrite();
        Quickshell.execDetached(["hyprctl", "setcursor", theme, `${size}`]);
        // apps started from now on (XWayland / Qt read the environment)
        Quickshell.execDetached(["hyprctl", "eval", `hl.env("XCURSOR_THEME", ${root.luaValue(theme)}) hl.env("XCURSOR_SIZE", "${size}") hl.env("HYPRCURSOR_SIZE", "${size}")`]);
        // Apps started by D-Bus / systemd (Files, portals, the file chooser) take the session environment,
        // and GTK reads settings.ini: update both.
        Quickshell.execDetached(["sh", "-c", 'dbus-update-activation-environment --systemd "XCURSOR_THEME=$1" "XCURSOR_SIZE=$2" "HYPRCURSOR_SIZE=$2"; t=$(printf %s "$1" | sed "s/[\\\\&|]/\\\\\\\\&/g"); for f in "$HOME"/.config/gtk-3.0/settings.ini "$HOME"/.config/gtk-4.0/settings.ini; do [ -f "$f" ] && sed -i -e "s|^gtk-cursor-theme-size=.*|gtk-cursor-theme-size=$2|" -e "s|^gtk-cursor-theme-name=.*|gtk-cursor-theme-name=$t|" "$f"; done', "sh", theme, `${size}`]);
    }

    // the shell command that starts an app; an id may hold spaces (Wine: "wine-Programs-Foo Bar")
    function launchCommand(id) {
        return /^[\w.@:+-]+$/.test(id) ? `gtk-launch ${id}` : `gtk-launch '${StringUtils.shellSingleQuoteEscape(id)}'`;
    }

    function setCapture(on) {
        Quickshell.execDetached(["hyprctl", "eval", `if NX then NX.capture(${on ? "true" : "false"}) end`]);
    }

    function refreshBinds() {
        dumpProc.running = false;
        dumpProc.running = true;
    }

    // ------------------------------------------------------------------ idle (hypridle.conf)
    // Screen lock, screen blank and suspend timeouts in seconds (0 = never). Settings owns hypridle.conf;
    // the original is kept as hypridle.conf.orig the first time it's rewritten.
    readonly property string idlePath: `${home}/.config/hypr/hypridle.conf`
    property var idle: ({ lock: 300, blank: 600, suspend: 0, lockOnSuspend: true })
    property bool idleLoaded: false

    FileView {
        id: idleFile
        path: root.idlePath
        blockLoading: true // setIdle writes every time from these, so they are read before the first change
        watchChanges: true // and again when somebody else changed them; after our own writes below
        onFileChanged: if (!idleWriteProc.running) reload()
        // hypridle does not run without its file, so nothing locks: the page must not say "after 5 minutes"
        onLoadFailed: error => { if (error === FileViewError.FileNotFound) root.idle = { lock: 0, blank: 0, suspend: 0, lockOnSuspend: false }; }
        onLoaded: {
            const t = idleFile.text().replace(/^\s*#.*$/gm, ""); // a listener that is switched off with # is off
            const out = { lock: 0, blank: 0, suspend: 0, lockOnSuspend: /before_sleep_cmd\s*=\s*(loginctl lock-session|\S*nexus-lock\b)/.test(t) };
            const re = /listener\s*\{([^}]*)\}/g;
            let m;
            while ((m = re.exec(t)) !== null) {
                const body = m[1];
                const to = Number((body.match(/timeout\s*=\s*(\d+)/) ?? [])[1] ?? 0);
                const cmd = (body.match(/on-timeout\s*=\s*(.*)/) ?? [])[1] ?? "";
                if (cmd.includes("lock-session")) out.lock = to;
                else if (cmd.includes("dpms")) out.blank = to;
                else if (cmd.includes("suspend")) out.suspend = to;
            }
            root.idle = out;
            root.idleLoaded = true;
        }
    }

    function setIdle(key, val) {
        idleFile.text();
        const i = Object.assign({}, root.idle);
        i[key] = val;
        root.idle = i;
        const listener = (timeout, onTimeout, onResume) => timeout > 0
            ? `listener {\n    timeout = ${timeout}\n    on-timeout = ${onTimeout}\n${onResume ? `    on-resume = ${onResume}\n` : ""}}\n\n` : "";
        // nexus-lock asks the shell for the lock screen and brings up a stand-in when the shell is not able to
        const conf = "# Managed by NexusOS Settings (Power, Privacy & Security). Edits here are overwritten.\n"
            + "$lock_cmd = ~/.local/bin/nexus-lock || qs -c nexus ipc call lock activate || pidof hyprlock || hyprlock\n"
            + "$suspend_cmd = systemctl suspend || loginctl suspend\n\n"
            + "general {\n    lock_cmd = $lock_cmd\n"
            + (i.lockOnSuspend ? "    before_sleep_cmd = ~/.local/bin/nexus-lock --cover || loginctl lock-session\n" : "")
            + "    after_sleep_cmd = hyprctl dispatch 'hl.dsp.global(\"quickshell:lockFocus\")'\n    inhibit_sleep = 3\n}\n\n"
            + listener(i.lock, "loginctl lock-session")
            // on-resume: nexus-idle-wake turns on every screen except the panel behind a closed lid
            + listener(i.blank, "hyprctl dispatch 'hl.dsp.dpms({ action = \"disable\" })'", `${root.home}/.local/bin/nexus-idle-wake`)
            + listener(i.suspend, "$suspend_cmd");
        root.idleConf = conf;
        root.writeIdle();
    }
    // one at a time: starting the next one over a running one could end it between "stop hypridle" and "start it again"
    property string idleConf: ""
    function writeIdle() {
        if (idleWriteProc.running || root.idleConf === "") return;
        idleWriteProc.command = ["bash", "-c",
            `{ [ ! -e "$2" ] || [ -e "$2.orig" ] || cp "$2" "$2.orig"; } && printf '%s' "$1" | "$HOME/.local/bin/nexus-atomic-write" "$2" && { pkill -x hypridle; setsid -f hypridle >/dev/null 2>&1; sleep 0.5; pidof -q hypridle; }`,
            "nexus-settings", root.idleConf, root.idlePath];
        root.idleConf = "";
        idleWriteProc.running = true;
    }

    Process {
        id: idleWriteProc
        onExited: code => {
            if (code !== 0) Act.say(Translation.tr("The screen lock times are not in use"), Translation.tr("They couldn't be saved, or hypridle didn't start. The screen will not lock by itself."));
            root.writeIdle();
            if (!idleWriteProc.running) idleFile.reload();
        }
    }

    // ------------------------------------------------------------------ Lua generation
    function luaValue(v, indent) { return Lua.luaValue(v, indent); }

    function nest(flat) {
        const out = {};
        for (const key of Object.keys(flat)) {
            const path = key.split(".");
            let cur = out;
            for (let i = 0; i < path.length - 1; i++) {
                cur[path[i]] = cur[path[i]] ?? {};
                cur = cur[path[i]];
            }
            cur[path[path.length - 1]] = flat[key];
        }
        return out;
    }

    function generate() {
        const s = root.state;
        let lua = "-- Generated by NexusOS Settings. Changes made by hand are overwritten; use the Settings app.\n";
        lua += `-- @state ${JSON.stringify(s)}\n`;
        lua += root.touchpadRes > 0 ? "-- @touchpad-curve 2\n\n" : "\n"; // shell.qml looks for it at login
        const options = root.hyprOnly(s.options, "generate");
        const zoom = options["cursor.zoom_factor"] ?? 1;
        delete options["cursor.zoom_factor"]; // at login only: this file runs again on every change, and Super+Minus may have zoomed out since
        if (Object.keys(options).length > 0) {
            lua += `hl.config(${root.luaValue(root.nest(options))})\n`;
        }
        for (const name of Object.keys(s.monitors ?? {})) {
            lua += root.monitorLua(name, s.monitors[name]) + "\n";
        }
        const tp = s.touchpad ?? {};
        if ((Object.keys(tp).length > 0 || root.touchpadRes > 0) && root.touchpadName.length > 0) {
            // keep the touchpad's own natural-scroll setting (custom/general.lua sets one per device)
            const spec = Object.assign({ name: root.touchpadName, natural_scroll: root.value("input.touchpad.natural_scroll", true) }, tp);
            if (root.touchpadRes > 0 && (root.touchpadValue("accel_profile", "") || "adaptive") === "adaptive")
                Object.assign(spec, root.touchpadCurve(Number(root.touchpadValue("sensitivity", 0)) || 0));
            lua += `hl.device(${root.luaValue(spec)})\n`;
        }
        const starts = root.startup.filter(a => a.enabled && a.cmd);
        const cur = s.cursor;
        if (cur?.theme) {
            const sz = `${Number(cur.size) || 24}`;
            lua += `hl.env("XCURSOR_THEME", ${root.luaValue(cur.theme)})\nhl.env("XCURSOR_SIZE", "${sz}")\nhl.env("HYPRCURSOR_SIZE", "${sz}")\n`;
        }
        if (starts.length > 0 || cur?.theme || zoom > 1) {
            lua += "\n-- At login\nhl.on(\"hyprland.start\", function()\n";
            if (zoom > 1) lua += `    hl.config(${root.luaValue(root.nest({ "cursor.zoom_factor": zoom }))})\n`;
            if (cur?.theme) lua += `    hl.exec_cmd(${root.luaValue(`hyprctl setcursor '${StringUtils.shellSingleQuoteEscape(cur.theme)}' ${Number(cur.size) || 24}`)})\n`;
            for (const a of starts) lua += `    hl.exec_cmd(${root.luaValue(a.cmd)})\n`;
            lua += "end)\n";
        }
        lua += "\nif NX then\n";
        if (s.gestures || Object.keys(s.options ?? {}).some(k => k.startsWith("gestures.workspace_swipe_"))) {
            // a session that started before custom/gestures.lua existed loads it now
            lua += `    if not NXG then pcall(dofile, (HOME or os.getenv("HOME")) .. "/.config/hypr/custom/gestures.lua") end\n`;
            lua += `    if NXG then NXG.apply(${root.luaValue(root.fullGestures(s), "    ")}) end\n`;
        }
        if (s.hotCorner) {
            lua += `    NX.hot_corner(${root.luaValue(s.hotCorner.corner)}, ${root.luaValue(s.hotCorner.action)})\n`;
        }
        lua += `    NX.apply_binds(${root.luaValue(root.bindOverrides.map(b => Object.assign({}, b)), "    ")})\n`;
        lua += "end\n";
        if (s.animScale !== undefined && Number(s.animScale) !== 1) {
            // Hyprland animation speed follows Settings > Typography & motion > Animation speed (one tempo).
            // custom/animations.lua defines NX_ANIM_APPLY; load it first if this Lua state predates it.
            lua += "\n-- Animation speed (x the shell's motion scale)\n";
            lua += `NX_ANIM_SCALE = ${Number(s.animScale)}\n`;
            lua += "if not NX_ANIM_APPLY then pcall(dofile, (HOME or os.getenv(\"HOME\")) .. \"/.config/hypr/custom/animations.lua\") end\n";
            lua += "if NX_ANIM_APPLY then NX_ANIM_APPLY(NX_ANIM_SCALE) end\n";
        }
        return lua;
    }

    // ------------------------------------------------------------------ writing
    property bool writePending: false
    property bool reloadAfterWrite: false

    function scheduleWrite() {
        writeTimer.restart();
    }

    Timer {
        id: writeTimer
        interval: 120
        onTriggered: root.flush()
    }

    function flush() {
        stateFile.setText(root.generate());
    }
    // the file is on the disk: let Hyprland read it
    function applyFile() {
        if (writeProc.running) {
            root.writePending = true;
            return;
        }
        const apply = root.reloadAfterWrite ? "hyprctl reload config-only >/dev/null" : `hyprctl eval 'dofile("'"$2"'")' >/dev/null`;
        root.reloadAfterWrite = false;
        writeProc.command = ["bash", "-c",
            apply, "nexus-settings", "", root.filePath];
        writeProc.running = true;
    }

    Process {
        id: writeProc
        onExited: (code, status) => {
            if (code !== 0) {
                console.warn("[HyprSettings] apply failed with code", code);
                Act.say(Translation.tr("The setting was not applied"), Translation.tr("It couldn't be saved, or the window manager refused it. Is the disk full?"));
            }
            if (root.writePending) {
                root.writePending = false;
                root.applyFile();
            }
        }
    }

    // ------------------------------------------------------------------ reading
    SafeFile {
        id: stateFile
        path: root.filePath
        label: "input, display and shortcut settings"
        kind: "text"
        watch: true
        check: t => { const m = t.match(/^-- @state (.*)$/m); try { return m !== null && typeof JSON.parse(m[1]) === "object"; } catch (e) { return false; } }
        beforeFlush: () => { if (writeTimer.running) stateFile.setText(root.generate()); }
        onLoaded: if (!root.ready || !writeTimer.running) root.parseState(stateFile.text())
        onLoadFailed: root.parseState("")
        onSaved: root.applyFile()
    }

    function parseState(text) {
        const m = (text ?? "").match(/^-- @state (.*)$/m);
        try {
            const st = m ? JSON.parse(m[1]) : {};
            if (st.options) st.options = root.hyprOnly(st.options, "saved state");
            if (st.options?.["animations.enabled"] === true) delete st.options["animations.enabled"]; // saved by older versions
            root.state = st;
        } catch (e) {
            console.warn("[HyprSettings] could not parse state:", e);
            root.state = {};
        }
        if (!(root.touchpadRes > 0)) root.touchpadRes = Number(root.state.touchpadRes) || 0;
        root.ready = true;
        Qt.callLater(root.syncReduceMotion);
    }

    // ONE source of truth for Reduce motion = Config appearance.motion.reduce (after Omarchy
    // Style.qml, which derives reduceMotion from a single animations:enabled source). Both Settings rows
    // (Accessibility, Typography & motion) read Config and write through here; this pushes it to Hyprland
    // (animations.enabled, persisted in settings-ui.lua so it holds at login) and GNOME apps (enable-animations).
    function setReduceMotion(v) {
        if (Config.options.appearance.motion) Config.options.appearance.motion.reduce = v;
        // only "off" is saved: a saved "on" would end Game mode's and Low power's at every other settings change
        if (v) root.set("animations.enabled", false);
        else {
            const s = Object.assign({}, root.state);
            s.options = Object.assign({}, s.options ?? {});
            delete s.options["animations.enabled"];
            root.state = s;
            root.scheduleWrite();
            Quickshell.execDetached([Quickshell.shellPath("scripts/hyprland/effects.sh"), "reduce", "off"]); // not while Game mode holds them
        }
        Quickshell.execDetached(["gsettings", "set", "org.gnome.desktop.interface", "enable-animations", `${!v}`]);
        // GTK 4.20+ / libadwaita and the settings portal read prefers-reduced-motion from this key
        // (gsettings-desktop-schemas 47+), not from enable-animations
        Quickshell.execDetached(["gsettings", "set", "org.gnome.desktop.a11y.interface", "reduced-motion", v ? "reduce" : "no-preference"]);
    }
    // Animation speed is one tempo: the shell scale (Config appearance.motion.scale) also scales every Hyprland
    // animation (custom/animations.lua NX_ANIM_APPLY). Saved in settings-ui.lua so it holds at login.
    function setAnimationScale(v) {
        const scale = Math.max(0.25, Math.min(3, Number(v) || 1));
        if (Config.options.appearance.motion) Config.options.appearance.motion.scale = scale;
        const st = Object.assign({}, root.state);
        if (scale === 1) delete st.animScale; else st.animScale = scale;
        root.state = st;
        root.scheduleWrite(); // the write re-runs settings-ui.lua live (dofile), which calls NX_ANIM_APPLY
        if (scale === 1) Quickshell.execDetached(["hyprctl", "eval", "if NX_ANIM_APPLY then NX_ANIM_APPLY(1) end"]);
    }

    // If the SAVED Hyprland value disagrees with Config (an old write failed, or the file was edited by hand),
    // Config wins. Only the saved state is compared: Game mode / Low power turn animations off live on purpose.
    Connections {
        target: Config
        function onReadyChanged() { if (root.ready) root.syncReduceMotion(); }
    }
    function syncReduceMotion() {
        if (!Config.ready) return; // its defaults would overwrite both saved values
        const reduce = Config.options.appearance.motion?.reduce ?? false;
        const saved = (root.state.options ?? {})["animations.enabled"];
        if (saved === undefined ? reduce : saved === reduce) root.setReduceMotion(reduce);
        const scale = Config.options.appearance.motion?.scale ?? 1;
        if ((root.state.animScale ?? 1) !== scale) root.setAnimationScale(scale);
    }

    // devices come and go: the pages that depend on them ask again when they open
    function refreshLive() { exportProc.running = true; }
    Process {
        id: exportProc
        running: true
        command: ["bash", "-c", `hyprctl eval 'if NX then NX.export("${root.exportPath}", {${root.liveKeys.map(k => `"${k}"`).join(",")}}) end' >/dev/null && cat "${root.exportPath}"`]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.live = JSON.parse(text);
                } catch (e) {
                    console.warn("[HyprSettings] could not read live values:", e);
                }
            }
        }
    }

    Timer {
        id: dumpRetry
        property int tries: 0
        interval: 1500
        onTriggered: root.refreshBinds()
    }
    Process {
        id: dumpProc
        running: true
        command: ["bash", "-c", `hyprctl eval 'if NX then NX.dump("${root.bindsPath}") end' >/dev/null && cat "${root.bindsPath}"`]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.bindDump = JSON.parse(text);
                    root.bindsLoaded = true;
                    dumpRetry.tries = 0;
                } catch (e) {
                    // an empty or cut reply (refreshBinds() restarted the dump mid-read, or the Hyprland NX lib
                    // not loaded yet at login): try again once before saying so
                    if (dumpRetry.tries++ < 1) dumpRetry.restart();
                    else { dumpRetry.tries = 0; console.warn("[HyprSettings] could not read shortcuts:", e, `(${text.length} bytes)`); }
                }
            }
        }
    }
}
