pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.store
import "setups/Mix.js" as Mix

// Complete desktop setups: bar, dock, dashboard, widgets, style and wallpaper together. One folder each in setups/<id>/
// (setups/README.md has the format). "nexusos" is the desktop without a setup. Leaving a setup keeps what was changed
// in it, coming back brings it back. State: ~/.local/state/nexusos/setups.json
// The user's own setups are in ~/.config/nexusos/setups/<id>/ and hold values only: every part, face and widget comes from
// the setup they were made from. scripts/setups/looks.py writes, checks, exports and imports them.
Singleton {
    id: root
    readonly property string base: "nexusos"
    property var builtin: [] // every setup's setup.json, in the order of setups/list.json
    property var mine: []    // the user's own, by name
    readonly property var list: builtin.concat(mine.map(root.whole), root.draft ? [root.asDraft(root.draft)] : [])
    property string current: base
    property var saved: ({})
    readonly property var data: list.find(s => s.id === current) ?? ({ id: base })
    readonly property bool active: current !== base

    // ---- what the current setup brings. File names are relative to its folder.
    function url(file: string): string { return file ? Qt.resolvedUrl(`${Quickshell.shellPath("setups")}/${root.data.folder ?? root.current}/${file}`) : ""; }
    function has(part: string): bool { return (root.data.parts?.[part] ?? "") !== "" || root.leaving.includes(part); }
    readonly property var partNames: root.builtin.reduce((all, s) => all.concat(Object.keys(s.parts ?? {}).filter(k => k !== "scene" && !all.includes(k))), [])
    function part(name: string): string { return root.switching || root.leaving.includes(name) ? "" : root.url(root.data.parts?.[name] ?? ""); }
    readonly property string scene: root.url(data.parts?.scene ?? "") // drawn on the wallpaper, under the clock and the widgets (Background.qml)
    readonly property string lockFace: root.url(data.lock ?? "") // drawn over the lock screen (modules/ii/lock/LockFaceHost.qml)
    readonly property string typeList: JSON.stringify(data.widgetTypes ?? [])
    readonly property var widgetTypes: JSON.parse(typeList)
    function face(type: string): string { return root.url(root.data.faces?.[type]?.file ?? ""); }
    function box(type: string, size: string): var { // px, or null for the usual grid box
        const b = root.data.faces?.[type]?.boxes?.[size];
        return b ? { w: b[0], h: b[1] } : null;
    }

    // ---- where the bar can be. Messages, volume and menus go by this setting, so it never names an edge without a bar.
    readonly property var barPlaces: data.barPlaces ?? ["top", "bottom", "left", "right"]
    readonly property string barPlace: Config.options.bar.vertical ? (Config.options.bar.bottom ? "right" : "left") : (Config.options.bar.bottom ? "bottom" : "top")
    function setBarPlace(place: string): void {
        Config.options.bar.vertical = place === "left" || place === "right";
        Config.options.bar.bottom = place === "bottom" || place === "right";
    }
    function keepBar(): void { if (Config.ready && !root.barPlaces.includes(root.barPlace)) root.setBarPlace(root.barPlaces[0]); }
    onBarPlacesChanged: Qt.callLater(root.keepBar)
    onBarPlaceChanged: Qt.callLater(root.keepBar)
    Connections { target: Config; function onReadyChanged() { Qt.callLater(root.keepBar); root.resumeWall(); } }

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
    // The wallpaper stays with the setup it was chosen in, also when that setup is left before it was there.
    property string wallComing: "" // chosen, but not the wallpaper yet: made or downloaded first
    property var wallLate: []      // replaced by a newer choice while they were coming: they may still arrive for a moment
    function sameWall(a: string, b: string): bool { // a picture may have a -dark and a -light version (switchwall.sh)
        const plain = p => p.replace(/-(dark|light)(\.[^.\/]*)$/, "$2");
        return plain(a) === plain(b);
    }
    function wallHere(): void { // nothing is coming any more
        root.stopWall();
        root.wallComing = "";
        root.wallLate = [];
        root.save();
    }
    function stopWall(): void {
        wallLater.stop();
        wallTime.stop();
        setWall.running = false; // a download for a setup that was left, or for a picture that is not wanted any more
        if (root.wallComing !== "") root.wallLate = root.wallLate.concat(root.wallComing);
    }
    Connections {
        target: Config.options.background
        function onWallpaperPathChanged() {
            const now = Config.options.background.wallpaperPath;
            if (!Config.ready || root.wallComing === "") return;
            if (root.sameWall(now, root.wallComing) || !root.wallLate.some(p => root.sameWall(p, now))) root.wallHere();
        }
    }
    Connections {
        target: Wallpapers
        function onPicked(path: string) {
            if (path === Config.options.background.wallpaperPath) return; // the same again, for other colours
            const waiting = root.wallComing !== "";
            root.stopWall();
            root.wallComing = path;
            wallTime.begin(true);
            if (waiting) root.save();
        }
    }
    Timer { // long enough for any picture to arrive
        id: wallTime
        property bool picked: false
        function begin(pick: bool): void { picked = pick; restart(); }
        interval: 20000
        onTriggered: { // it was the wallpaper already, or the chosen file can't be used; a setup's own one is tried again the next time
            if (picked || root.sameWall(root.wallComing, Config.options.background.wallpaperPath)) root.wallHere();
            else root.wallLate = [];
        }
    }
    function resumeWall(): void { // the shell was started again while a wallpaper was coming
        if (!Config.ready || root.wallComing === "") return;
        if (root.sameWall(root.wallComing, Config.options.background.wallpaperPath)) root.wallHere();
        else wallLater.start(root.wallComing, root.active ? root.data : null);
    }
    // the old panels go before the new ones come: an IPC target or a shortcut belongs to whoever has it first
    property bool switching: false
    property var leaving: [] // parts of the setup that is going, or the ones a mix changes
    Timer { id: settled; interval: 80; onTriggered: { root.switching = false; root.leaving = []; } }
    property string asked: "" // the last click counts: the first of two may get its turn after the second (MaterialThemeLoader.wipeRun)
    function apply(id: string): string {
        if (id !== root.base && !root.list.some(s => s.id === id)) return `unknown setup: ${id}`;
        root.asked = id;
        if (id === root.current) return "ok";
        const go = () => { if (root.asked === id && root.current !== id) root.change(id); };
        if (typeof Appearance.style.wipeHook === "function") Appearance.style.wipeHook(go); else go();
        return "ok";
    }
    function change(id: string): void {
        const all = Object.assign({}, root.saved);
        all[root.current] = root.snapshot();
        root.saved = all;
        root.leaving = root.leaving.concat(Object.keys(root.data.parts ?? {})); // a reset goes away and back at once
        root.switching = true;
        settled.restart();
        root.current = id;
        root.put(id);
    }
    function put(id: string): void {
        const s = root.list.find(q => q.id === id), was = root.saved[id], home = root.saved[root.base];
        // the base's values first, then the setup's own, then what the user changed in it
        const values = Object.assign({}, home?.config ?? {}, s?.config ?? {}, was?.config ?? {});
        for (const k of root.configKeys) root.write(k, values[k]);
        Config.options.background.widgets.instances = was?.widgets ?? root.widgetsOf(s);
        root.wear(was?.style ?? { id: s?.style ?? root.base, overrides: s?.styleOverrides });
        const wall = was?.wallpaper || root.wallpaperOf(s);
        const wanted = wall !== "" && (wall !== Config.options.background.wallpaperPath || root.wallComing !== "");
        root.stopWall();
        root.wallComing = wanted ? wall : "";
        if (wanted) wallLater.start(wall, s);
        root.save();
        root.switched();
    }
    function widgetsOf(s: var): var { // where a setup puts them
        return (s?.widgets ?? []).map((w, i) => Object.assign({ uid: `${w.type}-${s.id}${i}`, size: "m", skin: "", refW: 1920, refH: 1080 }, w));
    }
    function wear(style: var): void {
        Appearance.style.setStyle(style.id);
        for (const k in style.overrides ?? {}) Appearance.style.setOverride(k, style.overrides[k]);
    }
    function wallpaperOf(s: var): string {
        const w = s?.wallpaper;
        if (w?.path) return w.path.startsWith("/") ? w.path : `${root.ownDir}/${s.id}/${w.path}`;
        return w?.file ? `${root.wallpapers}/${w.file.split("/").pop()}` : "";
    }
    // after the style, so that the colours are made once. A picture that is gone is replaced by the setup's own one, which is
    // downloaded when it is not there; the standard desktop has the picture that NexusOS comes with.
    readonly property string wallpapers: `${Quickshell.env("HOME")}/Pictures/Wallpapers/nexusos`
    Timer {
        id: wallLater
        property string path: ""
        property string own: ""
        property var online: null
        function start(p: string, s: var): void {
            path = p;
            own = root.wallpaperOf(s) || Quickshell.shellPath("assets/images/default_wallpaper.png");
            online = s?.wallpaper?.sha256 ? s.wallpaper : null;
            restart();
        }
        interval: 900
        onTriggered: setWall.exec(["bash", "-c", `
            [ ! -f "$1" ] || exit 0
            if [ ! -f "$2" ] && [ -n "$4" ]; then
                part="$2.part"; trap 'kill $! 2>/dev/null; rm -f "$part"' EXIT; trap 'exit 143' TERM; mkdir -p "\${2%/*}"
                curl -fsSL --proto =https --max-filesize 100M --connect-timeout 8 --max-time 120 -o "$part" "$3" & wait $! && echo "$4  $part" | sha256sum -c --status && mv -n "$part" "$2"
            fi
            [ -f "$2" ] && exit 3 || exit 4`, "nexus", path, own, online ? WallpaperCollection.link(online.file) : "", online?.sha256 ?? ""])
    }
    Process {
        id: setWall
        onExited: code => { // 0: the picture is there, 3: the setup's own one instead, 4: neither, it is tried again the next time
            if (![0, 3, 4].includes(code) || root.wallComing === "") return;
            if (code !== 0) root.wallComing = wallLater.own;
            if (code === 4) return;
            wallTime.begin(false);
            Quickshell.execDetached([Directories.wallpaperSwitchScriptPath, "--mode", Appearance.m3colors.darkmode ? "dark" : "light", "--image", root.wallComing]);
        }
    }
    function reset(): string { // the current setup as it came
        if (!root.active || root.data.draft) return "nothing to reset";
        const id = root.current;
        root.change(root.base);
        root.saved = Object.assign({}, root.saved, { [id]: undefined });
        root.change(id);
        return "ok";
    }

    // ---- the user's own setups
    readonly property string ownDir: `${Directories.shellConfig}/setups`
    readonly property string helper: Quickshell.shellPath("scripts/setups/looks.py")
    property var ownWidgets: [] // the ids of the widgets every setup has, from WidgetRegistry
    property var gone: []       // deleted, but their folder is still there for a moment
    property bool busy: false
    signal told(text: string, bad: bool) // what came of save, share and the others, for the page that asked

    // an own setup with everything it takes from the one it was made from
    function whole(m: var): var {
        const b = m.mix ? Mix.whole(m.mix, root.builtin) : root.builtin.find(s => s.id === m.base);
        return Object.assign({}, b ?? {}, m, { own: true, folder: b?.id ?? root.base, // a mix names its files from there
             config: Object.assign({}, b?.config ?? {}, m.config ?? {}), wallpaper: m.wallpaper,
            about: m.mix ? root.mixedFrom(m.mix) : b ? Translation.tr("Made from %1.").arg(b.name) : m.base === root.base ? Translation.tr("Made from the standard desktop.")
                : Translation.tr("The setup it was made from is no longer here. It uses the standard bar and widgets.") });
    }
    function isVideo(path: string): bool { return /\.(mp4|webm|mkv|avi|mov)$/i.test(path); }
    function picture(s: var): string { // the standard desktop and an unsaved mix are shown by their wallpaper
        if (s?.own) return s.stamp ? `${FileUtils.fileUrl(`${root.ownDir}/${s.id}/preview.webp`)}?${s.stamp}` : root.sparePicture(s);
        if (s?.id !== root.base && !s?.draft) return root.sparePicture(s);
        const bg = Config.options.background, here = s.id === root.current, wall = here ? bg.wallpaperPath : root.saved[s.id]?.wallpaper ?? "";
        return !root.isVideo(wall) ? FileUtils.fileUrl(wall) || root.sparePicture(s) : here && bg.thumbnailPath ? FileUtils.fileUrl(bg.thumbnailPath) : root.sparePicture(s);
    }
    function sparePicture(s: var): string { return FileUtils.fileUrl(Quickshell.shellPath(`setups/${s?.folder ?? s?.id ?? root.base}/preview.webp`)); }

    readonly property var why: ({
        name: Translation.tr("Give it a name."),
        gone: Translation.tr("This setup is no longer here."),
        missing: Translation.tr("The file can't be opened."),
        big: Translation.tr("The file is too large."),
        kind: Translation.tr("This is not a setup file."),
        newer: Translation.tr("This file was made with a newer NexusOS. Update first."),
        broken: Translation.tr("The file is damaged."),
        unsafe: Translation.tr("The file holds things that don't belong in a setup. Nothing was added."),
        values: Translation.tr("The file holds settings that are not allowed. Nothing was added."),
        widgets: Translation.tr("It uses a widget that is not here."),
        base: Translation.tr("It was made from a setup that is not here."),
        picture: Translation.tr("The picture can't be used."),
        wallpaper: Translation.tr("The wallpaper can't be used. Only pictures up to 30 MB can be shared."),
        write: Translation.tr("The file could not be saved.")
    })
    Component {
        id: job
        Process {
            id: proc
            property var done: null
            property bool started: false
            stdout: StdioCollector { id: out }
            stderr: StdioCollector { id: err }
            onStarted: proc.started = true
            onRunningChanged: if (!proc.running && !proc.started) { proc.done(127, "", ""); proc.destroy(); }
            onExited: code => { proc.done(code, out.text.trim(), err.text.split("\n")[0].trim()); proc.destroy(); }
        }
    }
    function back(id: string): void { root.gone = root.gone.filter(g => g !== id); } // a new one may get the folder name of a deleted one
    function run(args: var, done: var): void { job.createObject(root, { command: ["python3", "-I", root.helper, ...args], done: done }).running = true; }
    // one at a time; `done` gets the output when it worked
    function ask(args: var, done: var): string {
        if (root.busy) return "busy";
        root.busy = true;
        root.run(args, (code, out, err) => {
            root.busy = false;
            if (code === 0) { done(out); return; }
            const text = root.why[err] ?? Translation.tr("That did not work.");
            console.warn("[Setups]", args[0], err || code);
            root.told(text, true);
        });
        return "ok";
    }
    function refresh(done: var): void {
        root.run(["list"], (code, out) => {
            try { if (code === 0) root.mine = JSON.parse(out).filter(s => !root.gone.includes(s.id)); } catch (e) { console.warn("[Setups] own setups:", e); }
            if (code === 0 && root.active && !root.list.some(s => s.id === root.current)) root.lost = true;
            done?.();
        });
    }
    function now(name: string): var { // the desktop as it is, for setup.json
        const c = root.snapshot(), known = root.builtin.find(s => s.wallpaper?.file && root.wallpaperOf(s) === c.wallpaper)?.wallpaper;
        const mix = root.data.mix;
        return { name: name, base: mix ? root.base : root.active ? root.data.own ? root.data.base : root.current : root.base, mix: mix, style: c.style.id, styleOverrides: c.style.overrides, config: c.config,
            widgets: c.widgets, wallpaper: known ?? (c.wallpaper ? { path: c.wallpaper } : null) };
    }
    // ---- a mix: every place of the desktop from the setup one likes best (services/setups/Mix.js). Until it is saved it is a
    // draft, a setup of its own in the list, on the screen at once and kept over a restart.
    readonly property string draftId: "mix"
    property var draft: null // { mix, from: the setup it began as }
    readonly property var mix: Mix.of(root.active ? root.data : null, root.builtin, root.base) // where each place comes from now
    readonly property bool framed: Mix.framed(root.builtin.find(s => s.id === root.mix.bar)) // this bar draws the Dashboard too
    function mixChoices(place: string): var { return [root.base].concat(Mix.choices(place, root.builtin)); }
    function nameOf(id: string): string { return id === root.base ? "NexusOS" : root.list.find(s => s.id === id)?.name ?? id; }
    function mixedFrom(mix: var): string {
        const names = Mix.names(mix, root.builtin, root.base);
        return names.length > 0 ? Translation.tr("Mixed from %1.").arg(names.join(", ")) : Translation.tr("Made from the standard desktop.");
    }
    function asDraft(d: var): var {
        return Object.assign(Mix.whole(d.mix, root.builtin), { id: root.draftId, name: Translation.tr("Your mix"), about: root.mixedFrom(d.mix), mix: d.mix, folder: root.base, draft: true });
    }
    function take(place: string, id: string): string {
        if (!Mix.PLACES.includes(place)) return `unknown place: ${place}`;
        if (!root.mixChoices(place).includes(id)) return `nothing for ${place} in: ${id}`;
        if (root.busy || root.switching) return "busy";
        if (root.mix[place] === id) return "ok";
        const mix = Object.assign({}, root.mix, { [place]: id }), was = Mix.whole(root.mix, root.builtin);
        if (root.current !== root.draftId) root.saved = Object.assign({}, root.saved, { [root.current]: root.snapshot(), [root.draftId]: undefined });
        const from = root.current !== root.draftId ? root.current : root.draft.from;
        root.leaving = root.leaving.concat(Mix.changed(was, Mix.whole(mix, root.builtin)));
        settled.restart();
        root.draft = { mix: mix, from: from };
        root.current = root.draftId;
        // the values that go with the place, as when that setup is chosen for the first time
        const s = root.builtin.find(q => q.id === id), home = root.saved[root.base], keys = Mix.KEYS[place];
        const values = Object.assign({}, home?.config ?? {}, s?.config ?? {});
        if (keys) for (const k of root.configKeys) if (keys.test(k)) root.write(k, values[k]);
        if (place === "desktop") Config.options.background.widgets.instances = s ? root.widgetsOf(s) : JSON.parse(JSON.stringify(home?.widgets ?? []));
        if (place === "style") root.wear(s ? { id: s.style, overrides: s.styleOverrides } : home?.style ?? { id: root.base });
        root.save();
        root.switched();
        return "ok";
    }
    function dropDraft(): void {
        const from = root.draft?.from ?? root.base;
        if (root.current === root.draftId) root.change(root.list.some(s => s.id === from) ? from : root.base);
        root.draft = null;
        root.forget(root.draftId);
        root.save();
    }
    function forget(id: string): void { root.saved = Object.assign({}, root.saved, { [id]: undefined }); }

    // a new setup from the desktop as it is; it is the current one from then on, and nothing on the screen moves
    function keep(name: string): string {
        return root.ask(["save", JSON.stringify(root.now(name))], id => { root.back(id); root.refresh(() => {
            if (!root.list.some(s => s.id === id)) return;
            root.saved = Object.assign({}, root.saved, { [root.current]: root.current === root.draftId ? undefined : root.snapshot(), [id]: undefined });
            root.current = id; // the same files as the draft: nothing is built again
            root.draft = null;
            root.save();
            const own = root.wallpaperOf(root.data), bg = Config.options.background; // it got a copy of a wallpaper that another own setup brought
            if (own.startsWith(root.ownDir + "/") && own !== bg.wallpaperPath) bg.wallpaperPath = own;
            root.shoot(id, Translation.tr("Saved."));
        }); });
    }
    readonly property var updates: root.data.draft ? root.mine.find(s => s.id === root.draft.from) ?? null : root.data.own ? root.data : null
    function update(): string { // the current one, or the one a mix began as, from the desktop as it is
        const s = root.updates;
        if (!s) return "not your own setup";
        return root.ask(["save", JSON.stringify(root.now(s.name)), s.id], () => root.refresh(() => {
            if (root.current === root.draftId) { root.current = s.id; root.draft = null; }
            root.saved = Object.assign({}, root.saved, { [s.id]: undefined, [root.draftId]: undefined });
            root.save();
            root.shoot(s.id, Translation.tr("Updated."));
        }));
    }
    function shoot(id: string, text: string): string {
        const bg = Config.options.background;
        if (GlobalStates.screenLocked) return "locked";
        return root.ask(["shot", id, ActiveScreen.name, root.isVideo(bg.wallpaperPath) ? bg.thumbnailPath : bg.wallpaperPath], () => root.refresh(() => root.told(text, false)));
    }
    function setPicture(id: string, file: string): string { return root.ask(["picture", id, file], () => root.refresh()); }
    function rename(id: string, name: string): string { return root.ask(["rename", id, name], () => root.refresh()); }
    function share(id: string, folder: string, plain: bool, wallpaper: bool): string {
        const s = root.list.find(q => q.id === id), wall = root.wallpaperOf(s);
        return root.ask(["export", id, folder, ...(plain && !root.isVideo(wall) ? ["--plain", wall] : []), ...(wallpaper ? ["--wallpaper"] : [])],
            path => root.told(Translation.tr("Saved as %1").arg(path.replace(Quickshell.env("HOME"), "~")), false));
    }
    function add(file: string): string {
        const types = root.builtin.reduce((l, s) => l.concat((s.widgetTypes ?? []).map(t => t.id)), Array.from(root.ownWidgets));
        return root.ask(["import", file, "--types", types.join(",")], id => { root.back(id); root.refresh(() => root.told(Translation.tr("%1 was added.").arg(root.list.find(s => s.id === id)?.name ?? id), false)); });
    }
    function remove(id: string): string {
        if (!root.mine.some(s => s.id === id)) return `not your own setup: ${id}`;
        const here = id === root.current;
        const go = () => {
            if (here) root.change(root.base);
            root.gone = root.gone.concat(id);
            root.mine = root.mine.filter(s => s.id !== id);
            root.forget(id);
            root.save();
            // its wallpaper is on the screen until the other one is there
            Quickshell.execDetached(["python3", "-I", root.helper, "delete", id, "--after", here ? "5" : "0"]);
        };
        if (here && typeof Appearance.style.wipeHook === "function") Appearance.style.wipeHook(go); else go();
        return "ok";
    }
    // the current setup's folder is gone: back to the standard desktop
    property bool lost: false
    readonly property bool goHome: lost && Config.ready
    onGoHomeChanged: if (root.goHome) Qt.callLater(() => {
        root.lost = false;
        root.current = root.base;
        root.save();
        if (root.saved[root.base]) root.put(root.base);
    })

    // ---- files: read at once, the first frame already needs the right bar
    FileView { id: probe; preload: false; blockAllReads: true; printErrors: false }
    function readNow(path: string): string { probe.path = path; probe.reload(); return String(probe.text() ?? ""); }
    readonly property string statePath: `${Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state"}/nexusos/setups.json`
    function isObject(v: var): bool { return v !== null && typeof v === "object" && !Array.isArray(v); }
    SafeFile { // damaged: the last good copy, else the next save would forget what was changed in every setup
        id: stateFile
        label: "desktop setups"
        path: root.statePath
        check: text => { try { const s = JSON.parse(text); return root.isObject(s) && root.isObject(s.saved ?? {}); } catch (e) { return false; } }
    }
    property var others: ({}) // keys of another version stay in the file
    function save(): void { stateFile.setText(JSON.stringify(Object.assign({}, root.others, { current: root.current, coming: root.wallComing || undefined, draft: root.draft ?? undefined, saved: root.saved })) + "\n"); }
    Component.onCompleted: {
        const dir = Quickshell.shellPath("setups"), found = [];
        let ids = [];
        try { ids = JSON.parse(root.readNow(`${dir}/list.json`)); } catch (e) { console.warn("[Setups] list.json:", e); }
        for (const id of ids) {
            const t = root.readNow(`${dir}/${id}/setup.json`);
            if (t === "") continue;
            try { found.push(Object.assign(JSON.parse(t), { id: id })); } catch (e) { console.warn("[Setups]", id, e); }
        }
        root.builtin = found;
        try {
            stateFile.load();
            const s = JSON.parse(stateFile.text() || "{}");
            root.others = s;
            const kept = {};
            for (const id in s.saved ?? {}) if (root.isObject(s.saved[id])) kept[id] = s.saved[id];
            root.saved = kept;
            if (root.isObject(s.draft?.mix)) root.draft = { mix: s.draft.mix, from: String(s.draft.from ?? root.base) };
            if (/^my-[a-z0-9-]+$/.test(s.current ?? "")) { // the others follow with refresh()
                const t = root.readNow(`${root.ownDir}/${s.current}/setup.json`);
                try { if (t !== "") root.mine = [Object.assign(JSON.parse(t), { id: s.current })]; } catch (e) { console.warn("[Setups]", s.current, e); }
            }
            if (root.list.some(q => q.id === s.current)) root.current = s.current;
            else if (s.current && s.current !== root.base) root.lost = true;
            if (!root.lost && typeof s.coming === "string") root.wallComing = s.coming;
        } catch (e) { console.warn("[Setups] setups.json:", e); }
        probe.path = "";
        root.resumeWall();
        root.refresh();
    }

    IpcHandler {
        target: "setups"
        function list(): string { return JSON.stringify([root.base, ...root.list.map(s => s.id)]); }
        function current(): string { return root.current; }
        function apply(id: string): string { return root.apply(id); }
        function reset(): string { return root.reset(); }
        function mix(): string { return JSON.stringify(root.mix); }
        function take(place: string, id: string): string { return root.take(place, id); }
        function dropMix(): void { root.dropDraft(); }
        function toggle(): void { GlobalStates.setupSwitcherOpen = !GlobalStates.setupSwitcherOpen; }
        function save(name: string): string { return root.keep(name); }
        function update(): string { return root.update(); }
        function rename(id: string, name: string): string { return root.rename(id, name); }
        function remove(id: string): string { return root.remove(id); }
        function share(id: string, folder: string, wallpaper: bool): string { return root.share(id, folder, false, wallpaper); }
        function add(file: string): string { return root.add(file); }
    }
}
