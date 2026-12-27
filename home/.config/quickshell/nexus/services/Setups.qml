pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common

// Complete desktop setups: bar, dock, dashboard, widgets, style and wallpaper together. One folder each in setups/<id>/
// (setups/README.md has the format). "nexusos" is the desktop without a setup. Leaving a setup keeps what was changed
// in it, coming back brings it back. State: ~/.local/state/nexusos/setups.json
Singleton {
    id: root
    readonly property string base: "nexusos"
    property var list: [] // every setup's setup.json, in the order of setups/list.json
    property string current: base
    property var saved: ({})
    readonly property var data: list.find(s => s.id === current) ?? ({ id: base })
    readonly property bool active: current !== base

    // ---- what the current setup brings. File names are relative to its folder.
    function url(file: string): string { return file ? Qt.resolvedUrl(`${Quickshell.shellPath("setups")}/${root.current}/${file}`) : ""; }
    function has(part: string): bool { return (root.data.parts?.[part] ?? "") !== "" || root.leaving.includes(part); }
    readonly property var parts: switching ? [] : Object.keys(data.parts ?? {}).filter(k => k !== "scene").map(k => ({ name: k, url: root.url(data.parts[k]) }))
    readonly property string scene: root.url(data.parts?.scene ?? "") // drawn on the wallpaper, under the clock and the widgets (Background.qml)
    readonly property var widgetTypes: data.widgetTypes ?? []
    function face(type: string): string { return root.url(root.data.faces?.[type]?.file ?? ""); }
    function box(type: string, size: string): var { // px, or null for the usual grid box
        const b = root.data.faces?.[type]?.boxes?.[size];
        return b ? { w: b[0], h: b[1] } : null;
    }

    // ---- switching
    readonly property var configKeys: ["bar.vertical", "bar.bottom", "bar.cornerStyle", "bar.floatStyleShadow", "bar.borderless", "bar.showBackground", "bar.autoHide.enable",
        "dock.enable", "dock.pinnedOnStartup", "dock.hoverToReveal", "dock.height", "appearance.fakeScreenRounding",
        "background.widgets.skin", "background.widgets.clock.enable", "background.widgets.clock.style", "background.widgets.clock.x", "background.widgets.clock.y"]
    function read(path: string): var { return path.split(".").reduce((o, k) => o?.[k], Config.options); }
    function write(path: string, v: var): void {
        const keys = path.split("."), last = keys.pop(), o = keys.reduce((q, k) => q?.[k], Config.options);
        if (o && o[last] !== undefined && v !== undefined && o[last] !== v) o[last] = v;
    }
    function snapshot(): var {
        const c = {};
        for (const k of root.configKeys) c[k] = root.read(k);
        return { config: c, wallpaper: root.wallComing || Config.options.background.wallpaperPath, widgets: JSON.parse(JSON.stringify(Array.from(Config.options.background.widgets.instances ?? []))),
            style: { id: Appearance.style.styleId, overrides: Appearance.style.overrides } };
    }
    signal switched()
    property string wallComing: "" // chosen, but not the wallpaper yet: made or downloaded first
    Connections { target: Config.options.background; function onWallpaperPathChanged() { root.wallComing = ""; } }
    // the old panels go before the new ones come: an IPC target or a shortcut belongs to whoever has it first
    property bool switching: false
    property var leaving: [] // parts of the setup that is going
    Timer { id: settled; interval: 80; onTriggered: { root.switching = false; root.leaving = []; } }
    function apply(id: string): string {
        if (id !== root.base && !root.list.some(s => s.id === id)) return `unknown setup: ${id}`;
        if (id === root.current) return "ok";
        const go = () => root.change(id);
        if (typeof Appearance.style.wipeHook === "function") Appearance.style.wipeHook(go); else go();
        return "ok";
    }
    function change(id: string): void {
        const all = Object.assign({}, root.saved);
        all[root.current] = root.snapshot();
        const s = root.list.find(q => q.id === id), was = all[id], home = all[root.base];
        root.saved = all;
        root.leaving = Object.keys(root.data.parts ?? {});
        root.switching = true;
        settled.restart();
        root.current = id;
        root.save();
        // the base's values first, then the setup's own, then what the user changed in it
        const values = Object.assign({}, home?.config ?? {}, s?.config ?? {}, was?.config ?? {});
        for (const k of root.configKeys) root.write(k, values[k]);
        Config.options.background.widgets.instances = was?.widgets ?? (s?.widgets ?? []).map((w, i) => Object.assign({ uid: `${w.type}-${id}${i}`, size: "m", skin: "", refW: 1920, refH: 1080 }, w));
        const st = was?.style ?? { id: s?.style ?? root.base, overrides: s?.styleOverrides ?? {} };
        Appearance.style.setStyle(st.id);
        for (const k in st.overrides ?? {}) Appearance.style.setOverride(k, st.overrides[k]);
        const wall = was?.wallpaper ?? (s?.wallpaper?.file ? `${root.wallpapers}/${s.wallpaper.file.split("/").pop()}` : "");
        wallLater.stop();
        setWall.running = false; // a download for the setup that was just left
        const wanted = wall !== "" && (wall !== Config.options.background.wallpaperPath || root.wallComing !== "");
        root.wallComing = wanted ? wall : "";
        if (wanted) wallLater.start(wall, s?.wallpaper);
        root.switched();
    }
    // after the style, so that the colours are made once; the setup's own picture is downloaded when it is not there
    readonly property string wallpapers: `${Quickshell.env("HOME")}/Pictures/Wallpapers/nexusos`
    Timer {
        id: wallLater
        property string path: ""
        property var own: null
        function start(p: string, w: var): void { path = p; own = w?.sha256 && p.endsWith("/" + w.file.split("/").pop()) ? w : null; restart(); }
        interval: 900
        onTriggered: setWall.exec(["bash", "-c", `
            if [ ! -f "$1" ] && [ -n "$3" ]; then
                part="$1.part"; trap 'rm -f "$part"' EXIT; mkdir -p "\${1%/*}"
                curl -fsSL --connect-timeout 8 --max-time 120 -o "$part" "$2" && echo "$3  $part" | sha256sum -c --status && mv -n "$part" "$1"
            fi
            [ -f "$1" ]`, "nexus", path, own ? WallpaperCollection.link(own.file) : "", own?.sha256 ?? ""])
    }
    Process {
        id: setWall
        onExited: code => { if (code === 0) Quickshell.execDetached([Directories.wallpaperSwitchScriptPath, "--mode", Appearance.m3colors.darkmode ? "dark" : "light", "--image", wallLater.path]); }
    }
    function reset(): string { // the current setup as it came
        if (!root.active) return "nothing to reset";
        const id = root.current;
        root.change(root.base);
        root.saved = Object.assign({}, root.saved, { [id]: undefined });
        root.change(id);
        return "ok";
    }

    // ---- files: read at once, the first frame already needs the right bar
    FileView { id: probe; preload: false; blockAllReads: true; printErrors: false }
    function readNow(path: string): string { probe.path = path; probe.reload(); return String(probe.text() ?? ""); }
    readonly property string statePath: `${Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state"}/nexusos/setups.json`
    FileView { id: stateFile; path: root.statePath; preload: false; printErrors: false; atomicWrites: true }
    function save(): void { stateFile.setText(JSON.stringify({ current: root.current, saved: root.saved }) + "\n"); }
    Component.onCompleted: {
        const dir = Quickshell.shellPath("setups"), found = [];
        let ids = [];
        try { ids = JSON.parse(root.readNow(`${dir}/list.json`)); } catch (e) { console.warn("[Setups] list.json:", e); }
        for (const id of ids) {
            const t = root.readNow(`${dir}/${id}/setup.json`);
            if (t === "") continue;
            try { found.push(Object.assign(JSON.parse(t), { id: id })); } catch (e) { console.warn("[Setups]", id, e); }
        }
        root.list = found;
        try {
            const s = JSON.parse(root.readNow(root.statePath) || "{}");
            root.saved = s.saved ?? {};
            if (found.some(q => q.id === s.current)) root.current = s.current;
        } catch (e) { console.warn("[Setups] setups.json:", e); }
        probe.path = "";
    }

    IpcHandler {
        target: "setups"
        function list(): string { return JSON.stringify([root.base, ...root.list.map(s => s.id)]); }
        function current(): string { return root.current; }
        function apply(id: string): string { return root.apply(id); }
        function reset(): string { return root.reset(); }
    }
}
