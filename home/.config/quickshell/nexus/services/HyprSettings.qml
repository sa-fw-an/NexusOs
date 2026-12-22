pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common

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
        "gestures.workspace_swipe_invert", "gestures.workspace_swipe_distance",
        "input.follow_mouse", "general.resize_on_border", "binds.workspace_back_and_forth",
        "misc.animate_manual_resizes", "animations.enabled", "cursor.hide_on_key_press", "misc.vfr",
        "decoration.dim_inactive", "cursor.inactive_timeout", "cursor.zoom_factor"
    ]

    // NexusOS: only keys whose first segment is a real Hyprland config section are ever written to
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
    signal shortcutChangeRequested(string query)
    property string pendingShortcutQuery: ""
    function requestShortcutChange(query) {
        root.pendingShortcutQuery = query;
        root.shortcutChangeRequested(query);
    }
    function navigateTo(pageName) {
        root.navigateRequested(pageName);
    }

    // ------------------------------------------------------------------ devices
    readonly property var devices: live.devices ?? []
    readonly property string touchpadName: devices.find(d => d.type === "pointer" && d.name.includes("touchpad"))?.name ?? ""
    readonly property bool hasTouchpad: touchpadName.length > 0
    // External mice: pointers that are not part of the built-in touchpad
    readonly property var externalMice: {
        const tp = touchpadName.replace(/-touchpad$/, "");
        return devices.filter(d => d.type === "pointer" && !d.name.includes("touchpad")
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

    function isSet(key) {
        return (root.state.options ?? {})[key] !== undefined;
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
    // survive a restart). The page called this but it didn't exist, so the slider did nothing.
    function setLive(key, val) {
        if (!root.isHyprKey(key)) { root.hyprOnly({ [key]: val }, "setLive"); return; }
        const l = Object.assign({}, root.live);
        l.options = Object.assign({}, l.options ?? {});
        l.options[key] = val;
        root.live = l;
        const flat = {};
        flat[key] = val;
        Quickshell.execDetached(["hyprctl", "eval", `hl.config(${root.luaValue(root.nest(flat))})`]);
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

    // Gestures: { swipe: [3, 4], mission: [4] }
    readonly property var gestures: {
        const g = root.state.gestures;
        if (g) return g;
        const list = root.bindDump.gestures ?? [];
        return {
            swipe: [3, 4].filter(f => list.includes(`${f}:horizontal`)),
            mission: [3, 4].filter(f => list.includes(`${f}:vertical`))
        };
    }

    function setGestures(g) {
        const s = Object.assign({}, root.state);
        s.gestures = { swipe: (g.swipe ?? []).slice().sort(), mission: (g.mission ?? []).slice().sort() };
        root.state = s;
        root.scheduleWrite();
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
    // Apply a monitor setup live without saving it (used for the "Keep changes?" preview)
    function previewMonitor(name, spec) {
        Quickshell.execDetached(["hyprctl", "eval", root.monitorLua(name, spec)]);
    }

    // Hot corner: { corner: "top-left" | ... | "", action: "mission" | "overview" | "spotlight" | "notifications" }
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

    // Forget everything a page manages; Hyprland reloads so the other config files' values return.
    function resetKeys(keys, extra) {
        const s = Object.assign({}, root.state);
        s.options = Object.assign({}, s.options ?? {});
        for (const k of keys) delete s.options[k];
        for (const e of (extra ?? [])) delete s[e];
        root.state = s;
        root.reloadAfterWrite = true;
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
        // hunt/apps2: apps started by D-Bus / systemd (Files, portals, the file chooser) take the session environment,
        // and GTK's settings.ini kept 24, so they still drew the old size. Update both.
        Quickshell.execDetached(["sh", "-c", 'dbus-update-activation-environment --systemd "XCURSOR_THEME=$1" "XCURSOR_SIZE=$2" "HYPRCURSOR_SIZE=$2"; for f in "$HOME"/.config/gtk-3.0/settings.ini "$HOME"/.config/gtk-4.0/settings.ini; do [ -f "$f" ] && sed -i -e "s|^gtk-cursor-theme-size=.*|gtk-cursor-theme-size=$2|" -e "s|^gtk-cursor-theme-name=.*|gtk-cursor-theme-name=$1|" "$f"; done', "sh", theme, `${size}`]);
    }

    function setCapture(on) {
        Quickshell.execDetached(["hyprctl", "eval", `if NX then NX.capture(${on ? "true" : "false"}) end`]);
    }

    function refreshBinds() {
        dumpProc.running = false;
        dumpProc.running = true;
    }

    function refreshLive() {
        exportProc.running = false;
        exportProc.running = true;
    }

    // ------------------------------------------------------------------ idle (hypridle.conf)
    // Screen lock, screen blank and suspend timeouts in seconds (0 = never). Settings owns hypridle.conf;
    // the original is kept as hypridle.conf.orig the first time it's rewritten.
    readonly property string idlePath: `${home}/.config/hypr/hypridle.conf`
    property var idle: ({ lock: 300, blank: 600, suspend: 900, lockOnSuspend: true })
    property bool idleLoaded: false

    FileView {
        id: idleFile
        path: root.idlePath
        onLoaded: {
            const t = idleFile.text();
            const out = { lock: 0, blank: 0, suspend: 0, lockOnSuspend: /before_sleep_cmd\s*=\s*loginctl lock-session/.test(t) };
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
        const i = Object.assign({}, root.idle);
        i[key] = val;
        root.idle = i;
        const listener = (timeout, onTimeout, onResume) => timeout > 0
            ? `listener {\n    timeout = ${timeout}\n    on-timeout = ${onTimeout}\n${onResume ? `    on-resume = ${onResume}\n` : ""}}\n\n` : "";
        // NexusOS: lock through the shell's IPC, hyprlock only when the nexus shell doesn't answer. (The old
        // `... & pidof qs quickshell hyprlock || hyprlock` never fell back: Spotlight/Mission are qs too.)
        const conf = "# Managed by NexusOS Settings (Power, Privacy & Security). Edits here are overwritten.\n"
            + "$lock_cmd = qs -c nexus ipc call lock activate || pidof hyprlock || hyprlock\n"
            + "$suspend_cmd = systemctl suspend || loginctl suspend\n\n"
            + "general {\n    lock_cmd = $lock_cmd\n"
            + (i.lockOnSuspend ? "    before_sleep_cmd = loginctl lock-session\n" : "")
            + "    after_sleep_cmd = hyprctl dispatch 'hl.dsp.global(\"quickshell:lockFocus\")'\n    inhibit_sleep = 3\n}\n\n"
            + listener(i.lock, "loginctl lock-session")
            // on-resume: nexus-idle-wake turns on every screen except the panel behind a closed lid
            + listener(i.blank, "hyprctl dispatch 'hl.dsp.dpms({ action = \"disable\" })'", `${root.home}/.local/bin/nexus-idle-wake`)
            + listener(i.suspend, "$suspend_cmd");
        idleWriteProc.command = ["bash", "-c",
            `[ -e "$2.orig" ] || cp "$2" "$2.orig"; printf '%s' "$1" > "$2.tmp" && mv -f "$2.tmp" "$2" && { pkill -x hypridle; setsid -f hypridle >/dev/null 2>&1; }`,
            "nexus-settings", conf, root.idlePath];
        idleWriteProc.running = false;
        idleWriteProc.running = true;
    }

    Process {
        id: idleWriteProc
    }

    // ------------------------------------------------------------------ Lua generation
    function luaValue(v, indent) {
        indent = indent ?? "";
        if (v === null || v === undefined) return "nil";
        if (typeof v === "boolean") return v ? "true" : "false";
        if (typeof v === "number") return Number.isFinite(v) ? (Number.isInteger(v) ? `${v}` : `${Math.round(v * 1000) / 1000}`) : "0";
        if (typeof v === "string") return JSON.stringify(v);
        if (Array.isArray(v)) return `{ ${v.map(x => root.luaValue(x, indent)).join(", ")} }`;
        const inner = indent + "    ";
        const parts = Object.keys(v).map(k => {
            const name = /^[A-Za-z_][A-Za-z0-9_]*$/.test(k) ? k : `[${JSON.stringify(k)}]`;
            return `${inner}${name} = ${root.luaValue(v[k], inner)}`;
        });
        return `{\n${parts.join(",\n")}\n${indent}}`;
    }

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
        lua += `-- @state ${JSON.stringify(s)}\n\n`;
        const options = root.hyprOnly(s.options, "generate");
        if (Object.keys(options).length > 0) {
            lua += `hl.config(${root.luaValue(root.nest(options))})\n`;
        }
        for (const name of Object.keys(s.monitors ?? {})) {
            lua += root.monitorLua(name, s.monitors[name]) + "\n";
        }
        const tp = s.touchpad ?? {};
        if (Object.keys(tp).length > 0 && root.touchpadName.length > 0) {
            // keep the touchpad's own natural-scroll setting (custom/general.lua sets one per device)
            const spec = Object.assign({ name: root.touchpadName, natural_scroll: root.value("input.touchpad.natural_scroll", true) }, tp);
            lua += `hl.device(${root.luaValue(spec)})\n`;
        }
        const starts = root.startup.filter(a => a.enabled && a.cmd);
        const cur = s.cursor;
        if (cur?.theme) {
            const sz = `${Number(cur.size) || 24}`;
            lua += `hl.env("XCURSOR_THEME", ${root.luaValue(cur.theme)})\nhl.env("XCURSOR_SIZE", "${sz}")\nhl.env("HYPRCURSOR_SIZE", "${sz}")\n`;
        }
        if (starts.length > 0 || cur?.theme) {
            lua += "\n-- Startup apps\nhl.on(\"hyprland.start\", function()\n";
            if (cur?.theme) lua += `    hl.exec_cmd(${root.luaValue(`hyprctl setcursor ${cur.theme} ${Number(cur.size) || 24}`)})\n`;
            for (const a of starts) lua += `    hl.exec_cmd(${root.luaValue(a.cmd)})\n`;
            lua += "end)\n";
        }
        lua += "\nif NX then\n";
        if (s.gestures) {
            lua += `    NX.apply_gestures(${root.luaValue(s.gestures, "    ")})\n`;
        }
        if (s.hotCorner) {
            lua += `    NX.hot_corner(${root.luaValue(s.hotCorner.corner)}, ${root.luaValue(s.hotCorner.action)})\n`;
        }
        lua += `    NX.apply_binds(${root.luaValue(root.bindOverrides.map(b => Object.assign({}, b)), "    ")})\n`;
        lua += "end\n";
        if (s.animScale !== undefined && Number(s.animScale) !== 1) {
            // P2: Hyprland animation speed follows Settings > Typography & motion > Animation speed (one tempo).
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
        if (!root.ready) return;
        if (writeProc.running) {
            root.writePending = true;
            return;
        }
        const apply = root.reloadAfterWrite ? "hyprctl reload config-only >/dev/null" : `hyprctl eval 'dofile("'"$2"'")' >/dev/null`;
        root.reloadAfterWrite = false;
        writeProc.command = ["bash", "-c",
            `printf '%s' "$1" > "$2.tmp" && mv -f "$2.tmp" "$2" && ${apply}`,
            "nexus-settings", root.generate(), root.filePath];
        writeProc.running = true;
    }

    Process {
        id: writeProc
        onExited: (code, status) => {
            if (code !== 0) console.warn("[HyprSettings] apply failed with code", code);
            if (root.writePending) {
                root.writePending = false;
                root.flush();
            }
        }
    }

    // ------------------------------------------------------------------ reading
    FileView {
        id: stateFile
        path: root.filePath
        blockLoading: true
        watchChanges: false
        onLoaded: root.parseState(stateFile.text())
        onLoadFailed: root.parseState("")
    }

    function parseState(text) {
        const m = (text ?? "").match(/^-- @state (.*)$/m);
        try {
            const st = m ? JSON.parse(m[1]) : {};
            if (st.options) st.options = root.hyprOnly(st.options, "saved state");
            root.state = st;
        } catch (e) {
            console.warn("[HyprSettings] could not parse state:", e);
            root.state = {};
        }
        root.ready = true;
        Qt.callLater(root.syncReduceMotion);
    }

    // ONE source of truth for Reduce motion = Config appearance.motion.reduce (after Omarchy
    // Style.qml, which derives reduceMotion from a single animations:enabled source). Both Settings rows
    // (Accessibility, Typography & motion) read Config and write through here; this pushes it to Hyprland
    // (animations.enabled, persisted in settings-ui.lua so it holds at login) and GNOME apps (enable-animations).
    function setReduceMotion(v) {
        if (Config.options.appearance.motion) Config.options.appearance.motion.reduce = v;
        root.set("animations.enabled", !v);
        Quickshell.execDetached(["gsettings", "set", "org.gnome.desktop.interface", "enable-animations", `${!v}`]);
        // GTK 4.20+ / libadwaita and the settings portal read prefers-reduced-motion from this key
        // (gsettings-desktop-schemas 47+), not from enable-animations
        Quickshell.execDetached(["gsettings", "set", "org.gnome.desktop.a11y.interface", "reduced-motion", v ? "reduce" : "no-preference"]);
    }
    // P2: Animation speed is one tempo: the shell scale (Config appearance.motion.scale) also scales every Hyprland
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
    function syncReduceMotion() {
        const reduce = Config.options.appearance.motion?.reduce ?? false;
        const saved = (root.state.options ?? {})["animations.enabled"];
        if (saved === undefined ? reduce : saved === reduce) root.setReduceMotion(reduce);
        const scale = Config.options.appearance.motion?.scale ?? 1;
        if ((root.state.animScale ?? 1) !== scale) root.setAnimationScale(scale);
    }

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
