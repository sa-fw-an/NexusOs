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
import qs.modules.common.store
import qs.modules.common.act

/**
 * NexusOS Dashboard state: the panel that drops from the bar clock (modules/ii/bar/DashboardPanel.qml).
 * Tabs: overview, media, clipboard, system, wallpapers, pins, kanban, weather. Pins and the Kanban board persist in
 * ~/.local/share/nexus/{pins,kanban}.json (read when the dashboard first opens; written atomically).
 *
 * IPC: qs -c nexus ipc call dashboard open|close|toggle|tab <name>|status
 */
Singleton {
    id: root

    readonly property var tabs: ["overview", "media", "clipboard", "system", "wallpapers", "pins", "kanban", "weather"]
    // the list at the left: the chosen pages (Settings › Top bar), and one that something else opened, while it is open
    readonly property var chosen: root.tabs.filter(t => t === "overview" || Array.from(Config.options.dashboard.pages).includes(t))
    readonly property var rail: root.chosen.concat(root.tabs.includes(root.tab) && !root.chosen.includes(root.tab) ? [root.tab] : [])
    function setPage(name: string, on: bool): void { Config.options.dashboard.pages = root.tabs.filter(t => t === name ? on : root.chosen.includes(t)); }
    property var setupTabs: [] // the pages only the setup in use has
    property bool open: false
    property bool mapped: false
    property string screenName: ""
    property string tab: "overview"
    property var drafts: ({}) // words not sent yet, by field: a page that is let go gets them back (written in place)

    function show(name, tabName) {
        root.screenName = Screens.has(name) ? name : ActiveScreen.name;
        if (tabName && (root.tabs.includes(tabName) || root.setupTabs.includes(tabName))) root.tab = tabName;
        root.mapped = true;
        root.built = GlobalStates.barOpen;
        root.open = true;
        Qt.callLater(() => { HyprlandData.lookAgain(); root.loadData(); }); // the window goes first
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
    Connections { target: Notifications; function onOpening() { root.hide(); } } // or it opens under the Dashboard
    function hide() { root.open = false; root.wallPreview = ""; root.focusCard = ""; }
    // the Overview lists the notifications: showing it reads them and holds the popups back
    Binding { target: Notifications; property: "listShown"; value: root.open && root.tab === "overview" && !root.covered }
    property bool covered: false // a setup shows a page of its own over the Overview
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
        function onScreenLockedChanged() { if (GlobalStates.screenLocked) { root.hide(); root.release(); } }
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
        function onNightServerChanged() { if (GlobalStates.nightServer) { root.hide(); root.release(); } }
    }
    function toggle(name) {
        if (root.open && (!name || name === root.screenName)) root.hide();
        else root.show(name);
    }
    // ---- the panel is built once, in idle time, in the background, and stays built. Hidden, its window is unmapped
    // and its content invisible, which stops every poll and timer in it. A Behavior goes on, and each start of an animation
    // draws every window of the shell again: on values that change by themselves it needs `enabled: root.visible`.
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
    SafeFile {
        id: pinsFile
        label: "pins"
        kind: "array"
        watch: true
        onLoaded: root.pins = JSON.parse(text()).filter(x => x && typeof x.path === "string")
            .map(x => typeof x.name === "string" ? x : Object.assign({}, x, { name: x.path.split("/").filter(s => s !== "").pop() ?? x.path })) // written by hand
    }
    function savePins() { root.loadData(); pinsFile.setText(JSON.stringify(root.pins, null, 1)); }
    readonly property int maxPins: 24
    // false: no room, nothing was added. asKind: known already (else told from the name)
    function addPin(url, asKind) {
        root.loadData();
        let p = `${url}`; // only a URL is percent-encoded; a plain path may hold a "%" of its own
        if (p.startsWith("file://")) {
            p = p.slice(7);
            try { p = decodeURIComponent(p); } catch (e) {} // "100%.txt", from a program that does not encode
        }
        if (!p || root.pins.some(x => x.path === p)) return true;
        if (root.pins.length >= root.maxPins) return false;
        const name = p.split("/").filter(s => s.length > 0).pop() ?? p;
        const kind = asKind ? asKind : p.endsWith(".desktop") ? "app" : /\.[A-Za-z0-9]{1,6}$/.test(name) ? "file" : "folder";
        root.pins = root.pins.concat([{ path: p, name: kind === "app" ? name.replace(/\.desktop$/, "") : name, kind: kind }]);
        root.savePins();
        if (!asKind && kind !== "app") { if (pinKinds.running) pinKinds.again = true; else pinKinds.running = true; }
        return true;
    }
    Process { // the name was a guess: "Makefile" is a file and "site.com" may be a folder
        id: pinKinds
        property bool again: false
        property var asked: []
        command: ["timeout", "10", "sh", "-c", 'for p; do if [ -d "$p" ]; then echo folder; elif [ -e "$p" ]; then echo file; else echo; fi; done', "sh", ...root.pins.map(p => p.path)]
        onStarted: pinKinds.asked = root.pins.map(p => p.path)
        stdout: StdioCollector {
            onStreamFinished: {
                const kinds = text.split("\n");
                const now = root.pins.map(p => {
                    const k = p.kind === "app" ? "" : kinds[pinKinds.asked.indexOf(p.path)];
                    return k && k !== p.kind ? Object.assign({}, p, { kind: k }) : p;
                });
                if (now.some((p, i) => p !== root.pins[i])) { root.pins = now; root.savePins(); }
            }
        }
        onExited: if (pinKinds.again) { pinKinds.again = false; Qt.callLater(() => pinKinds.running = true); }
    }
    function removePin(path) { root.loadData(); root.pins = root.pins.filter(x => x.path !== path); root.savePins(); }
    function openPin(pin) {
        // gtk-launch only knows the app folders; an entry kept elsewhere (the desktop, a folder of its own) opens by its path
        const id = pin.path.split("/").pop();
        if (pin.kind === "app") Act.launch(DesktopEntries.byId(id.replace(/\.desktop$/, "")) ? ["gtk-launch", id] : ["gio", "launch", pin.path], Translation.tr("Couldn't open %1").arg(pin.name));
        else Act.launch(["xdg-open", pin.path], Translation.tr("Couldn't open %1").arg(pin.name));
        root.hide();
    }

    // kanban: [{ title, items: [{ id, text }] }] x 3
    property var kanban: [{ title: "To do", items: [] }, { title: "Doing", items: [] }, { title: "Done", items: [] }]
    SafeFile {
        id: kanbanFile
        label: "board"
        kind: "array"
        watch: true
        check: t => { try { const k = JSON.parse(t); return Array.isArray(k) && k.length === 3 && k.every(c => c && Array.isArray(c.items)); } catch (e) { return false; } }
        onLoaded: {
            const was = JSON.parse(text()), k = root.wholeCards(was);
            root.kanban = k;
            if (k !== was) kanbanFile.setText(JSON.stringify(k, null, 1));
            root.takeOldTodos();
        }
        onLoadFailed: error => { if (error === FileViewError.FileNotFound) root.takeOldTodos(); }
        onSaved: if (root.takingTodos && kanbanFile.onDisk === JSON.stringify(root.kanban, null, 1)) { root.takingTodos = false; oldTodos.retire(); }
    }
    // the to-do list of the right sidebar and the Calendar widget was a file of its own in older versions (services/Todo.qml
    // is a view of the Board now): its tasks join the Board
    property bool takingTodos: false
    property bool lookedForTodos: false
    OldFile { id: oldTodos; path: Directories.todoPath }
    function takeOldTodos() {
        if (root.lookedForTodos) return;
        root.lookedForTodos = true;
        let old = null;
        try { old = JSON.parse(oldTodos.text()); } catch (e) {}
        if (!Array.isArray(old)) return;
        old = old.filter(x => x && typeof x.content === "string" && x.content.trim() !== "");
        if (old.length === 0) return;
        const have = [].concat(...root.kanban.map(c => c.items.map(i => i.text)));
        const k = JSON.parse(JSON.stringify(root.kanban));
        let added = 0;
        for (const x of old) {
            const at = have.indexOf(x.content.trim()); // on the Board already (or copied, but the shell ended before the rename)
            if (at >= 0) have.splice(at, 1);
            else k[x.done ? 2 : 0].items.push({ id: `${Date.now().toString(36)}t${added++}`, text: x.content.trim() });
        }
        if (added === 0) { oldTodos.retire(); return; }
        root.takingTodos = true;
        root.kanban = k;
        kanbanFile.setText(JSON.stringify(k, null, 1));
    }
    function newCardId(taken) { // taken: Set of the ids there are; the new one joins them
        let id;
        do id = `${Date.now().toString(36)}${Math.floor(Math.random() * 1296).toString(36)}`; while (taken.has(id));
        taken.add(id);
        return id;
    }
    // A file edited or restored by hand: everything finds a card by its id, so each needs one of its own, and a text to show.
    // Nothing is left out and the order stays; what is no card becomes one with its content as the text.
    // Returns k itself when nothing is wrong (then nothing is saved).
    function wholeCards(k) {
        const isCard = it => it !== null && typeof it === "object" && !Array.isArray(it);
        const taken = new Set(), seen = new Set();
        for (const c of k) for (const it of c.items) if (isCard(it) && typeof it.id === "string") taken.add(it.id);
        let mended = false;
        const whole = k.map(c => Object.assign({}, c, { items: c.items.map(it => {
            const words = isCard(it) ? it.text : it;
            const text = typeof words === "string" ? words : JSON.stringify(words ?? it);
            const id = isCard(it) && typeof it.id === "string" && it.id !== "" && !seen.has(it.id) ? it.id : root.newCardId(taken);
            seen.add(id);
            if (isCard(it) && it.id === id && it.text === text) return it;
            mended = true;
            return Object.assign({}, isCard(it) ? it : {}, { id: id, text: text });
        }) }));
        return mended ? whole : k;
    }
    // [column, place] of one card in k; every change below is made to this one card only
    function placeOf(k, id) {
        for (let c = 0; c < k.length; c++) {
            const i = k[c].items.findIndex(x => x.id === id);
            if (i >= 0) return [c, i];
        }
        return null;
    }
    function saveKanban() { root.loadData(); kanbanFile.setText(JSON.stringify(root.kanban, null, 1)); }
    function addCard(col, text) { root.loadData();
        text = (text ?? "").trim();
        if (!text) return;
        const k = JSON.parse(JSON.stringify(root.kanban));
        k[col].items.push({ id: root.newCardId(new Set([].concat(...k.map(c => c.items.map(x => x.id))))), text: text });
        root.kanban = k;
        root.saveKanban();
    }
    function moveCard(id, toCol) { root.loadData();
        const k = JSON.parse(JSON.stringify(root.kanban));
        const at = root.placeOf(k, id);
        if (!at) return;
        k[toCol].items.push(k[at[0]].items.splice(at[1], 1)[0]);
        root.kanban = k;
        root.saveKanban();
    }
    // edit a card's text in place; move it one column left / right (keyboard: Ctrl+arrow)
    function editCard(id, text) { root.loadData();
        text = (text ?? "").trim();
        if (!text) return;
        const k = JSON.parse(JSON.stringify(root.kanban));
        const at = root.placeOf(k, id);
        if (!at) return;
        k[at[0]].items[at[1]].text = text;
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
        const at = root.placeOf(k, id);
        if (!at) return;
        root.lastRemoved = { card: k[at[0]].items.splice(at[1], 1)[0], col: at[0], index: at[1], at: Date.now() };
        root.kanban = k;
        root.saveKanban();
    }
}
