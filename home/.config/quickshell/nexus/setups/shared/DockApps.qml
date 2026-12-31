import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.services
import qs.modules.common
import qs.modules.common.act
import qs.modules.common.functions
import qs.modules.common.themeicons

// Pinned and running apps, for a dock.
QtObject {
    id: root
    readonly property var pinned: Config.options.dock.pinnedApps ?? []
    readonly property var list: {
        const out = [], byKey = {};
        const add = (id, pinned) => {
            const key = id.toLowerCase();
            if (!byKey[key]) { byKey[key] = { key: key, id: id, pinned: pinned, windows: [] }; out.push(byKey[key]); }
            return byKey[key];
        };
        for (const id of root.pinned) add(id, true);
        for (const t of ToplevelManager.toplevels.values) if (t.appId && !AppSearch.ignored(t.appId)) add(t.appId, false).windows.push(t);
        return out;
    }
    // the docks go by the key: with new objects ScriptModel gives icons each other's app
    readonly property var keys: root.list.map(a => a.key)
    function byKey(key) { return root.list.find(a => a.key === key) ?? { key: key, id: key, pinned: false, windows: [] }; }
    function entry(app) { return DesktopEntries.heuristicLookup(app.id); }
    function name(app) { return root.entry(app)?.name ?? app.id; }
    function icon(app) {
        const own = root.entry(app)?.icon ?? "";
        if (own.startsWith("/")) return FileUtils.fileUrl(own); // "#", "?" and "%" are part of a name
        return (own !== "" ? ThemeIcons.path(own, true) : "") || ThemeIcons.path(AppSearch.guessIcon(app.id), true) || ThemeIcons.path("application-x-executable", true);
    }
    function address(t) { const a = t?.HyprlandToplevel?.address; return a ? `0x${a}` : ""; }
    // execute() leaves out "Terminal=true": an app for the terminal (btop, micro) ended at once, unseen
    function start(entry, action) {
        if (!entry) return;
        if (entry.runInTerminal) Act.launch(["xdg-terminal-exec"].concat(action.command), Translation.tr("Couldn't open %1").arg(entry.name));
        else if (entry.workingDirectory || action.command.length === 0) action.execute();
        else Act.launch(action.command, Translation.tr("Couldn't open %1").arg(entry.name)); // execute() says nothing when the program is not there
    }
    function launch(app) {
        const e = root.entry(app);
        if (e) root.start(e, e);
        else if (DesktopEntries.applications.values.length > 0) // the list is read: pinned, and removed since
            Act.say(Translation.tr("Couldn't open %1").arg(app.id), Translation.tr("The app isn't installed any more."));
    }
    function newWindow(app) { // the app's own "New window" where it has one
        const e = root.entry(app);
        if (!e) return Act.say(Translation.tr("Couldn't open %1").arg(app.id), Translation.tr("It isn't in the list of apps."));
        root.start(e, (e.actions ?? []).find(a => /^new[-_]?window$/i.test(a.id ?? "")) ?? e);
    }
    // a double click is one wish, and an app that is still coming up is not started again (as in the usual dock)
    property var lastClick: ({ key: "", at: 0 })
    property var startedAt: ({})
    onListChanged: { for (const a of root.list) if (a.windows.length > 0) delete root.startedAt[a.key]; }
    // the window used last; the one before it when that one is in front already
    function activate(app) {
        const now = Date.now(), again = root.lastClick.key === app.key && now - root.lastClick.at < 400;
        root.lastClick = { key: app.key, at: now };
        if (again) return;
        if (app.windows.length === 0) {
            if (now - (root.startedAt[app.key] ?? 0) < 6000) return;
            if (root.entry(app)) root.startedAt[app.key] = now;
            root.launch(app);
            return;
        }
        const all = app.windows.map(t => ({ at: root.address(t), front: t.activated, age: HyprlandData.windowByAddress[root.address(t)]?.focusHistoryID ?? 999 })).sort((a, b) => a.age - b.age);
        const next = all.find(w => !w.front && w.at !== "");
        if (next && (all.length > 1 || !all[0].front)) root.focus(next.at);
    }
    function focus(at) {
        let lua = `function() local nw = hl.get_config("cursor.no_warps"); hl.config({ cursor = { no_warps = true } }); if NXDESK then NXDESK.leave() end; `;
        const put = `hl.dispatch(hl.dsp.focus({ window = "address:${at}" })); hl.dispatch(hl.dsp.window.bring_to_top()); `;
        const ws = HyprlandData.activeWorkspace?.id ?? 1;
        if (HyprlandData.windowByAddress[at]?.workspace?.name === "special:minimized")
            lua += `if NXMIN then NXMIN.restore("${at}") else hl.dispatch(hl.dsp.window.move({ workspace = "${ws > 0 ? ws : "e+0"}", follow = false, window = "address:${at}" })); ${put} end; `;
        else lua += ActiveScreen.bringLua(at) + put;
        Hyprland.dispatch(lua + `hl.config({ cursor = { no_warps = nw } }) end`);
    }
    function togglePin(app) {
        const now = Array.from(root.pinned);
        Config.options.dock.pinnedApps = now.some(i => i.toLowerCase() === app.key) ? now.filter(i => i.toLowerCase() !== app.key) : [...now, app.id];
    }
    function closeAll(app) { for (const t of app.windows) t.close(); }
}
