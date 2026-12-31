pragma ComponentBehavior: Bound
import qs
import qs.services
import qs.services.core
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.modules.common.motion
import qs.modules.ii.dock.preview
import QtQuick
import QtQuick.Effects
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.services.perfcount
import qs.modules.common.act
import qs.modules.common.themeicons
import qs.modules.ii.background.widgets.place
import "pick.js" as Pick
import "room.js" as Room

/**
 * macOS-style dock: flat box, optional cosine magnification anchored at the cursor (off by default),
 * running dots, minimized windows, launch bounce, drag-to-reorder, smart auto-hide.
 */
Scope {
    id: root

    // ---------------------------------------------------------------- options
    readonly property real nominalIconSize: Math.round(Math.max(32, Math.min(104, (Config.options?.dock.height ?? 60) * 56 / 60)))
    // macOS: the Dock shrinks its icons once it fills the screen: with many apps or minimized windows the
    // dock fits the narrowest screen it is on instead of running off both edges
    // (in icon units: slot 1.05, separator 0.3, side pads 0.22; `items` never reads iconSize, so no binding loop)
    readonly property real iconSize: {
        let apps = 0, seps = 0;
        for (const it of root.items) { if (it.kind === "sep") seps++; else apps++; }
        const ws = (Screens.screens ?? []).map(s => s.width).filter(w => w > 0);
        const avail = (ws.length > 0 ? Math.min(...ws) : 1920) - 2 * root.screenMargin - 16;
        const fit = Math.floor(avail / (apps * 1.05 + seps * 0.3 + 0.22));
        return Math.max(24, Math.min(root.nominalIconSize, fit));
    }
    readonly property real maxScale: Math.max(1, Math.min(2.2, Config.options?.dock.magnification ?? 1))
    readonly property bool visibleByDefault: Config.options?.dock.pinnedOnStartup ?? true
    readonly property bool smartHide: Config.options?.dock.smartHide ?? true
    readonly property bool hoverToReveal: Config.options?.dock.hoverToReveal ?? true
    readonly property real revealStrip: Math.max(1, Config.options?.dock.hoverRegionHeight ?? 2)

    // ------------------------------------------------------- base geometry
    readonly property real slotWidth: iconSize + Math.round(iconSize * 0.05)
    readonly property real sepWidth: Math.round(iconSize * 0.3)
    readonly property real sidePad: Math.round(iconSize * 0.11)
    readonly property real topPad: Math.round(iconSize * 0.12)
    readonly property real bottomPad: Math.round(iconSize * 0.16)
    readonly property real glassHeight: iconSize + topPad + bottomPad
    readonly property real glassRadius: Appearance.rounding.windowRounding
    readonly property real screenMargin: 8
    readonly property int iconPixels: Math.ceil(iconSize * maxScale)

    // ------------------------------------------------------------------ colours
    // opaque, like the Settings window (no glass): theme roles only, so light / dark and every
    // palette follow the shell theme. Surface = surfaceContainerLow (as the Dashboard panel), border = card border.
    readonly property bool dark: Appearance.m3colors.darkmode
    readonly property color accent: Appearance.colors.colPrimary
    readonly property color glassColor: Appearance.m3colors.m3surfaceContainerLow
    readonly property color glassBorder: Appearance.colors.colCardBorder
    readonly property color labelColor: Appearance.m3colors.m3surfaceContainerHigh
    readonly property color dotColor: Appearance.colors.colOnLayer0

    // --------------------------------------------------------------------- data
    function keyFor(appId) {
        return (appId ?? "").toLowerCase();
    }
    function addressOf(toplevel) {
        const a = toplevel?.HyprlandToplevel?.address;
        return a ? `0x${a}` : "";
    }

    readonly property var pinnedIds: Config.options?.dock.pinnedApps ?? []

    // Running apps keyed by lower-case app id, in first-seen order
    readonly property var running: {
        const map = {};
        const order = [];
        for (const t of ToplevelManager.toplevels.values) {
            if (!t.appId || AppSearch.ignored(t.appId))
                continue;
            const k = root.keyFor(t.appId);
            if (!map[k]) {
                map[k] = {
                    appId: t.appId,
                    toplevels: []
                };
                order.push(k);
            }
            map[k].toplevels.push(t);
        }
        return {
            map: map,
            order: order
        };
    }

    readonly property var minimized: {
        const byAddr = {};
        for (const t of ToplevelManager.toplevels.values) {
            const a = root.addressOf(t);
            if (a)
                byAddr[a] = t;
        }
        const res = [];
        for (const w of HyprlandData.windowList) {
            if (w.workspace?.name !== "special:minimized")
                continue;
            res.push({
                address: w.address,
                appId: w.class,
                title: w.title,
                toplevel: byAddr[w.address] ?? null
            });
        }
        return res;
    }

    property string previewTest: ""
    property int previewTestLive: -1
    signal previewQuery(var out)
    function previewStates() { const out = []; previewQuery(out); return out; }

    // Drag state (only one drag at a time across screens)
    property string dragKey: ""
    property int dragTarget: 0
    property bool dragOut: false
    property bool dragPin: false    // a running app that is not pinned is held over the pinned ones: it lands there

    readonly property var items: {
        const res = [];
        const seen = {};
        const pins = [];
        for (const id of root.pinnedIds) {
            const k = root.keyFor(id);
            if (seen[k])
                continue;
            seen[k] = true;
            pins.push({
                key: "app:" + k,
                kind: "app",
                appKey: k,
                appId: root.running.map[k]?.appId ?? id,
                pinned: true
            });
        }
        if (root.dragKey.length > 0) {
            const from = pins.findIndex(p => p.key === root.dragKey);
            if (from >= 0) {
                const it = pins.splice(from, 1)[0];
                if (!root.dragOut)
                    pins.splice(Math.max(0, Math.min(pins.length, root.dragTarget)), 0, it);
            } else if (root.dragPin && root.running.map[root.dragKey.slice(4)]) {
                const k = root.dragKey.slice(4);
                seen[k] = true;
                pins.splice(Math.max(0, Math.min(pins.length, root.dragTarget)), 0, { key: root.dragKey, kind: "app", appKey: k, appId: root.running.map[k].appId, pinned: true });
            }
        }
        for (const p of pins)
            res.push(p);
        const extra = root.running.order.filter(k => !seen[k]);
        if (extra.length > 0) {
            if (res.length > 0)
                res.push({
                    key: "sep:running",
                    kind: "sep"
                });
            for (const k of extra)
                res.push({
                    key: "app:" + k,
                    kind: "app",
                    appKey: k,
                    appId: root.running.map[k].appId,
                    pinned: false
                });
        }
        res.push({
            key: "sep:end",
            kind: "sep"
        });
        res.push({
            key: "launcher",
            kind: "launcher"
        });
        for (const w of root.minimized)
            res.push({
                key: "min:" + w.address,
                kind: "min",
                address: w.address,
                appId: w.appId,
                title: w.title,
                toplevel: w.toplevel
            });
        res.push({
            key: "trash",
            kind: "trash"
        });
        if (Config.options?.dock.showDesktop ?? true)
            res.push({
                key: "desktop",
                kind: "desktop"
            });
        return res;
    }

    readonly property var itemByKey: {
        const m = {};
        for (const it of root.items)
            m[it.key] = it;
        return m;
    }

    function slotW(it) {
        return it.kind === "sep" ? root.sepWidth : root.slotWidth;
    }

    // Base (unmagnified) centres relative to the content's left edge
    readonly property var layout: {
        const centers = {};
        let x = 0;
        for (const it of root.items) {
            const w = root.slotW(it);
            centers[it.key] = x + w / 2;
            x += w;
        }
        return {
            centers: centers,
            keys: root.items.map(it => it.key), // the icon row is made from these: a new icon's place is known before it is made
            width: x + 2 * root.sidePad
        };
    }

    function labelFor(it) {
        if (!it)
            return "";
        switch (it.kind) {
        case "app":
            return DesktopEntries.heuristicLookup(it.appId)?.name ?? it.appId;
        case "min":
            return it.title || (DesktopEntries.heuristicLookup(it.appId)?.name ?? it.appId);
        case "launcher":
            return Translation.tr("Applications");
        case "trash":
            return Translation.tr("Trash");
        case "desktop":
            return Translation.tr("Show desktop");
        }
        return "";
    }

    // Full-colour icons resolved like a freedesktop icon lookup over the GTK icon theme (NexusOS → Papirus) and
    // its Inherits chain down to hicolor and /usr/share/pixmaps: scalable first, then the largest bitmap.
    // The index stays one text ("\n/folder\nname.svg\nother.png\n/folder2..."): a JS map of 15 000 paths took several MB.
    // A name occurs once; lookups are remembered in iconHits.
    property string iconIndexText: ""
    property var iconHits: ({})
    function indexedIcon(name) {
        const list = root.iconIndexText;
        if (!list || !name) return "";
        const known = root.iconHits[name];
        if (known !== undefined) return known;
        let at = list.indexOf(`\n${name}.svg\n`);
        if (at < 0) at = list.indexOf(`\n${name}.png\n`);
        let path = "";
        if (at >= 0) {
            const dir = list.lastIndexOf("\n/", at) + 1;
            path = `${list.slice(dir, list.indexOf("\n", dir))}/${list.slice(at + 1, list.indexOf("\n", at + 1))}`;
        }
        root.iconHits[name] = path;
        return path;
    }
    property bool iconsReady: false
    Timer {
        // Never wait on the index for more than a moment
        running: !root.iconsReady
        interval: 1500
        onTriggered: root.iconsReady = true
    }
    // icon-theme spec order: the theme, then its Inherits chain (breadth first), hicolor LAST (it is only
    // queued once the chain is exhausted; an Inherits=hicolor is deferred, not searched early)
    readonly property string iconIndexScript: 'q="$(gsettings get org.gnome.desktop.interface icon-theme 2>/dev/null | tr -d "\'" | sed -E "s/^(NexusOS-(dark|light))-[0-9a-f]{6}$/\\1/")"; seen=" hicolor "; last=0; '
        + 'while :; do set -- $q; if [ $# -eq 0 ]; then [ $last = 1 ] && break; last=1; set -- hicolor; seen=" "; fi; t=$1; shift; q="$*"; case "$seen" in *" $t "*) continue;; esac; seen="$seen$t "; '
        + 'for b in "$HOME/.local/share/icons" "$HOME/.icons" /usr/share/icons; do d="$b/$t"; [ -f "$d/index.theme" ] || continue; '
        + 'for s in scalable 512x512 256x256 192x192 128x128 96x96 72x72 64x64 48x48; do for c in apps places devices mimetypes status categories legacy; do '
        + '[ -d "$d/$s/$c" ] && find -L "$d/$s/$c" -maxdepth 1 \\( -name "*.svg" -o -name "*.png" \\) ! -name "*-symbolic*"; done; done; '
        + 'inh=$(sed -n "s/^Inherits=//p" "$d/index.theme" | head -1 | tr "," " "); q="$q $inh"; break; done; done; '
        + 'find /usr/share/pixmaps -maxdepth 1 \\( -name "*.svg" -o -name "*.png" \\) 2>/dev/null'
    function reindexIcons() {
        iconIndex.running = false;
        iconIndex.running = true;
    }
    // only the first path per icon name leaves the shell script (the same first-wins rule as the map
    // below): Papirus + Papirus-Dark at every size listed 151 000 paths, 9.9 MB of text split in JS on every shell
    // start / reload, for 15 000 names
    Process {
        id: iconIndex
        running: true
        environment: ({ NX_FIRST: '{ n = substr($NF, 1, length($NF) - 4); if (n != "" && !(n in s)) { s[n] = 1; f = $NF; sub("/[^/]*$", ""); if ($0 != d) { d = $0; print d } print f } }' })
        command: ["sh", "-c", "{ " + root.iconIndexScript + "; } | awk -F/ \"$NX_FIRST\""]
        stdout: StdioCollector {
            onStreamFinished: {
                root.iconHits = {};
                root.iconIndexText = `\n${text}\n`;
                root.iconsReady = true;
            }
        }
    }
    // re-index when the icon theme changes, without a session-long `gsettings monitor` (7.5 MB):
    // dconf writes its user database on every settings change (inotify, no polling); then one
    // `gsettings get` compares the theme name, and only a real change re-runs the index.
    property string iconThemeName: ""
    FileView {
        path: `${Quickshell.env("HOME")}/.config/dconf/user`
        watchChanges: true
        printErrors: false
        onFileChanged: { reload(); themeCheckDelay.restart(); } // dconf replaces the file: re-arm the watch
    }
    // the NexusOS theme switch (switchwall / Settings) also re-themes the shell: check then too
    Connections {
        target: Appearance.m3colors
        function onDarkmodeChanged() { themeCheckDelay.restart(); }
    }
    Connections { // an app that was installed meanwhile brings its own icon
        target: DesktopEntries
        function onApplicationsChanged() { newApps.restart(); }
    }
    Timer { id: newApps; interval: 5000; onTriggered: root.reindexIcons() }
    IpcHandler { // scripts (the icon theme installer) can ask for a re-index: qs -c nexus ipc call dock reindexIcons
        target: "dock"
        function reindexIcons(): string { root.reindexIcons(); return "reindexing"; }
        function iconTheme(): string { return root.iconThemeName; }
        // testing aid: hover an app without a pointer ("" = leave); live = the tile under it (-1 = none)
        function preview(app: string, live: int): string { root.previewTestLive = live; root.previewTest = app ? "app:" + app.toLowerCase() : ""; return root.previewTest; }
        function previewState(): string { return JSON.stringify(root.previewStates()); }
    }
    Timer {
        id: themeCheckDelay
        interval: 400
        onTriggered: if (!themeCheck.running) themeCheck.running = true
    }
    Process {
        id: themeCheck
        command: ["gsettings", "get", "org.gnome.desktop.interface", "icon-theme"]
        stdout: StdioCollector {
            onStreamFinished: {
                const t = text.trim().replace(/^'(NexusOS-(dark|light))-[0-9a-f]{6}'$/, "'$1'"); // the tint changes no path of the index
                if (root.iconThemeName !== "" && t !== root.iconThemeName) reindexDelay.restart();
                root.iconThemeName = t;
            }
        }
    }
    Component.onCompleted: { themeCheck.running = true; root.keepOrder(); root.askPlaces(); }
    Timer {
        id: reindexDelay
        interval: 400
        onTriggered: root.reindexIcons()
    }
    function themedIcon(name, fallback) {
        if (!root.iconsReady)
            return "";
        if (name?.startsWith("/"))
            return FileUtils.fileUrl(name); // "#", "?" and "%" are part of a name
        // Only icons that exist (iconPath(.., true) is "" for a missing one): the plain call draws Qt's magenta
        // squares. With nothing left DockIcon draws a symbol.
        for (const n of [name, fallback, "application-x-executable"]) {
            if (!n) continue;
            // the tinted ones have a path per tint, so a new wallpaper's icons are drawn (and only those are drawn again)
            const p = n in ThemeIcons.tinted ? "" : root.indexedIcon(n);
            const found = p ? FileUtils.fileUrl(p) : ThemeIcons.path(n, true);
            if (found) return found;
        }
        return "";
    }
    function iconNameFor(appId) {
        const entryIcon = DesktopEntries.heuristicLookup(appId)?.icon ?? "";
        if (entryIcon.length > 0 && (entryIcon.startsWith("/") || root.indexedIcon(entryIcon) !== ""))
            return entryIcon;
        return AppSearch.guessIcon(appId);
    }
    function iconFor(appId) {
        return root.themedIcon(root.iconNameFor(appId), "application-x-executable");
    }

    // ------------------------------------------------------------ launch bounce
    property var launching: ({}) // appKey -> { until, count }

    function markLaunch(k) {
        const l = Object.assign({}, root.launching);
        l[k] = {
            until: Date.now() + 6000, // as long as starting() below: while the dot shows it, a click does not start it again
            count: root.running.map[k]?.toplevels.length ?? 0
        };
        root.launching = l;
    }
    function pruneLaunching() {
        const now = Date.now();
        let changed = false;
        const l = {};
        for (const k in root.launching) {
            const e = root.launching[k];
            if (now > e.until || (root.running.map[k]?.toplevels.length ?? 0) > e.count) {
                changed = true;
                continue;
            }
            l[k] = e;
        }
        if (changed)
            root.launching = l;
    }
    onRunningChanged: {
        for (const k in root.startedAt)
            if (root.running.map[k]) delete root.startedAt[k];
        if (Object.keys(root.launching).length > 0)
            pruneLaunching();
    }

    Timer {
        interval: 500
        repeat: true
        running: Object.keys(root.launching).length > 0
        onTriggered: root.pruneLaunching()
    }

    // ------------------------------------------------------------------ actions
    function activeWsSelector() {
        const ws = HyprlandData.activeWorkspace;
        if (!ws)
            return `"e+0"`;
        const back = /^nx-desktop-(\d+)$/.exec(ws.name ?? ""); // the desktop is shown: the one its windows are on
        return ws.id > 0 ? `${ws.id}` : back ? back[1] : `"name:${ws.name}"`;
    }

    function focusAddress(addr) {
        if (!addr)
            return;
        const w = HyprlandData.windowByAddress[addr];
        // One Lua call so the steps run in order; the pointer must not jump to the window.
        let lua = `function() local nw = hl.get_config("cursor.no_warps"); hl.config({ cursor = { no_warps = true } }); if NXDESK then NXDESK.leave() end; `;
        const min = w?.workspace?.name === "special:minimized";
        if (min) // NXMIN (when loaded) flies the window out of its icon, and moves and focuses it by itself
            lua += `if NXMIN then NXMIN.restore("${addr}") else hl.dispatch(hl.dsp.window.move({ workspace = ${root.activeWsSelector()}, follow = false, window = "address:${addr}" })); `;
        else
            lua += ActiveScreen.bringLua(addr); // a window on a screen the user can't see comes to theirs
        lua += `hl.dispatch(hl.dsp.focus({ window = "address:${addr}" })); hl.dispatch(hl.dsp.window.bring_to_top()); `;
        if (min)
            lua += `end; `;
        else
            lua += `hl.dispatch(${root.inReach(addr)}); `;
        lua += `hl.config({ cursor = { no_warps = nw } }) end`;
        Hyprland.dispatch(lua);
    }

    // a window whose title bar cannot be reached comes back to where it can (mission/snap/SnapOverlay.qml)
    function inReach(addr) { return `hl.dsp.event("snap:reach,${addr}")`; }

    function isMinimizedAddr(addr) {
        return HyprlandData.windowByAddress[addr]?.workspace?.name === "special:minimized";
    }

    // A second click within this time belongs to the first one: a double click on an icon is one wish, not two
    readonly property int sameClick: 400
    property var lastClick: ({ key: "", at: 0 })
    function activateApp(appKey, appId) {
        const now = Date.now(), again = root.lastClick.key === appKey && now - root.lastClick.at < root.sameClick;
        root.lastClick = { key: appKey, at: now };
        if (again)
            return;
        const tl = root.running.map[appKey]?.toplevels ?? [];
        if (tl.length === 0) {
            if (!root.starting(appKey)) // still coming up: more clicks do not start more of them
                root.launch(appKey, appId);
            return;
        }
        const wins = tl.map(t => {
            const addr = root.addressOf(t);
            return { addr: addr, hist: HyprlandData.windowByAddress[addr]?.focusHistoryID ?? 999, min: root.isMinimizedAddr(addr), active: t.activated };
        }), next = Pick.pick(wins), front = wins.find(w => w.active);
        if (next)
            root.focusAddress(next);
        else if (front) // the only one, and in front already
            Hyprland.dispatch(root.inReach(front.addr));
    }

    // started here and no window yet; after 6 s a click may try again (it may have failed)
    property var startedAt: ({})
    function starting(appKey) { return Math.abs(Date.now() - (root.startedAt[appKey] ?? 0)) < 6000; }

    function launch(appKey, appId) {
        const entry = DesktopEntries.heuristicLookup(appId);
        if (!entry) { // pinned, and removed since: a click must not look like nothing
            if (DesktopEntries.applications.values.length > 0) // the list itself is read
                Act.say(Translation.tr("Couldn't open %1").arg(appId), Translation.tr("The app isn't installed any more. Right-click its icon to unpin it."));
            return;
        }
        root.startedAt[appKey] = Date.now();
        root.markLaunch(appKey);
        root.start(entry, entry);
    }

    // execute() leaves out "Terminal=true": an app for the terminal (btop, micro) ended at once, unseen
    function start(entry, action) {
        if (entry.runInTerminal)
            Act.launch(["xdg-terminal-exec"].concat(action.command), Translation.tr("Couldn't open %1").arg(entry.name));
        else if (entry.workingDirectory || action.command.length === 0)
            action.execute();
        else // execute() says nothing when the program is not there
            Act.launch(action.command, Translation.tr("Couldn't open %1").arg(entry.name));
    }

    function newWindowAction(appId) {
        const entry = DesktopEntries.heuristicLookup(appId);
        if (!entry)
            return null;
        return (entry.actions ?? []).find(a => /^new[-_]?window$/i.test(a.id ?? "")) ?? entry;
    }

    function newWindow(appId) {
        const action = root.newWindowAction(appId);
        if (action) root.start(DesktopEntries.heuristicLookup(appId), action);
        else Act.say(Translation.tr("Couldn't open %1").arg(appId), Translation.tr("It isn't in the list of apps."));
    }

    function isPinned(appKey) {
        return root.pinnedIds.some(id => root.keyFor(id) === appKey);
    }

    function setPinned(appId, pin) {
        const k = root.keyFor(appId);
        const cur = Config.options.dock.pinnedApps;
        if (pin) {
            if (!cur.some(id => root.keyFor(id) === k))
                Config.options.dock.pinnedApps = cur.concat([appId]);
        } else {
            Config.options.dock.pinnedApps = cur.filter(id => root.keyFor(id) !== k);
        }
    }

    function unpinKey(appKey) {
        Config.options.dock.pinnedApps = Config.options.dock.pinnedApps.filter(id => root.keyFor(id) !== appKey);
    }

    function movePinned(appKey, target) {
        const ids = [];
        const seen = {};
        for (const id of Config.options.dock.pinnedApps) {
            const k = root.keyFor(id);
            if (seen[k])
                continue;
            seen[k] = true;
            ids.push(id);
        }
        const from = ids.findIndex(id => root.keyFor(id) === appKey);
        if (from < 0)
            return;
        const moved = ids.splice(from, 1)[0];
        ids.splice(Math.max(0, Math.min(ids.length, target)), 0, moved);
        Config.options.dock.pinnedApps = ids;
    }

    // pin an app at a place (a running app dragged to the left, an app file dropped there)
    function pinAt(appId, target) {
        const k = root.keyFor(appId);
        const seen = {};
        const ids = Config.options.dock.pinnedApps.filter(id => { const x = root.keyFor(id); if (x === k || seen[x]) return false; seen[x] = true; return true; });
        ids.splice(Math.max(0, Math.min(ids.length, target)), 0, appId);
        Config.options.dock.pinnedApps = ids;
    }

    // ------------------------------------------------------- things dropped on an icon
    // what an icon does with what is held over it: "open" | "trash" | "pin" | "" (nothing: the pointer says so)
    function dropAction(it, urls) {
        if (!it || urls.length === 0) return "";
        if (it.kind === "trash") return urls.every(u => `${u}`.startsWith("file://")) ? "trash" : "";
        if (it.kind !== "app") return "";
        // only apps of the app list: another .desktop file would become an icon that opens nothing
        if (urls.every(u => `${u}`.startsWith("file://") && `${u}`.endsWith(".desktop"))) return urls.every(u => DesktopEntries.byId(root.idOf(u))) ? "pin" : "";
        const e = DesktopEntries.heuristicLookup(it.appId);
        return e && /%[fFuU]/.test(e.execString) ? "open" : "";
    }
    function idOf(url) {
        let name = `${url}`.split("/").pop();
        try { name = decodeURIComponent(name); } catch (e) {} // a name that is not UTF-8
        return name.replace(/\.desktop$/, "");
    }
    function dropOn(it, urls, target) {
        const list = urls.map(u => `${u}`), act = root.dropAction(it, list);
        if (act === "trash") // by address, so that names with spaces or a leading dash are safe
            Act.run(["gio", "trash"].concat(list), Translation.tr("Couldn't move it to the Trash"));
        else if (act === "open") {
            const e = DesktopEntries.heuristicLookup(it.appId);
            root.markLaunch(it.appKey);
            Act.launch(["gtk-launch", e.id].concat(list), Translation.tr("Couldn't open it with %1").arg(root.labelFor(it)));
        } else if (act === "pin") {
            const ids = list.map(u => root.idOf(u)), keys = ids.map(id => root.keyFor(id));
            // one that is pinned to the left of the gap leaves its place first
            const others = l => l.filter(id => !keys.includes(root.keyFor(id))), pins = Config.options.dock.pinnedApps;
            const at = others(pins.slice(0, target)).length;
            Config.options.dock.pinnedApps = others(pins);
            ids.forEach((id, i) => root.pinAt(id, at + i));
        }
        return act;
    }

    // Applications button: Spotlight in all-apps mode (separate shell, qs -c spotlight)
    function openAppsLauncher() {
        Hyprland.dispatch(`hl.dsp.global("spotlight:apps")`);
    }

    // Mission Control (separate shell, qs -c mission): every window at once
    function openMission() {
        Hyprland.dispatch(`hl.dsp.event("mc:toggle")`);
    }

    // Show desktop: custom/showdesktop.lua (hides every window; again: brings them back as they were)
    readonly property bool desktopShown: (Hyprland.focusedWorkspace?.name ?? "").startsWith("nx-desktop-")
    function toggleDesktop() {
        Act.run([`${Quickshell.env("HOME")}/.local/bin/nexus-show-desktop`], Translation.tr("Couldn't show the desktop"));
    }

    function moveAppTo(appKey, ws) {
        let lua = "function() ";
        for (const t of (root.running.map[appKey]?.toplevels ?? []))
            lua += `hl.dispatch(hl.dsp.window.move({ workspace = ${ws}, follow = false, window = "address:${root.addressOf(t)}" })); `;
        Hyprland.dispatch(lua + "end");
    }

    function quitApp(appKey) {
        WindowClosings.expect();
        for (const t of (root.running.map[appKey]?.toplevels ?? []))
            t.close();
    }

    readonly property string trashDir: `${Quickshell.env("HOME")}/.local/share/Trash/files`
    FolderListModel {
        id: trashModel
        folder: "file://" + root.trashDir
        showHidden: true
        showDirs: true
        showDotAndDotDot: false
    }
    Process { // before the first thing is thrown away there is no such folder: the model then lists the shell's own one, for ever
        running: true
        command: ["sh", "-c", '[ -d "$1/files" ] && exit 1; umask 077; mkdir -p "$1/files" "$1/info"', "nexus", root.trashDir.replace(/\/files$/, "")]
        onExited: code => { if (code === 0) { trashModel.folder = "file:///"; trashModel.folder = "file://" + root.trashDir; } }
    }
    readonly property bool trashFull: trashModel.count > 0

    function openTrash() {
        Act.run(["gio", "open", "trash:///"], Translation.tr("Couldn't open the Trash"));
    }
    // "Empty trash" deleted everything at once with no question and no feedback. Now Nautilus' own
    // "Empty all items from Trash?" dialog asks first (org.gnome.Nautilus.FileOperations2.EmptyTrash with
    // ask_confirmation = true: the call Dash to Dock's trash icon makes, micheleg/dash-to-dock locations.js).
    function emptyTrash() {
        Act.run(["gdbus", "call", "--session", "--dest", "org.gnome.Nautilus",
            "--object-path", "/org/gnome/Nautilus/FileOperations2",
            "--method", "org.gnome.Nautilus.FileOperations2.EmptyTrash", "true", "{}"], Translation.tr("The Trash was not emptied"));
    }

    // ------------------------------------------------------- icon places for the minimize animation
    // $XDG_RUNTIME_DIR/nexus-dock-icons.json: where each icon rests, in logical pixels of its screen. Written once the
    // layout has settled and only when a place changed. Read by the mission shell (minimize / restore).
    readonly property string iconPlaces: {
        const screens = {};
        for (const w of docks.instances)
            if (w.settled && w.screen) screens[w.screen.name] = w.places;
        return JSON.stringify({ screens: screens });
    }
    onIconPlacesChanged: placesDelay.restart()
    onDragKeyChanged: placesDelay.restart()
    Timer {
        id: placesDelay
        interval: 200
        onTriggered: if (root.dragKey === "") placesFile.setText(root.iconPlaces + "\n")
    }
    FileView {
        id: placesFile
        path: `${Quickshell.env("XDG_RUNTIME_DIR")}/nexus-dock-icons.json`
        preload: false
        printErrors: false
    }

    // ------------------------------------------------------- who lies where (for making room)
    // Windows and desktops in ONE answer, asked straight from Hyprland's request socket (a shell for hyprctl costs far more).
    // Which answer counts: room.js.
    property var places: null // { clients, monitors, held }
    property var drag: null // the window that is being carried: { address, cx, cy, x, y, w, h }
    property var asks: Room.asks()
    property string placesText: ""
    property int broken: 0 // answers in a row that were cut off
    readonly property bool minds: !root.visibleByDefault || root.smartHide
    onMindsChanged: root.askPlaces()
    function askPlaces() { if (root.minds && Room.start(root.asks)) placesSocket.connected = true; }
    function placesCame(text) {
        if (!Room.arrived(root.asks)) return root.askPlaces();
        const p = Room.parse(text);
        root.broken = p ? 0 : root.broken + 1;
        if (!p && root.broken < 4) return root.askPlaces(); // cut off: the event still waits for its answer
        if (!p || (text === root.placesText && !root.places?.held)) return;
        root.placesText = text;
        if (root.drag) p.held = root.places?.held;
        root.places = p;
    }
    Socket {
        id: placesSocket
        property string buf: ""
        path: `${Quickshell.env("XDG_RUNTIME_DIR")}/hypr/${Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE")}/.socket.sock`
        parser: SplitParser {
            splitMarker: ""
            onRead: data => placesSocket.buf += data
        }
        onConnectedChanged: {
            if (connected) {
                buf = "";
                write("[[BATCH]]j/clients;j/monitors");
                flush();
            } else if (root.asks.busy)
                Qt.callLater(root.placesCame, buf);
        }
        onError: e => { if (e !== 1 && !connected) root.asks.busy = false; } // 1 = the normal end of a reply; else the next event or look asks again
    }
    Timer { running: placesSocket.connected; interval: 2000; onTriggered: placesSocket.connected = false } // an answer that never ends
    Connections {
        target: HyprlandData
        enabled: root.minds
        property string shape: ""
        function onWindowListChanged() { // a window that moved without an event of its own; a new title alone asks nothing
            const now = HyprlandData.windowList.map(w => [w.address, w.at, w.size, w.fullscreen, w.workspace?.id].join()).join(";");
            if (now !== shape) { shape = now; root.askPlaces(); }
        }
    }
    Connections {
        target: Hyprland
        enabled: root.minds
        function onRawEvent(ev) {
            // a window carried with the mouse: the snapdrag plugin tells every step
            if (ev.name === "snapdrag") {
                const a = ev.data.split(",");
                if (a[0] === "begin" && a.length >= 9)
                    root.drag = { address: a[1], cx: +a[2], cy: +a[3], x: +a[4], y: +a[5], w: +a[6], h: +a[7] };
                else if (a[0] === "move" && root.drag && root.places) {
                    const d = root.drag;
                    root.places = Object.assign({}, root.places, { held: { address: d.address, at: [d.x + (+a[1] - d.cx), d.y + (+a[2] - d.cy)], size: [d.w, d.h] } });
                } else if (a[0] === "end") {
                    root.drag = null;
                    snapLook.restart();
                }
            }
            if (Room.counts(ev.name, ev.data) && Room.event(root.asks)) placesSocket.connected = true;
        }
    }
    Timer { id: snapLook; interval: 450; onTriggered: root.askPlaces() } // the snap overlay can place the window after the drop, without an event

    // The wallpaper and the widgets are on the layer the resting Dock goes to, and the wallpaper comes back to it after every
    // unlock: this rule keeps the Dock above them, whoever came last.
    property bool ordered: false
    function keepOrder() {
        Hyprland.dispatch(`function() hl.layer_rule({ name = "nexus-dock-order", match = { namespace = "^quickshell:dock$" }, order = -1 }) end`);
        orderDelay.restart();
    }
    Timer { id: orderDelay; running: true; interval: 600; onTriggered: root.ordered = true }
    Connections {
        target: Hyprland
        function onRawEvent(ev) { if (ev.name === "configreloaded") { root.ordered = false; root.keepOrder(); } }
    }

    // ------------------------------------------------------------------ windows
    Variants {
        id: docks
        // every display by default; "Primary only" (Settings → Displays) = the primary display
        // (the one notifications use), falling back to the built-in panel
        model: {
            const screens = Screens.screens; // no FALLBACK/zero-size screens (quickshell#919)
            if ((Config.options?.dock.showOn ?? "all") !== "primary" || screens.length < 2)
                return screens;
            // Remote Desktop screens always keep their dock: the remote user has no other one
            const remote = screens.filter(s => ActiveScreen.isRemote(s.name));
            const mon = Config.options?.notifications?.monitor;
            const hit = screens.filter(s => mon?.enable && s.name === mon.name);
            if (hit.length > 0)
                return hit.concat(remote.filter(s => !hit.includes(s)));
            const internal = screens.filter(s => ActiveScreen.isInternal(s.name));
            return (internal.length > 0 ? [internal[0]] : [screens[0]]).concat(remote.filter(s => !internal.includes(s) && s !== screens[0]));
        }

        PanelWindow {
            id: win
            required property var modelData
            screen: modelData
            visible: !GlobalStates.screenLocked

            WlrLayershell.namespace: "quickshell:dock"
            FrameTap { name: "dock" } // per-window frame counter (no connection unless perfProbe runs)
            // A menu of a window that hangs down over the Dock is in front of it and gets the clicks, as on macOS, KDE and GNOME:
            // at rest, with no window in its place, the Dock stands under the windows. In use, or where a window reaches it,
            // it is on top. (Hyprland draws the menus of windows under everything on the top layer.)
            readonly property bool resting: root.ordered && !hidden && hideProgress === 0 && !wantHidden && !overlapped && !engaged
            WlrLayershell.layer: resting ? WlrLayer.Bottom : WlrLayer.Top
            WlrLayershell.keyboardFocus: menu.open || hand.active /* for Esc */ ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
            exclusionMode: ExclusionMode.Ignore
            exclusiveZone: 0
            color: "transparent"
            anchors {
                bottom: true
                left: true
                right: true
            }
            // a bar along the bottom: the Dock stands on it. One that hides stays at the edge, where the pointer calls it back in front of the bar
            readonly property real raised: win.wantHidden ? 0 : win.barRoom
            readonly property real barRoom: {
                const bar = Config.options.bar, only = bar.screenList ?? [];
                const there = GlobalStates.barOpen && bar.bottom && !bar.vertical && !bar.autoHide.enable;
                return there && (only.length === 0 || only.includes(win.screen?.name)) ? Appearance.sizes.barHeight : 0;
            }
            margins.bottom: win.raised
            implicitHeight: 440

            signal dropped(string key, real x, real y)

            // -------------------------------------------------- base placement
            readonly property real baseLeft: (width - root.layout.width) / 2 + hold
            // The dock grows from its middle when a program opens or closes: under the pointer that puts another icon where
            // the hand is about to click. So while the pointer is on the dock, the icon under it stays where it is.
            property real hold: 0
            property var lastLayout: root.layout
            readonly property bool pointed: hoverArea.containsMouse
            onPointedChanged: if (!pointed) hold = 0
            Connections {
                target: root
                function onLayoutChanged() {
                    const old = win.lastLayout, now = root.layout, key = win.lastHoverKey;
                    win.lastLayout = now;
                    if (!win.pointed || root.dragKey !== "" || old.centers[key] === undefined || now.centers[key] === undefined) return;
                    // only when one came or went: an icon that was dragged and goes home changes places, and nothing else may move then
                    const own = l => l.keys.filter(k => !k.startsWith("sep:")).sort().join("\n");
                    if (own(old) === own(now)) return;
                    const free = Math.max(0, (win.width - now.width) / 2); // never over the edge of the screen
                    win.hold = Math.max(-free, Math.min(free, win.hold + (old.centers[key] - old.width / 2) - (now.centers[key] - now.width / 2)));
                }
            }
            property string lastHoverKey: ""
            onHoverKeyChanged: if (hoverKey !== "") lastHoverKey = hoverKey
            readonly property real contentLeft: baseLeft + root.sidePad
            property real animLeft: baseLeft
            property real animRight: baseLeft + root.layout.width
            // Layout animations start once the surface has its real size
            property bool settled: false
            Timer {
                running: win.width > 0 && !win.settled
                interval: 250
                onTriggered: win.settled = true
            }
            // dock motion on the shared tokens (Motion speed + Reduce motion apply)
            Behavior on animLeft {
                enabled: win.settled
                Anim { type: Anim.DefaultSpatial }
            }
            Behavior on animRight {
                enabled: win.settled
                Anim { type: Anim.DefaultSpatial }
            }
            readonly property real glassBottom: height - root.screenMargin
            readonly property real glassTop: glassBottom - root.glassHeight
            readonly property real iconBottom: glassBottom - root.bottomPad
            readonly property var places: {
                const top = (screen?.height ?? 0) - win.raised - height + iconBottom - root.iconSize;
                const at = c => [Math.round(contentLeft + c - root.iconSize / 2), Math.round(top), root.iconSize, root.iconSize];
                const apps = {}, windows = {};
                for (const it of root.items) {
                    if (it.kind === "app") apps[it.appKey] = at(root.layout.centers[it.key]);
                    else if (it.kind === "min") windows[it.address] = at(root.layout.centers[it.key]);
                }
                // the next minimized window lands before the trash; the centred dock grows half a slot to each side
                return { side: "bottom", shown: !hidden, apps: apps, windows: windows, fallback: at(root.layout.centers["trash"] - root.slotWidth / 2) };
            }

            // ---------------------------------------------------- magnification
            property real mx: width / 2
            readonly property bool magnifyOn: root.maxScale > 1.001 && pointerOn && !menu.open && !win.hidden
            property real amp: magnifyOn ? 1 : 0
            Behavior on amp {
                id: ampMove
                Anim { type: ampMove.targetValue === 1 ? Anim.EmphasizedDecel : Anim.EmphasizedAccel; baseDuration: ampMove.targetValue === 1 ? 200 : 260 }
            }
            readonly property real range: root.iconSize * 2.6
            readonly property real gain: (root.maxScale - 1) * amp

            // Fisheye mapping anchored at the cursor: the point under the pointer never moves,
            // content expands outward by the integral of the raised-cosine scale profile.
            function mapX(x) {
                if (gain <= 0)
                    return x;
                const r = range;
                const u = x - mx;
                let g;
                if (u >= r)
                    g = r / 2;
                else if (u <= -r)
                    g = -r / 2;
                else
                    g = (u + r / Math.PI * Math.sin(Math.PI * u / r)) / 2;
                return x + gain * g;
            }
            function scaleAt(x) {
                const u = Math.abs(x - mx);
                if (gain <= 0 || u >= range)
                    return 1;
                return 1 + gain * (1 + Math.cos(Math.PI * u / range)) / 2;
            }

            readonly property string hoverKey: {
                if (!hoverArea.containsMouse || root.dragKey.length > 0 || win.hidden)
                    return "";
                if (hoverArea.mouseY < hitArea.y) // rested on the menu that has just closed: no "leave" comes for that
                    return "";
                for (const it of root.items) {
                    if (it.kind === "sep")
                        continue;
                    const c = contentLeft + root.layout.centers[it.key];
                    const w = root.slotW(it);
                    if (mx >= mapX(c - w / 2) && mx < mapX(c + w / 2))
                        return it.key;
                }
                return "";
            }
            // the icon under something dragged here from a program (hoverArea gets no pointer meanwhile)
            readonly property string fileKey: filesOver.containsDrag ? win.keyAt(filesOver.drag.x) : ""
            readonly property string fileAction: win.fileKey ? root.dropAction(root.itemByKey[win.fileKey], filesOver.urls) : ""
            function keyAt(x) {
                for (const it of root.items) {
                    if (it.kind === "sep") continue;
                    const c = contentLeft + root.layout.centers[it.key], w = root.slotW(it);
                    if (x >= c - w / 2 && x < c + w / 2) return it.key;
                }
                return "";
            }
            readonly property string pressedKey: hoverArea.pressed && root.dragKey.length === 0 && hoverArea.pressKey === hoverKey ? hoverKey : ""

            // -------------------------------------------------------- auto-hide
            readonly property var seen: Room.seen(root.places, win.screen?.name)
            readonly property bool overlapped: {
                const s = win.screen;
                if (!s)
                    return false;
                const l = s.x + (s.width - root.layout.width) / 2, b = s.y + s.height - win.barRoom; // not raised: that one follows from this
                return Room.covered(seen, { l: l, r: l + root.layout.width, t: b - root.screenMargin - root.glassHeight, b: b });
            }
            readonly property bool wantHidden: root.visibleByDefault ? (root.smartHide && overlapped) : (root.hoverToReveal || seen.length > 0)
            // on the Dock itself: after its menu closes under a resting pointer no "leave" comes, and containsMouse stays true
            // (measured from the largest size the Dock takes, not from hitArea: that one follows the pointer itself)
            readonly property bool pointerOn: hoverArea.containsMouse && (hitArea.grabbing || hoverArea.mouseY >= glassTop - root.iconSize * (root.maxScale - 1))
            readonly property bool engaged: pointerOn || hoverArea.pressed || menu.open || previewOpen || root.dragKey.length > 0 || filesOver.containsDrag
            readonly property bool previewOpen: preview.item?.open ?? false
            readonly property real inputTop: hitArea.y // where the dock itself starts taking the pointer
            property bool hidden: false

            // A window that takes its place: the Dock leaves with it, at once. The pointer that leaves the Dock: it waits a
            // moment, so slipping off the edge does not take it away (that wait used to hold up the windows as well).
            function reevaluate(linger) {
                if (!wantHidden || engaged) {
                    hideTimer.stop();
                    hidden = false;
                } else if (!hidden && !hideTimer.running) {
                    if (linger) hideTimer.restart();
                    else hidden = true;
                }
            }
            onWantHiddenChanged: reevaluate(false)
            onEngagedChanged: reevaluate(true)
            Component.onCompleted: hidden = wantHidden && !engaged
            Timer {
                id: hideTimer
                interval: 380
                onTriggered: win.hidden = win.wantHidden && !win.engaged
            }

            // arrive after an unlock (GlobalStates.justUnlocked), a beat after the bar
            property real unlockDrop: 0
            Connections {
                target: GlobalStates
                function onJustUnlocked() {
                    win.unlockDrop = root.glassHeight + root.screenMargin + 28;
                    unlockArriveAnim.restart();
                }
            }
            SequentialAnimation {
                id: unlockArriveAnim
                PauseAnimation { duration: Appearance.animation.motion.scaled(60) }
                Anim { target: win; property: "unlockDrop"; to: 0; type: Anim.EmphasizedDecel; baseDuration: 320 }
            }

            property real hideProgress: hidden ? 1 : 0
            Behavior on hideProgress {
                id: hideMove // targetValue is set before the animation starts; win.hidden could still give the other direction's curve
                Anim { type: hideMove.targetValue === 1 ? Anim.EmphasizedAccel : Anim.EmphasizedDecel; baseDuration: hideMove.targetValue === 1 ? 200 : 260 }
            }

            // Geometry changes that send no event at all (border resizes, keyboard moves of floating windows): a slow look
            Timer {
                interval: 2500
                repeat: true
                running: win.visible && root.visibleByDefault && root.smartHide && win.seen.length > 0 && !win.engaged && root.drag === null && HyprlandData.screensOn
                onTriggered: root.askPlaces()
            }

            // ------------------------------------------------------- input mask
            mask: Region {
                item: hitArea
                Region {
                    item: menuHit
                }
                Region {
                    item: preview.item?.hitItem ?? null
                }
            }
            Item {
                id: hitArea
                readonly property real leftEdge: win.mapX(win.animLeft)
                readonly property real rightEdge: win.mapX(win.animRight)
                readonly property real extra: root.iconSize * (root.maxScale - 1) * win.amp
                // While a button is held (possible drag) the whole surface takes input so the
                // pointer is never lost above the dock.
                readonly property bool grabbing: hoverArea.pressed || root.dragKey.length > 0
                x: grabbing ? 0 : win.hidden ? win.baseLeft : leftEdge
                width: grabbing ? win.width : win.hidden ? (root.hoverToReveal ? root.layout.width : 0) : rightEdge - leftEdge
                y: grabbing ? 0 : win.hidden ? win.height - root.revealStrip : win.glassTop - extra
                height: win.height - y
            }
            Item {
                id: menuHit
                x: menu.x
                y: menu.y
                width: menu.open ? menu.width : 0
                height: menu.open ? menu.height : 0
            }

            // ------------------------------------------------------- pointer
            // The carried icon keeps the point it was taken at (Grab.qml, as the desktop widgets). dragX / dragY: its middle.
            property real dragX: 0
            property real dragY: 0
            property real gripX: 0
            property real gripY: 0
            function follow() {
                win.dragX = hand.px - win.gripX;
                win.dragY = hand.py - win.gripY;
                const held = root.dragKey.slice(4), own = root.isPinned(held);
                // up and away, or onto the Trash: off the dock. A little room on both sides, so that a trembling hand does not make it flicker
                const c = win.contentLeft + (root.layout.centers["trash"] ?? 0), room = root.dragOut ? 10 : -10;
                const onTrash = Math.abs(hand.px - c) < root.slotWidth / 2 + room;
                const away = hand.py < win.glassTop - root.iconSize * 0.9 + room;
                const n = root.items.filter(i => i.kind === "app" && i.pinned && i.key !== root.dragKey).length;
                const at = (win.dragX - win.contentLeft) / root.slotWidth - 0.5;
                root.dragPin = !own && !away && at < n + (root.dragPin ? 0.4 : 0); // not pinned: only over the pinned ones
                root.dragOut = own ? away || onTrash : !root.dragPin;
                if (!root.dragOut) root.dragTarget = Math.max(0, Math.min(n, Math.round(at)));
            }
            function letGo() { root.dragKey = ""; root.dragOut = false; root.dragPin = false; }
            Grab {
                id: hand
                area: hoverArea
                space: hoverArea
                threshold: 6
                armed: hoverArea.pressKey.startsWith("app:") // set by onPressed below, before the grab hears of the press
                onStarted: {
                    const it = root.itemByKey[hoverArea.pressKey];
                    if (!it || root.dragKey !== "") { cancel(); return; }
                    const s = win.scaleAt(win.contentLeft + root.layout.centers[it.key]);
                    win.gripX = startX - win.mapX(win.contentLeft + root.layout.centers[it.key]);
                    win.gripY = startY - (win.iconBottom - root.iconSize * s / 2);
                    root.dragTarget = root.items.filter(i => i.kind === "app" && i.pinned).findIndex(i => i.key === it.key);
                    root.dragOut = false;
                    root.dragPin = false;
                    root.dragKey = it.key;
                }
                onMoved: if (root.dragKey !== "") win.follow()
                onDropped: {
                    const key = root.dragKey, appKey = key.slice(4);
                    if (key === "") return;
                    if (root.isPinned(appKey) && root.dragOut) {
                        poof.play(win.dragX, win.dragY, ghost.lastIt?.appId ?? appKey);
                        root.unpinKey(appKey);
                    } else {
                        if (root.dragPin) root.pinAt(ghost.lastIt?.appId ?? appKey, root.dragTarget);
                        else if (!root.dragOut) root.movePinned(appKey, root.dragTarget);
                        win.dropped(key, win.dragX, win.dragY);
                    }
                    win.letGo();
                }
                onCancelled: { // right click, Esc, pointer lost: the icon glides home
                    const key = root.dragKey;
                    if (key === "") return;
                    win.letGo();
                    win.dropped(key, win.dragX, win.dragY);
                }
            }

            MouseArea {
                id: hoverArea
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                property string pressKey: ""

                onEntered: win.mx = mouseX
                onPositionChanged: mouse => { if (!menu.open) win.mx = mouse.x; }
                onPressed: mouse => {
                    if (hand.active || hand.swallow && pressedButtons !== mouse.button) return; // another button while something is held
                    hand.swallow = false;
                    if (menu.open) {
                        menu.close();
                        pressKey = "";
                        return;
                    }
                    pressKey = win.hoverKey;
                    preview.item?.dismiss();
                }
                onCanceled: pressKey = ""
                onReleased: mouse => {
                    if (hand.active || hand.swallow) return;
                    if (pressKey.length > 0 && pressKey === win.hoverKey)
                        win.activate(pressKey, mouse.button);
                    pressKey = "";
                }
            }

            // Files, links and app files dragged here from a program: open them with the app, put them in the Trash, pin the app.
            // Resting on a running app brings its window forward, so that anything can be dropped inside (macOS, Windows, KDE).
            DropArea {
                id: filesOver
                anchors.fill: parent
                property var urls: []
                onEntered: ev => { urls = ev.hasUrls ? Array.from(ev.urls) : []; ev.accept(Qt.CopyAction); }
                onPositionChanged: ev => { if (win.fileAction !== "") ev.accept(Qt.CopyAction); else ev.accepted = false; }
                onExited: urls = []
                onDropped: ev => {
                    const it = root.itemByKey[win.keyAt(ev.x)], files = ev.hasUrls ? Array.from(ev.urls) : [];
                    const n = root.items.filter(i => i.kind === "app" && i.pinned).length;
                    if (root.dropOn(it, files, Math.max(0, Math.min(n, Math.round((ev.x - win.contentLeft) / root.slotWidth)))) !== "") ev.accept(Qt.CopyAction);
                    else ev.accepted = false;
                    urls = [];
                }
                Timer { // spring open
                    interval: 700
                    running: win.fileKey.startsWith("app:") && root.running.map[win.fileKey.slice(4)] !== undefined
                    onTriggered: { const tl = root.running.map[win.fileKey.slice(4)]?.toplevels ?? []; if (!tl.some(t => t.activated)) root.activateApp(win.fileKey.slice(4), ""); }
                }
            }

            function activate(key, button) {
                const it = root.itemByKey[key];
                if (!it)
                    return;
                if (button === Qt.RightButton) {
                    win.openMenu(it);
                    return;
                }
                if (button === Qt.MiddleButton) {
                    if (it.kind === "app")
                        root.newWindow(it.appId);
                    return;
                }
                switch (it.kind) {
                case "app":
                    root.activateApp(it.appKey, it.appId);
                    break;
                case "min":
                    root.focusAddress(it.address);
                    break;
                case "launcher":
                    root.openAppsLauncher();
                    break;
                case "trash":
                    root.openTrash();
                    break;
                case "desktop":
                    root.toggleDesktop();
                    break;
                }
            }

            function openMenu(it) {
                const entries = [];
                if (it.kind === "app") {
                    const tl = root.running.map[it.appKey]?.toplevels ?? [];
                    // every window is listed up to 10; past that 9 and a row that opens Mission Control
                    const listed = tl.length > 10 ? tl.slice(0, 9) : tl;
                    for (const t of listed) {
                        const addr = root.addressOf(t);
                        entries.push({
                            text: (root.isMinimizedAddr(addr) ? Translation.tr("Minimised") + "  ·  " : "") + (t.title || root.labelFor(it)),
                            checked: t.activated,
                            action: () => root.focusAddress(addr)
                        });
                    }
                    if (listed.length < tl.length)
                        entries.push({
                            text: Translation.tr("%1 more windows").arg(tl.length - listed.length),
                            action: () => root.openMission()
                        });
                    if (tl.length > 0)
                        entries.push({
                            separator: true
                        });
                    const entry = DesktopEntries.heuristicLookup(it.appId);
                    if (entry) {
                        entries.push({
                            text: Translation.tr("New window"),
                            action: () => root.newWindow(it.appId)
                        });
                        // the .desktop jump list ("New Private Window", "Compose", ...), as DMS
                        // Modules/Dock/DockContextMenu.qml does with desktopEntry.actions
                        for (const a of (entry.actions ?? []).slice(0, 6)) {
                            if (!a?.name || a.name.toLowerCase() === Translation.tr("New window").toLowerCase()) continue; // shown above
                            entries.push({
                                text: a.name,
                                action: () => root.start(entry, a)
                            });
                        }
                    }
                    const pinned = root.isPinned(it.appKey);
                    if (entry || pinned) // an app that is gone can still be unpinned
                        entries.push({
                            text: pinned ? Translation.tr("Unpin") : Translation.tr("Pin"),
                            action: () => root.setPinned(it.appId, !pinned)
                        });
                    if (tl.length > 0) {
                        entries.push({
                            separator: true
                        });
                        // move every window of the app to a desktop that exists (any number), or
                        // to a new one (the first free number)
                        const cur = HyprlandData.activeWorkspace?.id ?? 1;
                        const ids = (HyprlandData.workspaces ?? []).map(w => w.id).filter(n => n > 0).sort((a, b) => a - b);
                        for (const n of ids.filter(n => n !== cur).slice(0, 6))
                            entries.push({
                                text: Translation.tr("Move to desktop %1").arg(n),
                                action: () => root.moveAppTo(it.appKey, n)
                            });
                        let free = 1;
                        while (ids.includes(free)) free++;
                        entries.push({
                            text: Translation.tr("Move to new desktop"),
                            action: () => root.moveAppTo(it.appKey, free)
                        });
                        entries.push({
                            separator: true
                        });
                        entries.push({
                            text: tl.length > 1 ? Translation.tr("Close all") : Translation.tr("Close"),
                            action: () => root.quitApp(it.appKey)
                        });
                    }
                } else if (it.kind === "min") {
                    const t = it.toplevel;
                    entries.push({
                        text: Translation.tr("Restore"),
                        action: () => root.focusAddress(it.address)
                    });
                    entries.push({
                        separator: true
                    });
                    entries.push({
                        text: Translation.tr("Close"),
                        action: () => { WindowClosings.expect(); t?.close(); }
                    });
                } else if (it.kind === "trash") {
                    entries.push({
                        text: Translation.tr("Open"),
                        action: () => root.openTrash()
                    });
                    entries.push({
                        text: Translation.tr("Empty trash"),
                        enabled: root.trashFull,
                        action: () => root.emptyTrash()
                    });
                } else if (it.kind === "launcher") {
                    entries.push({
                        text: Translation.tr("Show applications"),
                        action: () => root.openAppsLauncher()
                    });
                } else if (it.kind === "desktop") {
                    entries.push({
                        text: root.desktopShown ? Translation.tr("Bring windows back") : Translation.tr("Show desktop"),
                        action: () => root.toggleDesktop()
                    });
                }
                if (entries.length === 0)
                    return;
                const c = win.contentLeft + root.layout.centers[it.key];
                menu.show(entries, c, win.glassTop - 10);
            }

            HyprlandFocusGrab {
                windows: [win]
                active: menu.open
                onCleared: menu.close()
            }

            // ---------------------------------------------------------- visuals
            Item {
                id: body
                anchors.fill: parent
                visible: win.hideProgress < 0.999
                transform: Translate {
                    y: win.hideProgress * (root.glassHeight + root.screenMargin + 28) + win.unlockDrop
                }

                // Wide, soft shadow; stays under the compositor's blur threshold so it never blurs
                RectangularShadow {
                    anchors.fill: glass
                    radius: glass.radius
                    blur: 40
                    spread: -2
                    offset: Qt.vector2d(0, 10)
                    color: Qt.alpha(Appearance.m3colors.m3shadow, root.dark ? 0.34 : 0.18)
                }

                Rectangle {
                    id: glass
                    x: hitArea.leftEdge
                    width: hitArea.rightEdge - hitArea.leftEdge
                    y: win.glassTop
                    height: root.glassHeight
                    radius: root.glassRadius
                    color: root.glassColor
                    border.width: 1
                    border.color: root.glassBorder

                }

                Repeater {
                    // only the keys: with objects made anew at every change ScriptModel gives an icon another one's place,
                    // and the last icons are thrown away and grow again
                    model: ScriptModel { values: root.layout.keys }
                    delegate: DockItem {
                        required property string modelData
                        key: modelData
                        dock: win
                        dockRoot: root
                    }
                }

                // an unpinned app that quits leaves with an exit (scale to 0 + fade)
                // where it stood, while its slot closes and the neighbours glide in, on their curve and in their time: it is
                // always as wide as the gap that is left, so no icon lies over another;
                // an icon that goes is kept, animated out and then dropped (caelestia notifications delayRemove)
                property var lastCenters: ({})
                property var leavingIcons: []
                Connections {
                    target: root
                    function onItemsChanged() {
                        const now = {};
                        for (const it of root.items) now[it.key] = true;
                        const add = [];
                        for (const k in body.lastCenters) {
                            const prev = body.lastCenters[k];
                            if (now[k] || prev.kind !== "app" || prev.pinned || root.dragKey !== "" || win.hidden || Appearance.reduceMotion) continue;
                            add.push({ key: k + "#" + Date.now(), x: prev.x, appId: prev.appId });
                        }
                        if (add.length) body.leavingIcons = body.leavingIcons.concat(add);
                        const c = {};
                        for (const it of root.items)
                            c[it.key] = { x: win.mapX(win.contentLeft + (root.layout.centers[it.key] ?? 0)), kind: it.kind, pinned: !!it.pinned, appId: it.appId ?? "" };
                        body.lastCenters = c;
                    }
                }
                Component.onCompleted: {
                    const c = {};
                    for (const it of root.items)
                        c[it.key] = { x: win.mapX(win.contentLeft + (root.layout.centers[it.key] ?? 0)), kind: it.kind, pinned: !!it.pinned, appId: it.appId ?? "" };
                    body.lastCenters = c;
                }
                Repeater {
                    model: ScriptModel { values: body.leavingIcons; objectProp: "key" }
                    delegate: DockIcon {
                        id: leavingIcon
                        required property var modelData
                        width: root.iconSize; height: root.iconSize
                        x: modelData.x - width / 2
                        y: win.iconBottom - height
                        property real gap: 1 // DockItem.baseCenter's curve; it swings past its end, a size cannot
                        scale: Math.max(0, gap)
                        restSize: root.iconSize
                        maxSize: root.iconPixels
                        dark: root.dark
                        source: root.iconFor(modelData.appId)
                        Component.onCompleted: leaveAnim.restart()
                        ParallelAnimation {
                            id: leaveAnim
                            Anim { target: leavingIcon; property: "gap"; from: 1; to: Appearance.reduceMotion ? 1 : 0; type: Anim.DefaultSpatial }
                            Anim { target: leavingIcon; property: "opacity"; from: 1; to: 0; type: Anim.FastEffects }
                            onFinished: body.leavingIcons = body.leavingIcons.filter(x => x.key !== leavingIcon.modelData.key)
                        }
                    }
                }

                // Tooltip label above the hovered icon
                Rectangle {
                    id: tooltip
                    readonly property var target: root.itemByKey[win.hoverKey || win.fileKey] ?? null
                    readonly property real centre: target ? win.contentLeft + root.layout.centers[target.key] : 0
                    property string text: ""
                    property real cx: 0
                    property real bottomY: 0
                    readonly property bool shown: target !== null && !menu.open && !win.previewOpen && settled
                    // a short rest on the icon first, so sweeping along the dock flashes no labels (this waited for
                    // the magnification to grow before, which never happens with magnification off)
                    property bool settled: false
                    Timer {
                        interval: 120
                        running: tooltip.target !== null && !tooltip.settled
                        onTriggered: tooltip.settled = true
                    }
                    readonly property string says: !target ? "" : win.fileAction === "open" ? Translation.tr("Open with %1").arg(root.labelFor(target))
                        : win.fileAction === "trash" ? Translation.tr("Move to Trash") : win.fileAction === "pin" ? Translation.tr("Pin here") : root.labelFor(target)
                    onSaysChanged: if (says !== "") text = says
                    onTargetChanged: if (!target) settled = false
                    Binding on cx {
                        when: tooltip.target !== null
                        value: win.mapX(tooltip.centre)
                    }
                    Binding on bottomY {
                        when: tooltip.target !== null
                        value: win.iconBottom - root.iconSize * win.scaleAt(tooltip.centre) - 10
                    }
                    x: Math.round(Math.max(6, Math.min(win.width - width - 6, cx - width / 2)))
                    y: Math.round(bottomY - height)
                    width: Math.min(420, tipText.implicitWidth + 28)
                    height: tipText.implicitHeight + 14
                    radius: Appearance.rounding.verysmall // a flat tooltip box (no pills)
                    color: Appearance.m3colors.m3surfaceContainerHigh
                    border.width: 1
                    border.color: Appearance.colors.colCardBorder
                    scale: shown || Appearance.reduceMotion ? 1 : 0.96
                    transformOrigin: Item.Bottom
                    Behavior on scale { id: tipGrow; Anim { type: Anim.EmphasizedDecel; baseDuration: tipGrow.targetValue === 1 ? 150 : 90 } }
                    opacity: shown ? 1 : 0
                    visible: opacity > 0
                    Behavior on opacity {
                        id: tipFade
                        Anim { type: Anim.FastEffects; baseDuration: tipFade.targetValue === 1 ? 120 : 90 }
                    }
                    StyledText {
                        id: tipText
                        anchors.centerIn: parent
                        width: Math.min(implicitWidth, 398)
                        elide: Text.ElideRight
                        text: tooltip.text
                        font.pixelSize: Appearance.font.pixelSize.smallie
                        color: Appearance.colors.colOnSurface
                    }
                }
            }

            // Dragged icon follows the pointer
            Item {
                id: ghost
                visible: root.dragKey.length > 0 && hand.active // on the dock it is dragged on, not on every screen's
                readonly property var it: root.itemByKey[root.dragKey] ?? ghost.lastIt
                property var lastIt: null
                onItChanged: if (it)
                    lastIt = it
                readonly property real size: root.dragOut ? root.iconSize : root.iconSize * win.scaleAt(win.dragX)
                width: size
                height: size
                x: win.dragX - size / 2
                y: Math.max(0, win.dragY - size / 2)
                opacity: root.dragOut && root.isPinned(root.dragKey.slice(4)) ? 0.6 : 1
                Behavior on opacity {
                    Anim { type: Anim.FastEffects; baseDuration: 140 }
                }
                Image {
                    anchors.fill: parent
                    source: ghost.lastIt ? root.iconFor(ghost.lastIt.appId) : ""
                    sourceSize: Qt.size(root.iconPixels, root.iconPixels)
                    smooth: true
                    mipmap: true
                }
                Rectangle {
                    visible: root.dragOut && root.isPinned(root.dragKey.slice(4))
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.top
                    anchors.bottomMargin: Appearance.spacing.s
                    width: removeText.implicitWidth + 22
                    height: removeText.implicitHeight + 10
                    radius: Appearance.rounding.verysmall
                    color: root.labelColor
                    border.width: 1
                    border.color: root.glassBorder
                    StyledText {
                        id: removeText
                        anchors.centerIn: parent
                        text: Translation.tr("Remove")
                        font.pixelSize: Appearance.font.pixelSize.smallie
                        color: Appearance.colors.colOnSurface
                    }
                }
            }

            // Removal feedback: the icon dissolves where it was dropped
            Image {
                id: poof
                visible: false
                width: root.iconSize
                height: root.iconSize
                sourceSize: Qt.size(root.iconPixels, root.iconPixels)
                smooth: true
                mipmap: true
                function play(px, py, appId) {
                    source = root.iconFor(appId);
                    x = px - width / 2;
                    y = Math.max(0, py - height / 2);
                    scale = 1;
                    opacity = 0.6;
                    visible = true;
                    poofAnim.restart();
                }
                ParallelAnimation {
                    id: poofAnim
                    Anim { target: poof; property: "scale"; to: 1.5; type: Anim.EmphasizedAccel; baseDuration: 240 }
                    Anim { target: poof; property: "opacity"; to: 0; type: Anim.FastEffects; baseDuration: 240 }
                    onFinished: poof.visible = false
                }
            }

            DockMenu {
                id: menu
            }

            // Window previews above the hovered app. Loaded on the first hover of a running app, then kept:
            // creating and destroying one per hover retains memory each time.
            Loader {
                id: preview
                anchors.fill: parent
                property bool wanted: false
                active: wanted
                Connections {
                    target: win
                    enabled: !preview.wanted
                    function onHoverKeyChanged() { if (win.hoverKey.startsWith("app:")) preview.wanted = true; }
                }
                Connections {
                    target: root
                    function onPreviewTestChanged() { if (root.previewTest) preview.wanted = true; }
                    function onPreviewQuery(out) { if (preview.item) out.push(preview.item.state()); }
                }
                sourceComponent: DockWindowPreview {
                    dock: win
                    dockRoot: root
                    testKey: root.previewTest
                    testLive: root.previewTestLive
                    blocked: menu.open || root.dragKey.length > 0 || win.hidden || !win.visible
                }
            }
        }
    }
}
