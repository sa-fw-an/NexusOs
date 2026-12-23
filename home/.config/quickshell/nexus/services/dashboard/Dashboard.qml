pragma Singleton
pragma ComponentBehavior: Bound

import qs.services
import qs.services.core
import qs.services.dashboard.recents
import qs.modules.common
import qs.modules.common.functions
import QtQuick
import qs
import Quickshell.Bluetooth
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

/**
 * NexusOS Dashboard state: the panel that drops from the bar clock (modules/ii/bar/DashboardPanel.qml).
 * Tabs: overview, media, pins, kanban, wallpapers, weather. Pins and the Kanban board persist in
 * ~/.local/share/nexus/{pins,kanban}.json (read when the dashboard first opens; written atomically).
 *
 * IPC: qs -c nexus ipc call dashboard open|close|toggle|tab <name>|status
 */
Singleton {
    id: root

    readonly property var tabs: ["overview", "media", "pins", "kanban", "wallpapers", "weather"]
    property bool open: false
    property bool mapped: false
    property string screenName: ""
    property string tab: "overview"

    function show(name, tabName) {
        root.screenName = Screens.has(name) ? name : ActiveScreen.name;
        if (tabName && root.tabs.includes(tabName)) root.tab = tabName;
        root.mapped = true;
        root.built = GlobalStates.barOpen;
        root.open = true;
        root.loadData();
        warm.restart();
    }
    // Pins and Wallpapers read their lists before the first visit: a list that arrives while the page moves builds all its
    // rows at once and holds a frame (45-58 ms). Names only, no pictures.
    Timer {
        id: warm
        interval: 600
        onTriggered: {
            if (!root.open) return;
            if (!Recents.loaded) Recents.refresh();
            const cur = Config.options.background.wallpaperPath ?? "", dir = cur.slice(0, cur.lastIndexOf("/"));
            if (root.tab !== "wallpapers" && dir.startsWith(FileUtils.trimFileProtocol(Wallpapers.defaultFolder.toString())) && dir !== Wallpapers.effectiveDirectory)
                Wallpapers.setDirectory(dir);
        }
    }
    function hide() { root.open = false; root.wallPreview = ""; root.focusCard = ""; }
    // the Overview lists the notifications: showing it reads them and holds the popups back
    Binding { target: Notifications; property: "listShown"; value: root.open && root.tab === "overview" }
    readonly property bool rightSidebarOn: Config.options?.sidebar?.right?.enable ?? false
    readonly property bool leftSidebarOn: Config.options?.sidebar?.left?.enable ?? false
    readonly property bool leftSidebarKeys: root.leftSidebarOn && (Config.options?.sidebar?.left?.replacesDashboard ?? true)
    // a card the Overview should draw attention to on open ("notifications" for SUPER+N)
    property string focusCard: ""
    property string pickerRequest: "" // IPC: open the Overview's Wi-Fi / Bluetooth picker
    function showNotifications(name) {
        if (root.open && root.focusCard === "notifications") { root.hide(); return; }
        root.show(name || ActiveScreen.name, "overview");
        root.focusCard = "notifications";
    }
    // the old sidebars' global shortcuts and IPC targets, served here while the sidebars are off,
    // so existing binds (SUPER+N, SUPER+A, Settings' "notifications" action) keep working
    LazyLoader {
        active: !root.rightSidebarOn
        component: Scope {
            GlobalShortcut { name: "sidebarRightToggle"; description: "Dashboard: notifications"; onPressed: root.showNotifications() }
            GlobalShortcut { name: "sidebarRightOpen"; onPressed: root.show(ActiveScreen.name, "overview") }
            GlobalShortcut { name: "sidebarRightClose"; onPressed: root.hide() }
            IpcHandler {
                target: "sidebarRight"
                function toggle(): void { root.showNotifications(); }
                function open(): void { root.show(ActiveScreen.name, "overview"); }
                function close(): void { root.hide(); }
            }
        }
    }
    LazyLoader {
        active: !root.leftSidebarOn
        component: Scope {
            GlobalShortcut { name: "assistantToggle"; description: "Dashboard"; onPressed: root.toggle(ActiveScreen.name) }
            IpcHandler {
                target: "sidebarLeft"
                function toggle(): void { root.toggle(ActiveScreen.name); }
                function open(): void { root.show(ActiveScreen.name, "overview"); }
                function close(): void { root.hide(); }
            }
        }
    }
    LazyLoader {
        active: !root.leftSidebarKeys
        component: Scope {
            GlobalShortcut { name: "sidebarLeftToggle"; description: "Dashboard"; onPressed: root.toggle(ActiveScreen.name) }
            GlobalShortcut { name: "sidebarLeftOpen"; onPressed: root.show(ActiveScreen.name, "overview") }
            GlobalShortcut { name: "sidebarLeftClose"; onPressed: root.hide() }
            GlobalShortcut { name: "sidebarLeftToggleDetach"; onPressed: root.toggle(ActiveScreen.name) }
        }
    }
    GlobalShortcut { name: "dashboardToggle"; description: "Dashboard"; onPressed: root.toggle(ActiveScreen.name) }
    GlobalShortcut { name: "dashboardNotifications"; description: "Dashboard: notifications"; onPressed: root.showNotifications() }
    // locking closes it outright (no closing morph behind the lock surface), so nothing is
    // re-created half-styled when the bar comes back after unlock; it only opens on request
    Connections {
        target: GlobalStates
        function onScreenLockedChanged() { if (GlobalStates.screenLocked) { root.open = false; root.release(); } }
        // the old ii sidebars are off by default (sidebar.right.enable / sidebar.left.enable);
        // everything that still opens them (bar icons, screen corners, island, timer pill) opens the
        // Dashboard instead. The flag is put straight back, so the next toggle works the same way.
        function onSidebarRightOpenChanged() {
            if (!GlobalStates.sidebarRightOpen || root.rightSidebarOn) return;
            GlobalStates.sidebarRightOpen = false;
            root.toggle(ActiveScreen.name);
        }
        function onSidebarLeftOpenChanged() {
            if (!GlobalStates.sidebarLeftOpen || root.leftSidebarOn) return;
            GlobalStates.sidebarLeftOpen = false;
            root.toggle(ActiveScreen.name);
        }
        // Night server's full-screen scene takes over: never two full-screen layers stacked
        function onNightServerChanged() { if (GlobalStates.nightServer) { root.open = false; root.release(); root.wallPreview = ""; } }
    }
    function toggle(name) {
        if (root.open && (!name || name === root.screenName)) root.hide();
        else root.show(name);
    }
    // ---- the panel is built once, in idle time, in the background, and stays built. Hidden, its window is unmapped
    // and its content invisible, which stops every poll, timer and animation in it.
    property bool built: false
    readonly property bool mayBuild: (Config.ready ?? false) && GlobalStates.barOpen && !GlobalStates.screenLocked && !GlobalStates.nightServer
    Timer { // after login, a reload or an unlock, once the rest has settled
        running: root.mayBuild && !root.built
        interval: 5000
        onTriggered: root.build(ActiveScreen.name)
    }
    function build(name) {
        if (root.built) return;
        if (!root.mapped) root.screenName = name || ActiveScreen.name;
        root.loadData();
        root.built = true;
    }
    // its screen is gone (a display unplugged, a Remote Desktop session over): the panel went with it and can't report
    // that it closed. Left open, it would hold back every notification pop-up.
    Connections {
        target: Screens
        function onScreensChanged() {
            if (!root.built && !root.mapped || Screens.has(root.screenName)) return;
            root.hide();
            root.release();
        }
    }
    function closed() {
        if (root.open) return;
        root.mapped = false;
        if (!GlobalStates.barOpen) root.release();
    }
    // the pointer rests on a bar clock: build now if that has not happened yet, or has for another screen
    function hint(on, name) {
        if (!on || root.mapped || !root.mayBuild) return;
        if (root.built && name && name !== root.screenName) root.release();
        root.build(name);
    }
    function release() {
        if (root.open) return;
        root.built = false;
        root.mapped = false;
    }
    Connections { // the panel belongs to the bar it drops from
        target: GlobalStates
        function onBarOpenChanged() { root.release(); }
    }

    IpcHandler {
        target: "dashboard"
        function open(): void { root.show(""); }
        function close(): void { root.hide(); }
        function toggle(): void { root.toggle(""); }
        function tab(name: string): void { root.show("", name); }
        // scripted checks (the same functions the tiles and cards call)
        function pin(path: string): string { root.loadData(); root.addPin(path); return JSON.stringify(root.pins.map(p => p.path)); }
        function unpin(path: string): string { root.removePin(path); return JSON.stringify(root.pins.map(p => p.path)); }
        function cardAdd(col: int, text: string): string { root.loadData(); root.addCard(col, text); return JSON.stringify(root.kanban.map(c => c.items.map(i => i.id + ":" + i.text))); }
        function cardMove(id: string, col: int): string { root.moveCard(id, col); return JSON.stringify(root.kanban.map(c => c.items.map(i => i.id + ":" + i.text))); }
        function cardRemove(id: string): string { root.removeCard(id); return JSON.stringify(root.kanban.map(c => c.items.length)); }
        // the Overview tiles' actions (Wi-Fi deliberately absent: it would drop SSH/RDP)
        function tileToggle(name: string): string {
            if (name === "night") Hyprsunset.toggleTemperature();
            else if (name === "awake") Idle.toggleInhibit();
            else if (name === "bluetooth" && Bluetooth.defaultAdapter) Bluetooth.defaultAdapter.enabled = !Bluetooth.defaultAdapter.enabled;
            return "ok";
        }
        // the Wallpapers tab's scheme chip / thumbnail actions
        function scheme(id: string): string {
            Config.options.appearance.palette.type = id;
            const cur = Config.options.background.wallpaperPath ?? "";
            if (cur) Wallpapers.apply(cur);
            return `${Config.options.appearance.palette.type} · ${cur}`;
        }
        function tiles(): string {
            return JSON.stringify({ wifi: Network.wifiEnabled, bluetooth: BluetoothStatus.enabled, night: Hyprsunset.temperatureActive, awake: Idle.inhibit });
        }
        // render check for the System gauges: pins every gauge to v (0..100); -1 = live values
        function notifications(): void { root.showNotifications(); }
        function picker(kind: string): void { root.show(root.screenName || ActiveScreen.name, "overview"); root.pickerRequest = kind; }
        function openOn(screen: string): void { root.show(screen, "overview"); }
        function previewWallpaper(path: string): string { root.show(root.screenName || ActiveScreen.name, "wallpapers"); root.wallPreview = path; return path; }
        function previewGauges(v: int): string { root.gaugePreview = v < 0 ? -1 : Math.min(100, v) / 100; return `${root.gaugePreview}`; }
        function previewPalette(mode: string): string { // kept for old scripts: the Dashboard now uses the live theme only
            return "live palette (the Dashboard uses the shell theme; switch the theme to check light mode)";
        }
        function status(): string {
            return JSON.stringify({ open: root.open, mapped: root.mapped, built: root.built, screen: root.screenName, tab: root.tab,
                pins: root.pins.length, kanban: root.kanban.map(c => c.items.length) });
        }
    }


    // ---- colours: the Dashboard uses the shell's Appearance tokens directly (no private palette copy).
    property real gaugePreview: -1
    // Wallpapers tab: the picked wallpaper previews (circle wipe from its thumbnail) before it is applied
    property string wallPreview: ""
    readonly property bool dark: Appearance.m3colors.darkmode

    // ---- persistence ---------------------------------------------------------------------------
    readonly property string dataDir: `${FileUtils.trimFileProtocol(Directories.home)}/.local/share/nexus`
    property bool loaded: false
    function loadData() {
        if (root.loaded) return;
        root.loaded = true;
        Quickshell.execDetached(["mkdir", "-p", root.dataDir]);
        pinsFile.path = `${root.dataDir}/pins.json`;
        kanbanFile.path = `${root.dataDir}/kanban.json`;
    }

    // pins: [{ path, name, kind: "folder" | "file" | "app" }]
    property var pins: []
    FileView {
        id: pinsFile
        printErrors: false
        blockLoading: true // loaded before any edit, so a save can never overwrite unread data
        // a damaged or non-array pins.json would be overwritten by the next pin: keep a copy next to it first (as
        // Config keeps config.json.broken)
        onLoaded: {
            let p = null;
            try { p = JSON.parse(text()); } catch (e) { p = null; }
            if (!Array.isArray(p)) { if (text().trim().length > 0) root.keepBroken(pinsFile.path); p = []; }
            root.pins = p.filter(x => x && typeof x.path === "string");
        }
    }
    function keepBroken(path) {
        if (!path) return;
        console.warn("[Dashboard] unreadable", path, "- a copy is kept as", `${path}.broken`);
        Quickshell.execDetached(["cp", "-f", "--", path, `${path}.broken`]);
    }
    function savePins() { root.loadData(); pinsFile.setText(JSON.stringify(root.pins, null, 1)); }
    function addPin(url, asKind) { root.loadData(); // asKind: known already (else told from the name)
        let p = `${url}`; // only a URL is percent-encoded; a plain path may hold a "%" of its own
        if (p.startsWith("file://")) p = decodeURIComponent(p.slice(7));
        if (!p || root.pins.some(x => x.path === p)) return;
        const name = p.split("/").filter(s => s.length > 0).pop() ?? p;
        const kind = asKind ? asKind : p.endsWith(".desktop") ? "app" : /\.[A-Za-z0-9]{1,6}$/.test(name) ? "file" : "folder";
        root.pins = root.pins.concat([{ path: p, name: kind === "app" ? name.replace(/\.desktop$/, "") : name, kind: kind }]).slice(0, 24);
        root.savePins();
    }
    function removePin(path) { root.loadData(); root.pins = root.pins.filter(x => x.path !== path); root.savePins(); }
    function openPin(pin) {
        if (pin.kind === "app") Quickshell.execDetached(["gtk-launch", pin.path.split("/").pop()]);
        else Quickshell.execDetached(["xdg-open", pin.path]);
        root.hide();
    }

    // kanban: [{ title, items: [{ id, text }] }] x 3
    property var kanban: [{ title: "To do", items: [] }, { title: "Doing", items: [] }, { title: "Done", items: [] }]
    FileView {
        id: kanbanFile
        printErrors: false
        blockLoading: true
        onLoaded: {
            let k = null;
            try { k = JSON.parse(text()); } catch (e) { k = null; }
            // keep a copy of a damaged board before the next edit writes the empty one over it
            if (Array.isArray(k) && k.length === 3 && k.every(c => c && Array.isArray(c.items))) root.kanban = k;
            else if (text().trim().length > 0) root.keepBroken(kanbanFile.path);
        }
    }
    function saveKanban() { root.loadData(); kanbanFile.setText(JSON.stringify(root.kanban, null, 1)); }
    function addCard(col, text) { root.loadData();
        text = (text ?? "").trim();
        if (!text) return;
        const k = JSON.parse(JSON.stringify(root.kanban));
        k[col].items.push({ id: `${Date.now().toString(36)}${Math.floor(Math.random() * 1296).toString(36)}`, text: text });
        root.kanban = k;
        root.saveKanban();
    }
    function moveCard(id, toCol) { root.loadData();
        const k = JSON.parse(JSON.stringify(root.kanban));
        let card = null;
        for (const c of k) {
            const i = c.items.findIndex(x => x.id === id);
            if (i >= 0) card = c.items.splice(i, 1)[0];
        }
        if (!card) return;
        k[toCol].items.push(card);
        root.kanban = k;
        root.saveKanban();
    }
    // edit a card's text in place; move it one column left / right (keyboard: Ctrl+arrow)
    function editCard(id, text) { root.loadData();
        text = (text ?? "").trim();
        if (!text) return;
        const k = JSON.parse(JSON.stringify(root.kanban));
        for (const c of k) for (const it of c.items) if (it.id === id) it.text = text;
        root.kanban = k;
        root.saveKanban();
    }
    function columnOf(id) { return root.kanban.findIndex(c => c.items.some(x => x.id === id)); }
    function moveCardBy(id, delta) {
        const from = root.columnOf(id);
        const to = from + delta;
        if (from < 0 || to < 0 || to >= root.kanban.length) return;
        root.moveCard(id, to);
    }
    // GNOME / macOS "Undo" after a delete: the last removed card, its column and place
    property var lastRemoved: null
    function undoRemove() {
        const r = root.lastRemoved;
        if (!r) return;
        const k = JSON.parse(JSON.stringify(root.kanban));
        if (!k[r.col] || k.some(c => c.items.some(x => x.id === r.card.id))) { root.lastRemoved = null; return; }
        k[r.col].items.splice(Math.min(r.index, k[r.col].items.length), 0, r.card);
        root.kanban = k;
        root.lastRemoved = null;
        root.saveKanban();
    }
    function removeCard(id) { root.loadData();
        const k = JSON.parse(JSON.stringify(root.kanban));
        for (let ci = 0; ci < k.length; ci++) {
            const i = k[ci].items.findIndex(x => x.id === id);
            if (i >= 0) root.lastRemoved = { card: k[ci].items[i], col: ci, index: i, at: Date.now() };
        }
        for (const c of k) c.items = c.items.filter(x => x.id !== id);
        root.kanban = k;
        root.saveKanban();
    }
}
