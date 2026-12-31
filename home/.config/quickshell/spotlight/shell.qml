//@ pragma Env QT_QPA_PLATFORMTHEME=qt6ct
//@ pragma Env QT_QUICK_CONTROLS_STYLE=Basic
// qt6ct, as the rest of the session: gtk3 loaded the whole GTK theme engine for the icon theme name alone (11 MB, 5 threads).
// macOS-style Spotlight for Hyprland. Quickshell config "spotlight".
// Run:    qs -c spotlight
// Toggle: hyprctl dispatch 'hl.dsp.global("spotlight:toggle")'   (instant, used by SUPER+Space)
//         qs -c spotlight ipc call spotlight toggle               (also: open / close)
// Apps:   hyprctl dispatch 'hl.dsp.global("spotlight:apps")'     (all-apps grid; used by the dock)
//         qs -c spotlight ipc call spotlight apps
// Modes:  spotlight:clipboard (SUPER+V), spotlight:emoji, spotlight:windows; ipc: clipboard / emoji / windows / services
//
// Raycast-style command centre. Every provider is lazy: nothing runs while Spotlight is closed; providers that
// need a process start on a query after a short debounce and the previous run of the same provider is killed.
// Prefixes (optional; plain typing mixes the best matches):
//   cb  clipboard history     :  emoji & symbols     w  windows      tr  translate (tr :de text)
//   =   calculator            f  files               svc services
// Ctrl+K opens the action panel of the selected result; hint chips show the shortcuts.
// Script commands: executables in ~/.config/nexusos/commands/ (# @title, # @icon, # @mode silent|output|terminal)
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import "store"
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Widgets
import "Calc.js" as Calc
import "Remind.js" as Remind
import "Snippets.js" as Snippets
import "SearchMatch.js" as SearchMatch
import "Rank.js" as Rank
import "Zones.js" as Zones
import "preview"
import qs.themeicons

ShellRoot {
    // for the update runner: Quickshell follows its QML files, but a changed .js file goes unnoticed
    IpcHandler {
        target: "shell"
        function reload(): void { Quickshell.reload(false); }
    }
    id: root

    readonly property string home: Quickshell.env("HOME")
    readonly property int railW: 52       // provider rail (apps view and list providers)
    readonly property int panelWidth: 680 + railW
    readonly property var railModes: ["clip", "emoji", "win", "files", "svc", "cmds"]
    readonly property var railItems: [
        { m: "", glyph: "home", label: "Home" },
        { m: "apps", glyph: "apps", label: "All apps" },
        { m: "cmds", glyph: "bolt", label: "Commands" },
        { m: "files", glyph: "folder_open", label: "Files" },
        { m: "clip", glyph: "content_paste", label: "Clipboard" },
        { m: "emoji", glyph: "mood", label: "Emoji" },
        { m: "win", glyph: "select_window", label: "Windows" },
        { m: "svc", glyph: "dns", label: "Services" }
    ]
    function railSelect(m) {
        if (m === "" || m === "apps") {
            appsForced = m === "apps"
            gridSel = -1
            if (mode) leaveMode()
            else { input.text = ""; onQueryEdited(""); if (homeMode) loadClipHead() }
            return
        }
        // what is typed goes along: the same words in another list
        if (mode !== m) enterMode(m, false, (mode === "" || railModes.includes(mode)) && !snipDraft ? input.text.trim() : "")
    }
    // home: empty query, no provider, not the all-apps grid
    readonly property bool homeMode: shown && mode === "" && query.length === 0 && !appsMode
    readonly property bool railShown: shown && (appsMode || homeMode || railModes.includes(mode))
    readonly property int railMinH: 8 * 42 + 16
    readonly property int fieldHeight: 56
    readonly property int rowHeight: 40
    readonly property int headerHeight: 30
    readonly property int maxListHeight: 456
    readonly property int maxApps: 6
    readonly property int maxFiles: 3
    readonly property int gridCols: 7
    readonly property int cellW: 94
    readonly property int cellH: 96

    // One way to go from one page to another: the new one is there at once, whole, and rises the last few pixels. Fading one out and
    // the other in showed two lists on top of each other, or, when the old one was emptied first, nothing.
    readonly property string viewWanted: appsMode ? "apps" : mode === "emoji" ? "emoji" : "list"
    property string view: "list"
    onViewWantedChanged: if (viewWanted !== "emoji" || emojiModel.count > 0 || !animateHeight) view = viewWanted     // else the old page stays until the emoji are read
    Timer { interval: 150; running: root.view !== root.viewWanted; onTriggered: root.view = root.viewWanted }
    Connections { target: emojiModel; function onCountChanged() { if (emojiModel.count > 0) root.view = root.viewWanted } }
    property real bodyRise: 0
    Anim { id: riseAnim; target: root; property: "bodyRise"; from: 10; to: 0; type: Anim.EmphasizedDecel; baseDuration: 200 }
    readonly property string pageShown: view + (view === "list" ? mode : "")
    onPageShownChanged: if (animateHeight && open) riseAnim.restart(); else { riseAnim.stop(); bodyRise = 0 }

    property bool open: false
    // closing: the exit animation is playing; the window stays mapped (no input) and nothing is torn down
    // until it ends (caelestia launcher/Wrapper.qml: freeze the content during the close animation)
    property bool closing: false
    readonly property bool shown: open || closing
    // idle: the surface stays mapped on the Background layer, draws nothing, takes no input or focus.
    // Unmapped only while its screen's panel is off (DPMS): there Qt gets no frame callbacks, so the layer
    // switch back to Background would never commit (Mission Control has the same rule)
    property bool premap: true
    // the focus grab starts once the surface has committed its switch to Overlay + exclusive keyboard focus:
    // grabbing while the (pre-mapped) surface is still on Background without focus clears the grab at once
    property bool grabOn: false
    property bool warm: false
    FrameAnimation { property int n: 0; running: root.warm; onRunningChanged: n = 0; onTriggered: if (++n >= 3) root.appearNow() }
    Timer { interval: 120; running: root.warm; onTriggered: root.appearNow() }     // no frame ticks: panel off
    function appearNow() { if (!warm) return; warm = false; appear.restart() }
    // only when the panel has the keyboard: Hyprland ends every grab when a layer takes it, and that looks like a click outside
    readonly property bool hasKeys: panel.Window.active
    onHasKeysChanged: if (hasKeys && open && !grabOn) grabT.restart()
    Timer { id: grabT; interval: 60; onTriggered: root.grabOn = root.open && root.hasKeys }
    function screenOff(name) {
        const m = Hyprland.monitors.values.find(x => x.name === name)
        return m?.lastIpcObject?.dpmsStatus === false
    }
    Timer { id: premapCheck; interval: 400; onTriggered: if (!root.shown && !root.premap) root.premap = !root.screenOff(root.targetScreen?.name ?? "") }
    // at close: one fresh query (the socket-cached monitor data can be a step behind a DPMS change)
    function checkPremap() {
        run(["hyprctl", "monitors", "-j"], out => {
            if (root.shown) return
            try {
                const m = JSON.parse(out).find(x => x.name === (root.targetScreen?.name ?? ""))
                root.premap = !(m && m.dpmsStatus === false)
            } catch (e) {}
        })
    }
    // unmapped behind an off panel: look again every 30 s (one socket request, no process) and map it back
    Timer {
        interval: 30000; repeat: true
        running: !root.premap && !root.shown
        onTriggered: { Hyprland.refreshMonitors(); premapCheck.restart() }
    }
    // lid switches rewrite nexus-displays-status.json (hypr displays.lua NXD.status; the lid is the only
    // DPMS source unless Settings > Power sets a screen-off time): look again right then, and poll only every 30 s as
    // a safety net
    FileView {
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/nexus-displays-status.json"
        watchChanges: true
        printErrors: false
        onFileChanged: { lidLook.restart(); lidLookLate.restart() }
    }
    // The on-screen keyboard, while it is there: { screen, x, y, width, height }, written by the main shell (modules/ii/onScreenKeyboard).
    // It is another program's window, and a focus grab takes only our own: the first tap on it was a click outside. So while it is there
    // the grab rests, and our own windows take the clicks outside, all but those on the keyboard (win, catchers)
    property var osk: null
    FileView {
        id: oskFile
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/nexus-osk.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: { let k = null; try { k = JSON.parse(text()) } catch (e) {} root.osk = k?.screen ? k : null }
        onLoadFailed: root.osk = null
    }
    // Its button in the bar has to open it over us (end-4's grab lets the bar in as well): the click must arrive there, and a grab
    // swallows it. So with that button in the bar the grab rests, too, and the button's place is left open.
    property bool oskInBar: false       // Settings > Top bar > Buttons
    property var oskButtons: []         // [{ screen, x, y, width, height }]
    readonly property bool catching: root.osk !== null || root.oskButtons.length > 0
    function askOskButtons() {
        if (!oskInBar) { oskButtons = []; return }
        run(["timeout", "3", "qs", "-c", "nexus", "ipc", "call", "osk", "buttons"], out => { let l = []; try { l = JSON.parse(out) } catch (e) {} root.oskButtons = Array.isArray(l) ? l : [] })
    }
    function clickedOutside() { lastGrabClear = Date.now(); hide() }
    // the screen it is open on is unplugged: nobody sees it, and the next Super+Space would only close it
    Connections {
        target: Quickshell
        function onScreensChanged() { if (root.open && !Quickshell.screens.some(s => s.name === root.targetScreen?.name)) root.hide() }
    }
    Timer { id: lidLook; interval: 700; onTriggered: { Hyprland.refreshMonitors(); premapCheck.restart() } }
    Timer { id: lidLookLate; interval: 2500; onTriggered: { Hyprland.refreshMonitors(); premapCheck.restart() } }
    property string query: ""
    property var items: []          // full item objects, parallel to resultModel
    property string calcFor: ""     // query the calc result belongs to
    property string calcValue: ""
    property var files: []
    readonly property var preferredDirs: ["Documents", "Downloads", "Desktop", "Pictures", "Videos", "Music", ".config/nexusos"].map(d => root.home + "/" + d)
    property string filesFor: ""
    property var fileProc: null
    property var usage: ({ apps: {}, queries: {}, emoji: [] })
    property var targetScreen: Quickshell.screens[0]
    property bool animateHeight: false
    property real posX: -1          // -1 = default spot (centred, ~22% from the top)
    property real posY: -1

    // ---------- command-centre state ----------
    readonly property int footerHeight: Tokens.size.header     // Settings header row: 34 px buttons
    readonly property int modeListHeight: 404     // fixed body height in modes with a detail pane (no jumping)
    property string mode: ""            // "" | clip | emoji | win | tr | calc | files | svc | out
    property bool modeDirect: false     // opened straight into a mode (SUPER+V): Esc closes instead of going back
    property string outTitle: ""        // script output view
    property string outText: ""
    property bool outMarkdown: false     // script "@mode markdown": the output is a document, rendered full width
    property var procs: ({})            // provider name -> running Process (killed when superseded)
    property var gens: ({})
    property bool selAnim: false        // highlight glides only on user moves, not on result rebuilds
    property bool actionsOpen: false
    property var actionList: []
    property var actionItem: null       // the row actionList belongs to; late results can move the selection below the open panel
    property int actionSel: 0
    // the user moved the selection (keys / pointer) since the last edit: late results (settings pages, files) keep it;
    // otherwise the selection follows the new best row instead of staying on whatever was first (e.g. the web row)
    property bool userPicked: false
    property string confirmKey: ""      // key of the item whose action (confirmAct) waits for a second Enter
    property var confirmAct: null
    property double confirmAt: 0
    property string toast: ""
    property bool toastBad: false
    property string prevAddr: ""
    // paste / type into the previous window once Spotlight is really gone (noctalia LauncherCore: close first,
    // then paste). Runs when Hyprland reports our layer closed (closelayer>>spotlight), 400 ms fallback.
    property var afterClose: null      // { cmd, addr, text }
    function runAfterClose(cmd, text) {
        afterClose = { cmd: cmd, addr: prevAddr, text: text ?? "" }
        afterCloseTimer.restart()
    }
    function flushAfterClose() {
        const a = afterClose
        afterClose = null
        afterCloseTimer.stop()
        if (!a) return
        // Hyprland may hand focus to the window under the pointer: put it back on the one we came from
        // focus AND raise it (focus alone leaves it behind the others), as focusWindow() does
        // (the pointer stays where it is, hypr/custom/still.lua)
        if (a.addr) Hyprland.dispatch('function() local nw = hl.get_config("cursor.no_warps"); hl.config({ cursor = { no_warps = true } }); pcall(function() hl.dispatch(hl.dsp.focus({ window = "address:' + a.addr + '" })); hl.dispatch(hl.dsp.window.bring_to_top()) end); hl.config({ cursor = { no_warps = nw == true or nw == 1 } }) end')
        if (a.text) sendText(a.text, a.cmd)
        else Quickshell.execDetached(a.cmd)
    }
    Timer { id: afterCloseTimer; interval: 400; onTriggered: root.flushAfterClose() }
    Connections {
        target: Hyprland
        function onRawEvent(ev) {
            if (ev.name === "closelayer" && ev.data === "spotlight" && root.afterClose) root.flushAfterClose()
            // an auth dialog, the power / session screen or the lock curtain comes first: Spotlight (Overlay layer,
            // exclusive keyboard) must never sit over it or keep its keyboard (macOS: the password sheet wins)
            else if (ev.name === "openlayer" && root.open && /^(quickshell:(polkit|session)|nexus-lock-curtain|hyprlock)/.test(ev.data)) {
                console.info("spotlight: closed for " + ev.data)
                root.hide()
            }
        }
    }
    // providers' caches (filled on demand, dropped on close)
    property var clips: []              // { id, text, image, thumb }
    property bool clipsLoaded: false
    property var clipPins: []           // { text } | { image: path }
    property string clipDetailId: ""
    property string clipDetail: ""
    property bool clipDetailCut: false  // clipDetail is only the beginning
    property var windows: []
    property bool windowsLoaded: false
    property var services: []
    property var scripts: []
    property bool scriptsLoaded: false
    property var emojis: []
    property string emojiPath: ""
    property string trFor: ""
    property string trValue: ""
    property string tzFor: ""
    property string tzValue: ""
    property string tzSub: ""
    readonly property string pinsPath: root.home + "/.local/share/nexus/clip-pins.json"
    // real 288 px thumbnails (2x the 144 px row), written once per image; the old full-size copies are removed
    readonly property string thumbDir: root.home + "/.cache/nexus/clip-thumbs-288"
    readonly property string oldThumbDir: root.home + "/.cache/nexus/clip-thumbs"
    property var homeClips: []          // the last 3 entries for Home (cliphist list | head -n 3, no decoding)
    property real lastThumbClean: 0     // thumbnail cleanup runs at most once a day, on entering clipboard mode
    readonly property string commandsDir: root.home + "/.config/nexusos/commands"
    readonly property var modeInfo: ({
        "": { name: "Spotlight", glyph: "search" },
        clip: { name: "Clipboard history", glyph: "content_paste" },
        emoji: { name: "Emoji & symbols", glyph: "mood" },
        win: { name: "Windows", glyph: "select_window" },
        tr: { name: "Translate", glyph: "translate" },
        calc: { name: "Calculator", glyph: "calculate" },
        files: { name: "Files", glyph: "folder_open" },
        cmds: { name: "Commands", glyph: "bolt" },
        svc: { name: "Services", glyph: "dns" },
        out: { name: "Output", glyph: "terminal" }
    })
    readonly property bool detailMode: mode === "clip" || mode === "out" || mode === "files" // files: preview pane

    // ---------- all-apps grid (shown under an empty query) ----------
    property bool appsForced: false     // opened via spotlight:apps (shows the grid even if disabled in prefs)
    readonly property bool appsMode: shown && mode === "" && query.length === 0 && (appsForced || prefs.openView === "apps")
    property var allApps: []            // DesktopEntry objects, alphabetical, parallel to allModel
    property var freqApps: []           // parallel to freqModel
    readonly property int freqCount: allApps.length >= 20 ? freqApps.length : 0   // with a handful of apps the row only repeats the grid
    property int gridSel: -1            // 0..freqCount-1 = frequently used row, then the grid
    property bool appsDirty: true
    property real lastGrabClear: 0
    property var menuEntry: null        // right-click menu target
    property bool fieldMenu: false      // right-click menu of the search field (Reset position)
    property real menuX: 0
    property real menuY: 0
    // right-click menu keys: Up / Down / Home / End move, Enter / Space pick, Esc closes; Menu key or Shift+F10 opens
    // it for the selected app.
    property int menuSel: 0
    onMenuEntryChanged: menuSel = 0
    onFieldMenuChanged: menuSel = 0
    function menuItems() {
        return fieldMenu ? [{ text: curPos ? "Reset position" : "Centred · drag to move", act: "resetpos" }]
             : menuEntry ? [
                { text: "Open", act: "open" },
                { text: isPinned(menuEntry.id) ? "Remove from Dock" : "Keep in Dock", act: "pin" },
                { text: "Hide", act: "hide" }
            ] : []
    }
    function menuActivate(act) {
        const e = menuEntry
        menuEntry = null
        fieldMenu = false
        if (act === "resetpos") { resetPosition(); return }
        if (!e) return
        if (act === "open") launchEntry(e)
        else if (act === "hide") setHidden(e.id, true)
        else setPinned(e.id, !isPinned(e.id))
    }
    function openMenuForSel() {
        if (gridSel < 0) return
        const e = entryAt(gridSel)
        if (!e) return
        const it = gridSel >= freqCount ? grid.itemAtIndex(gridSel - freqCount) : null
        if (it) { openMenu(e, it, it.width / 2, it.height / 2); return }
        // a "Frequently used" tile lives in the grid header: open under its cell
        const h = grid.headerItem
        if (h) openMenu(e, h, (gridSel % gridCols) * cellW + cellW / 2, root.headerHeight + Math.floor(gridSel / gridCols) * cellH + cellH * 0.6)
        else { menuEntry = e; menuX = Math.max(8, root.panelWidth / 2 - 94); menuY = 120 }
    }
    property var pinnedIds: []

    // macOS Spotlight: a moved panel is remembered per output, as fractions of that screen, so it
    // lands in the same relative spot at any size or scale; dropped within 24 px of the default it snaps back.
    // Reset: right-click the search field, or double-click it.
    property var positions: ({})       // output name -> { fx, fy }
    readonly property var curPos: positions[targetScreen?.name ?? ""] ?? null
    StoreFlush {}
    SafeFile {
        id: posFile
        path: root.home + "/.local/state/spotlight/position.json"
        label: "search window position"
        onLoaded: {
            try { root.positions = JSON.parse(text()).outputs ?? {} } catch (e) {}
        }
    }
    function writePositions(m) {
        positions = m
        posX = -1; posY = -1
        posFile.setText(JSON.stringify({ outputs: m }))
    }
    function savePosition(x, y) {
        const name = targetScreen?.name ?? ""
        const m = Object.assign({}, positions)
        if (Math.abs(x - win.defX) <= 24 && Math.abs(y - win.defY) <= 24) delete m[name]
        else m[name] = { fx: x / Math.max(1, win.width), fy: y / Math.max(1, win.height) }
        writePositions(m)
    }
    function resetPosition() {
        const m = Object.assign({}, positions)
        delete m[targetScreen?.name ?? ""]
        writePositions(m)
    }

    // ---------- theme: NexusOS tokens (Tokens.qml reads tokens.json, colors.json fallback; live) ----------
    // the roles Settings uses: rows colOnLayer1 / colSubtext, selection colSelected, accent colPrimary
    readonly property color cText: Tokens.colOnLayer1
    readonly property color cDim: Tokens.colSubtext
    readonly property color cSel: Tokens.colSelected
    readonly property color cSelText: Tokens.colOnSelected
    readonly property color cAccent: Tokens.colPrimary
    readonly property color cSuccess: Tokens.colSuccess
    readonly property color cError: Tokens.colError

    // ---------- preferences (written by NexusOS Settings > Search) ----------
    property var prefs: ({ apps: true, files: true, calculator: true, system: true, web: true, appsOnOpen: true, folders: ["~"],
                           webSearchUrl: "https://www.google.com/search?q=" })
    FileView {
        path: root.home + "/.config/nexusos/spotlight.json"
        printErrors: false // no file = defaults
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                root.prefs = Object.assign({ apps: true, files: true, calculator: true, system: true, web: true, appsOnOpen: true, folders: ["~"],
                                             webSearchUrl: "https://www.google.com/search?q=" }, JSON.parse(text()))
            } catch (e) {}
        }
    }

    // ---------- usage persistence ----------
    SafeFile {
        id: usageFile
        path: root.home + "/.local/state/spotlight/usage.json"
        label: "list of recent apps and pinned commands"
        onLoaded: {
            try {
                const u = JSON.parse(text())
                // an entry of another kind than expected ("kitty": null) stopped every opening
                const apps = {}
                for (const id in u.apps ?? {}) if (u.apps[id]?.count > 0) apps[id] = u.apps[id]
                root.usage = Object.assign(u, { apps: apps, queries: u.queries ?? {}, emoji: Array.isArray(u.emoji) ? u.emoji : [], homePins: Array.isArray(u.homePins) ? u.homePins : undefined })
            } catch (e) {}
        }
    }
    property string startFocused: ""
    Process {
        id: startMon
        command: ["hyprctl", "monitors", "-j"]
        stdout: StdioCollector {
            onStreamFinished: { try { root.startFocused = JSON.parse(text).find(m => m.focused)?.name ?? ""; } catch (e) {} }
        }
    }
    Component.onCompleted: {
        startMon.running = true        // which output is focused right now (Hyprland.focusedMonitor stays null until the first focus event)
        Quickshell.execDetached(["mkdir", "-p", root.home + "/.local/state/spotlight"])
        prebuild.start()
    }
    Timer { id: prebuild; interval: 1500; onTriggered: { if (root.appsDirty) root.buildApps(); root.loadClipHead() } }   // so the first open is instant, at its final height

    // dock pins and hidden apps (NexusOS shell config, dock.pinnedApps and search.hiddenApps)
    readonly property string nexusConfig: root.home + "/.config/nexusos/config.json"
    FileView {
        path: root.nexusConfig
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                const d = JSON.parse(text())
                root.pinnedIds = d.dock?.pinnedApps ?? []
                const hidden = d.search?.hiddenApps ?? []
                if (hidden.join("|") !== root.hiddenIds.join("|")) { root.hiddenIds = hidden; root.appsChanged() }
                root.clock12 = /ap/i.test(d.time?.format ?? "")
                root.dateFmt = d.time?.dateWithYearFormat ?? ""
                root.oskInBar = !!(d.bar?.utilButtons?.showKeyboardToggle && d.bar?.verbose !== false && !d.bar?.vertical)
            } catch (e) {}
        }
    }
    property string dateFmt: ""         // time.dateWithYearFormat, e.g. dd/MM/yyyy
    property bool clock12: false        // Settings › Date & time: AM / PM or 24-hour (time.format)
    function isPinned(id) { const k = lower(id); return pinnedIds.some(p => lower(p) === k) }
    property var hiddenIds: []          // not on the app screen; a search finds them only by their whole name
    function isHidden(id) { const k = lower(id); return hiddenIds.some(p => lower(p) === k) }
    function setPinned(id, pin) { setListed("dock", "pinnedApps", id, pin, "Couldn't change the Dock", pin ? "Kept in Dock" : "Removed from Dock") }
    function setHidden(id, hide) { setListed("search", "hiddenApps", id, hide, "Couldn't change the list of apps", hide ? "Hidden. Settings › Apps shows it again" : "Shown again") }
    function setListed(section, list, id, on, failed, done) {
        act(["python3", "-c",
            "import json,sys\n" +
            "p,i,on,put,part,name=sys.argv[1:]\n" +
            "d=json.load(open(p))\n" +
            "s=d.setdefault(part,{}); l=[x for x in s.get(name,[]) if x.lower()!=i.lower()]\n" +
            "s[name]=l+[i] if on=='1' else l\n" +
            "s=json.dumps(d,indent=4,ensure_ascii=False)+'\\n'\n" +
            "import subprocess; subprocess.run([put,p],input=s.encode(),check=True)\n",   // temp file + rename: never half a file
            root.nexusConfig, id, on ? "1" : "0", root.home + "/.local/bin/nexus-atomic-write", section, list], failed, () => { if (open) flash(done) })
    }

    Connections {
        target: DesktopEntries.applications
        function onValuesChanged() { root.appsChanged() }
    }
    function appsChanged() {
        appsDirty = true
        if (!open) return
        // the chosen app stays chosen when others come or go
        const f = gridSel < freqCount, id = gridSel >= 0 ? entryAt(gridSel)?.id : undefined
        buildApps()
        if (gridSel >= 0) {
            const i = (f ? freqApps : allApps).findIndex(e => e.id === id)
            gridSel = i < 0 ? -1 : f ? i : i + freqCount
        }
        rebuild()
    }

    function buildApps() {
        appsDirty = false
        const seen = {}
        const arr = []
        for (const e of DesktopEntries.applications.values) {
            if (!e || e.noDisplay || !e.name || isHidden(e.id)) continue
            const k = lower(e.name)
            if (seen[k]) continue
            seen[k] = true
            arr.push(e)
        }
        arr.sort((a, b) => a.name.localeCompare(b.name, undefined, { sensitivity: "base" }))
        allApps = arr
        allModel.clear()
        for (const e of arr) allModel.append({ name: e.name, icon: iconUrl(e.icon, "application-x-executable") })
        buildFreq()
    }

    function buildFreq() {
        const byId = {}
        for (const e of allApps) byId[e.id] = e
        const now = Date.now()
        const ranked = Object.keys(usage.apps)
            .filter(id => byId[id])
            .map(id => {
                const a = usage.apps[id]
                const age = now - (a.last ?? 0)
                return { e: byId[id], s: Math.min(a.count, 50) + (age < 86400000 ? 4 : age < 7 * 86400000 ? 2 : 0) }
            })
            .sort((a, b) => b.s - a.s || a.e.name.localeCompare(b.e.name))
            .slice(0, gridCols)
            .map(x => x.e)
        if (ranked.map(e => e.id).join("|") === freqApps.map(e => e.id).join("|")) return
        freqApps = ranked
        freqModel.clear()
        for (const e of ranked) freqModel.append({ name: e.name, icon: iconUrl(e.icon, "application-x-executable") })
    }

    function entryAt(u) { return u < freqCount ? freqApps[u] : allApps[u - freqCount] }

    function setGridSel(u, animate) {
        gridSel = u
        if (u < 0) return
        const from = grid.contentY
        if (u < freqCount || u - freqCount < gridCols) grid.positionViewAtBeginning()
        else grid.positionViewAtIndex(u - freqCount, GridView.Contain)
        const to = grid.contentY
        if (animate && from !== to) {
            grid.contentY = from
            scrollAnim.to = to
            scrollAnim.restart()
        }
    }

    function gridMove(dx, dy) {
        const F = freqCount, N = allApps.length, C = gridCols
        if (F + N === 0) return
        let u = gridSel
        if (u < 0) { setGridSel(0, true); return }
        if (dx) u = Math.max(0, Math.min(F + N - 1, u + dx))
        for (let n = 0; n < Math.abs(dy); n++) {
            if (dy > 0) {
                if (u < F) { if (N) u = F + Math.min(u, N - 1) }
                else if (Math.floor((u - F) / C) < Math.floor((N - 1) / C)) u = F + Math.min(N - 1, u - F + C)
            } else {
                if (u < F) break
                if (u - F >= C) u -= C
                else if (F) u = Math.min(u - F, F - 1)
            }
        }
        setGridSel(u, true)
    }

    // JSON and Lua write a string the same way but for \u0001, which is \u{0001} in Lua
    function luaText(s) { return JSON.stringify(s).replace(/\\(?:u([0-9a-f]{4})|.)/gi, (m, code) => code ? `\\u{${code}}` : m) }
    function launchEntry(e) {
        if (!e) return
        recordUse(e.id)
        // launched by Hyprland (hl.exec_cmd), not as our child: apps get the compositor's current environment
        // (cursor size, accessibility, theme vars set after Spotlight started), like a keybind launch
        const argv = (e.runInTerminal ? ["kitty", "-e"] : []).concat(e.command ?? [])
        if (argv.length) {
            const shq = a => "'" + String(a).replace(/'/g, "'\\''") + "'"
            const cmd = (e.workingDirectory ? "cd " + shq(e.workingDirectory) + " && " : "") + "exec " + [nxdo, "Couldn't open " + (e.name || argv[0]), "--"].concat(argv).map(shq).join(" ")
            Hyprland.dispatch("function() hl.exec_cmd(" + luaText(cmd) + ") end")
        } else e.execute()
        hide()
    }

    function openMenu(e, item, x, y) {
        const p = item.mapToItem(content, x, y)
        menuEntry = e
        menuX = Math.min(p.x, root.panelWidth - 196)
        menuY = p.y
    }

    function recordUse(id) {
        const u = root.usage
        const a = u.apps[id] ?? { count: 0, last: 0 }
        a.count += 1
        a.last = Date.now()
        u.apps[id] = a
        const q = root.query.toLowerCase()
        if (q.length > 0 && q.length <= 24) {
            delete u.queries[q]; u.queries[q] = id       // the newest last; 2000 are kept
            const all = Object.keys(u.queries)
            for (const k of all.slice(0, Math.max(0, all.length - 2000))) delete u.queries[k]
        }
        root.usage = u
        usageFile.setText(JSON.stringify(u))
    }

    // Qt re-sends hover moves when rows slide under a pointer that did not move (results arriving, a list
    // getting shorter): only a real pointer move may take the selection (macOS Spotlight / GNOME Shell search)
    property real ptrX: -1
    property real ptrY: -1
    function pointerMoved(item, m) {
        const p = item.mapToItem(null, m.x, m.y)
        const moved = ptrX >= 0 && Math.abs(p.x - ptrX) + Math.abs(p.y - ptrY) >= 1
        ptrX = p.x; ptrY = p.y
        return moved
    }

    // ---------- toggling ----------
    function show(m, q, apps) {
        ptrX = -1; ptrY = -1
        if (open) {                    // already open: a mode shortcut switches mode
            if (m) enterMode(m, true)
            return
        }
        if (closing) { disappear.stop(); closing = false; finishClose() }
        else { panel.opacity = 0.004; panel.slide = Tokens.reduceMotion ? 0 : -12 }
        appsForced = !!apps            // after finishClose(), which clears it
        // right after a (re)start Hyprland.focusedMonitor is still null: ask the monitor list instead
        const fmName = Hyprland.focusedMonitor?.name ?? startFocused
        targetScreen = Quickshell.screens.find(s => s.name === fmName) ?? Quickshell.screens[0]
        // the window to paste / type into afterwards (Hyprland may refocus the window under the pointer)
        const a = Hyprland.activeToplevel?.address ?? ""
        prevAddr = a ? (a.startsWith("0x") ? a : "0x" + a) : ""
        animateHeight = false          // start compact, never shrink from the previous session's height
        input.text = ""
        query = ""
        calcFor = ""; calcValue = ""; files = []; filesFor = ""
        menuEntry = null
        actionsOpen = false; confirmKey = ""; toast = ""
        mode = m ?? ""
        userPicked = false
        snipDraft = null
        modeDirect = !!m
        if (mode) modeEntered()
        if (appsDirty) buildApps()
        else buildFreq()
        refreshFileIndex()
        if (!mode && !appsForced) loadClipHead()  // home shows the last 3 clipboard items (async, no decoding)
        gridSel = -1
        grid.positionViewAtBeginning()
        open = true
        if (q) { input.text = q; onQueryEdited(q) }
        else rebuild()
        grabOn = false; grabT.restart()
        oskFile.reload(); askOskButtons()
        warm = true                    // two next-to-invisible frames build the rows, then the panel fades in; height, rail
                                       // and list fades animate only once that has finished
        Qt.callLater(() => input.forceActiveFocus())
    }
    // input stops at once (keyboard focus, grab, mask); the panel plays the open animation in reverse, and
    // the per-session state is dropped when it ends (finishClose)
    function hide() {
        if (!open) return
        open = false
        grabOn = false
        menuEntry = null
        fieldMenu = false
        actionsOpen = false
        if (fileProc) { fileProc.running = false; fileProc = null }
        for (const k of Object.keys(procs)) killP(k)
        svcTimer.stop()
        for (const t of [closedTimer, calcTimer, trTimer, tzTimer, clipDetailTimer]) t.stop()   // else they fill the lists again behind the closed panel
        rebuildDebounce.stop(); rebuildPending = false
        animateHeight = false
        closing = true
        warm = false
        appear.stop()
        disappear.restart()
    }
    function finishClose() {
        if (open) return
        closing = false
        // keyboard focus was released at hide(), the panel is gone now
        if (afterClose) flushAfterClose()
        checkPremap()
        appsForced = false
        // drop per-session caches so nothing stale (or large) is kept while closed
        clipDetail = ""; clipDetailId = ""; snipDraft = null
        clips = clips.map(c => c.text.length > 100 ? Object.assign({}, c, { text: c.text.slice(0, 100) }) : c)   // the long text is only for searching
        windows = []; windowsLoaded = false; services = []
        scripts = []; scriptsLoaded = false
        reminders = []; remindShown = false
        trFor = ""; trValue = ""; tzFor = ""; tzValue = ""; outText = ""; outMarkdown = false
        emojis = []; emojiPath = ""; emojiShown = []; emojiModel.clear()
        settingsPagesPath = ""; settingsPages = []
        settingRowsPath = ""; settingRows = []; Rank.forget()
        items = []; resultModel.clear(); actionList = []; actionItem = null; confirmAct = null
        mode = ""
        query = ""
    }
    // Typing in Mission Control searches here. The first letters go to Mission, the next ones come here directly, and Mission's can
    // arrive last although they are older: so what was typed here (typedHere) is done again behind all of Mission's.
    property string typedHere: ""
    property bool moreComing: false
    Timer { id: moreLimit; interval: 1500; onTriggered: root.moreComing = false }
    function searchFrom(text, enter, last) {
        if (!open) { show("win", text); modeDirect = false; typedHere = ""; moreComing = true; moreLimit.restart() }
        else if (moreComing && mode === "win") {
            let t = text
            for (const c of typedHere) t = c === "\b" ? t.replace(/[\s\S]$/u, "") : t + c
            if (t !== input.text) { input.text = t; onQueryEdited(t) }
        }
        if (last) moreComing = false
        if (enter) enterSoon.restart()
    }
    function noteTyped(event) {
        if (event.key === Qt.Key_Backspace) typedHere += "\b"
        else if (!(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier)) && /^[^\x00-\x1f\x7f]+$/.test(event.text ?? "")) typedHere += event.text
    }
    // Enter that comes before the list of windows, or before the last letters
    Timer { id: enterSoon; property int n: 0; interval: 15; repeat: true
        onRunningChanged: n = 0
        onTriggered: if (!root.open || root.mode !== "win" || ++n > 100) stop(); else if (root.windowsLoaded && !root.moreComing) { stop(); root.testKey("enter") } }
    // Enter that comes before the answer of the calculator or the clock: "5 km to m", i, Enter copied the 5000 m of the letter before
    function answerComing() { return !userPicked && (mode === "" || mode === "calc") && !!(query && (calcTimer.running || tzTimer.running || procs.calc || procs.tz)) }
    Timer { id: answerSoon; property string key: ""; property string asked: ""; property double until: 0; interval: 15; repeat: true
        onTriggered: if (!root.open || root.userPicked || root.query !== asked) stop(); else if (!root.answerComing() || Date.now() > until) { stop(); root.trigger(key) } }
    function toggle() { open ? hide() : show() }
    function toggleMode(m) { open && mode === m ? hide() : show(m) }
    // all-apps grid; acts as a toggle. A click on the dock first clears our focus grab (closing us), so a
    // request right after that is the same click and must not reopen.
    function showApps() {
        if (!open) {
            if (Date.now() - lastGrabClear < 400) return
            show("", "", true)
        } else if (appsMode) {
            hide()
        } else {
            appsForced = true
            input.text = ""
            onQueryEdited("")
        }
    }

    IpcHandler {
        target: "spotlight"
        function toggle(): void { root.toggle() }
        function resetPosition(): void { root.resetPosition() }
        function open(): void { root.show() }
        function close(): void { root.hide() }
        function apps(): void { root.showApps() }
        function clipboard(): void { root.toggleMode("clip") }
        function emoji(): void { root.toggleMode("emoji") }
        function windows(): void { root.toggleMode("win") }
        function services(): void { root.toggleMode("svc") }
        // testing aid: type a query into the open panel / open the action panel
        // a provider prefix ("w kitty" from Mission, ":smile") starts from the main search, whatever mode is showing
        function type(text: string): void {
            if (!root.open) { root.show("", text); return }
            if (root.mode && /^((cb|w|tr|f|svc)\s|[:=>])/.test(text)) root.leaveMode()
            input.text = text; root.onQueryEdited(text)
        }
        // from Mission Control: everything typed there so far, and whether Enter followed
        function search(text: string, enter: bool, last: bool): void { root.searchFrom(text, enter, last) }
        function actions(): void { root.openActions() }
        // testing aid: the search field's right-click menu, as a right-click at the field's left end opens it
        function fieldMenu(): void { if (!root.open) root.show(); root.menuEntry = null; root.menuX = 12; root.menuY = 40; root.fieldMenu = true }
        function key(name: string): void { root.testKey(name) }
        // testing aid: the rows as data (section | title | subtitle | kind | hint), first n
        function dump(n: int): string { return JSON.stringify(root.items.slice(0, n > 0 ? n : 20).map(i => [i.section, i.title, i.subtitle, i.kind, i.hint ?? ""])) }
        function state(): string { return JSON.stringify({ open: root.open, mode: root.mode, query: root.query, prevAddr: root.prevAddr, items: root.items.length, results: root.mode === "emoji" ? root.emojiShown.length : root.items.length, cur: root.cur?.title ?? "",
                                                   apps: root.appsMode, home: root.homeMode, actions: root.actionsOpen, menu: root.menuEntry?.name ?? "", fieldMenu: root.fieldMenu, reduce: Tokens.reduceMotion, motionScale: Tokens.motionScale,
                                                   gridSel: root.gridSel, screen: root.targetScreen?.name ?? "" }) }
    }
    GlobalShortcut {
        appid: "spotlight"
        name: "clipboard"
        description: "Spotlight: clipboard history"
        onPressed: root.toggleMode("clip")
    }
    GlobalShortcut {
        appid: "spotlight"
        name: "emoji"
        description: "Spotlight: emoji & symbols"
        onPressed: root.toggleMode("emoji")
    }
    GlobalShortcut {
        appid: "spotlight"
        name: "windows"
        description: "Spotlight: switch windows"
        onPressed: root.toggleMode("win")
    }
    GlobalShortcut {
        appid: "spotlight"
        name: "toggle"
        description: "Toggle Spotlight"
        onPressed: root.toggle()
    }
    GlobalShortcut {
        appid: "spotlight"
        name: "apps"
        description: "Spotlight: all applications"
        onPressed: root.showApps()
    }
    GlobalShortcut {          // for release binds (SUPER tap): Hyprland only reports the release
        appid: "spotlight"
        name: "appsTap"
        description: "Spotlight: all applications (on key release)"
        onReleased: root.showApps()
    }

    // ---------- search ----------
    // grid labels: drop generic suffixes ("mpv Media Player" -> "mpv", "PulseAudio Volume Control" -> "PulseAudio")
    function shortName(n) {
        const t = (n ?? "").replace(/\s+(Media Player|Volume Control|Text Editor|Web Browser|File Manager|Image Viewer|Document Viewer|Terminal Emulator)$/i, "")
        return t || n
    }
    function lower(s) { return (s ?? "").toString().toLowerCase() }

    // strict: whole words, word starts and substrings only (true: no scattered letters, no typos; "typo": typos allowed)
    function scoreText(t, q, noTypo, strict) {
        if (!t) return 0
        if (t === q) return 1000
        if (t.startsWith(q)) return 900 - Math.min(t.length - q.length, 60)
        const words = t.split(/[\s\-_.:/]+/).filter(w => w.length)
        for (let i = 0; i < words.length; i++)
            if (words[i].startsWith(q)) return 760 - i * 10
        if (q.length >= 2 && words.map(w => w[0]).join("").startsWith(q)) return 700
        const idx = t.indexOf(q)
        if (idx >= 0) return 560 - Math.min(idx, 60)
        if (q.length < 3 || strict === true) return 0
        let from = 0, gaps = 0, last = -1, first = -1, inOrder = strict !== "typo"
        if (inOrder) for (const ch of q) {
            const f = t.indexOf(ch, from)
            if (f < 0) { inOrder = false; break }
            if (first < 0) { first = f; if (f > 0 && !/[\s\-_.:\/]/.test(t[f - 1])) { inOrder = false; break } }   // scattered letters start at a word
            if (last >= 0) gaps += f - last - 1
            last = f
            from = f + 1
        }
        const s = inOrder ? 300 - gaps * 25 - first * 6 : 0
        if (s > 150) return s
        if (noTypo) return 0
        // typo tier (DMS SearchMatch.js, MIT): transposed / missing / extra letters, 4+ characters,
        // ranked below every in-order match ("nautlius" -> Files)
        // four letters: only a missing or extra letter ("kity"), since a swapped one is just another word ("fire" is not "file")
        const tq = SearchMatch.typoQuality(t, q, 4)
        return tq > (q.length < 5 ? 0.75 : 0) ? Math.round(60 + 90 * tq) : 0
    }

    function appMatch(e, q, noTypo) {
        let s = scoreText(lower(e.name), q, noTypo)
        s = Math.max(s, scoreText(lower(e.genericName), q, noTypo, true) * 0.7)
        for (const k of (e.keywords ?? [])) s = Math.max(s, scoreText(lower(k), q, noTypo, true) * 0.6)
        const bin = lower((e.command ?? [])[0]).split("/").pop()
        return Math.max(s, scoreText(bin, q, noTypo, "typo") * 0.75)
    }
    // matched only through the typo tier (no letters in order anywhere)
    function appIsTypo(e, q) { return appMatch(e, q, true) <= 0 }
    readonly property var rankApps: DesktopEntries.applications.values.filter(e => e && !e.noDisplay && e.name).map(e => ({ e: e, id: e.id, name: e.name, genericName: e.genericName, keywords: e.keywords, categories: e.categories,
        bin: (e.command ?? [])[0]?.split("/").pop() ?? "" }))
    function appScore(a, q) {
        let s = Rank.app(a, q)
        if (s <= 0) return q.length < 2 ? 0 : Math.min(appMatch(a.e, q, false), 300) // letters in order, typos: below everything that fits
        const u = root.usage.apps[a.id]
        if (u && s >= 700) { // often used decides between names that fit equally well
            s += Math.min(u.count, 30) + (Date.now() - u.last < 7 * 86400000 ? 10 : 0)
        }
        if (root.usage.queries[q] === a.id) s += 400
        return s
    }

    function iconUrl(name, fallback) {
        if (!name) return ThemeIcons.path(fallback)
        if (name.startsWith("/")) return fileUri(name)
        return ThemeIcons.path(name, fallback)
    }

    function fileIcon(path, isDir) {
        if (isDir) return "folder"
        const ext = lower(path.split(".").pop())
        if (["png", "jpg", "jpeg", "gif", "webp", "svg", "bmp", "heic", "avif"].includes(ext)) return "image-x-generic"
        if (["mp4", "mkv", "webm", "mov", "avi"].includes(ext)) return "video-x-generic"
        if (["mp3", "flac", "ogg", "wav", "m4a", "opus"].includes(ext)) return "audio-x-generic"
        if (ext === "pdf") return "application-pdf"
        if (["zip", "tar", "gz", "xz", "zst", "7z", "rar"].includes(ext)) return "package-x-generic"
        if (["sh", "py", "js", "ts", "qml", "lua", "rs", "c", "cpp", "h", "go", "java", "json", "toml", "yaml", "yml"].includes(ext)) return "text-x-script"
        if (["doc", "docx", "odt"].includes(ext)) return "x-office-document"
        if (["xls", "xlsx", "ods", "csv"].includes(ext)) return "x-office-spreadsheet"
        if (["ppt", "pptx", "odp"].includes(ext)) return "x-office-presentation"
        return "text-x-generic"
    }

    // ---------- commands ----------
    // confirm: a second Enter is needed (and never preselected unless it is the Top Hit)
    // Settings pages, read from the Settings app itself (so new / renamed pages show up), on the first query
    property var settingsPages: []
    property string settingsPagesPath: ""
    FileView {
        path: root.settingsPagesPath
        printErrors: false
        onLoaded: {
            const out = []
            const re = /\{\s*name:\s*"([^"]+)",\s*icon:\s*"([^"]+)"([^}]*)\}/g
            let m
            const t = text()
            while ((m = re.exec(t)) !== null) {
                if (!/component:/.test(m[3])) continue
                const al = /aliases:\s*\[([^\]]*)\]/.exec(m[3])
                const kw = /keywords:\s*"([^"]*)"/.exec(m[3])
                out.push({ name: m[1], glyph: m[2],
                           keys: [m[1].toLowerCase()].concat(al ? (al[1].match(/"([^"]+)"/g) ?? []).map(x => x.slice(1, -1)) : []),
                           words: kw ? kw[1].split(" ").filter(w => w.length > 3) : [], hidden: /hidden:\s*true/.test(m[3]) })
            }
            root.settingsPages = out
            root.commandsRead()
        }
    }
    // every row of the Settings app (its own index, { page, group, label, description, keywords }), read on the first
    // query and dropped on close. Rank.js decides which fit, for this search and for the one in Settings.
    property var settingRows: []
    property string settingRowsPath: ""
    FileView {
        path: root.settingRowsPath
        printErrors: false
        onLoaded: {
            if (!root.settingRowsPath) return
            try {
                root.settingRows = JSON.parse(text()).map(e => ({ page: e.page, group: e.group ?? "", label: e.label, about: e.description ?? "", words: e.keywords ?? [] }))
            } catch (e) { root.settingRows = [] }
            root.commandsRead()
        }
    }
    function settingItems(q, max) {
        if (q.length < 2) return []
        return Rank.settings(q, settingsPages, q.length < 3 ? [] : settingRows).filter(h => h.score >= 420).slice(0, max).map(h => {
            const glyph = settingsPages.find(p => p.name === h.page)?.glyph ?? "settings"
            // a command comes first at the same fit; a page that is only begun loses less, so that "sea" and "search" agree
            return { s: h.score * (h.row || h.score >= 900 ? 0.97 : 0.995), c: h.row ? { id: "row:" + h.page + "|" + h.group + "|" + h.row, name: h.row, keys: [], page: h.page, group: h.group, glyph: glyph, sub: "Settings  ›  " + h.page + (h.group ? "  ›  " + h.group : "") }
                                                 : pageCommands.find(c => c.page === h.page) }
        }).filter(x => x.c)
    }
    readonly property var builtinCommands: {
        const c = [
            { id: "remind", name: "Set a reminder", keys: ["reminder", "reminders", "remind", "remind me", "timer", "alarm"], glyph: "alarm", sub: "remind 20 check the oven" },
            { id: "guide", name: "Guide book", keys: ["guide", "help", "manual", "how to", "tutorial"], glyph: "menu_book", sub: "What everything does, and every shortcut  ·  Super H", ipc: ["guide", "open"] },
            { id: "mode:clip", name: "Clipboard history", keys: ["cb", "clipboard", "paste", "history"], glyph: "content_paste", sub: "Super V  ·  or type cb" },
            { id: "clipclear", name: "Clear clipboard history", keys: ["clear clipboard", "clipboard clear", "wipe clipboard", "clear history"], glyph: "delete_sweep", sub: "Removes every entry and the current clipboard  ·  pins are kept", confirm: true },
            { id: "mode:emoji", name: "Emoji & symbols", keys: ["emoji", "emojis", "symbols", "smiley"], glyph: "mood", sub: "Or type : and a word" },
            { id: "mode:win", name: "Switch windows", keys: ["windows", "switch", "window"], glyph: "select_window", sub: "Or type w and a name" },
            { id: "mode:svc", name: "Services", keys: ["services", "svc", "systemd", "status", "daemons", "logs"], glyph: "dns", sub: "Status and logs  ·  or type svc" },
            { id: "mode:tr", name: "Translate", keys: ["translate", "tr", "translation"], glyph: "translate", sub: "Or type tr and your words, tr :de for German" },
            { id: "mode:files", name: "Search files", keys: ["files", "find", "search files"], glyph: "folder_open", sub: "Or type f and a name" },
            { id: "mode:calc", name: "Calculator", keys: ["calculator", "calc", "convert", "units", "currency"], glyph: "calculate", sub: "Sums, units, currencies, the time in a city" },
            { id: "shot", name: "Take a screenshot", keys: ["screenshot", "screen shot", "print screen", "capture", "snip", "snipping tool", "screen capture", "grab"], glyph: "screenshot_region", sub: "Area, window or screen  ·  Super Shift 5", ipc: ["capture", "open"] },
            { id: "screenrec", name: "Record the screen", keys: ["record", "record screen", "screen recording", "recording", "screen recorder"], glyph: "screen_record", sub: "Select an area  ·  run again to stop", ipc: ["region", "record"] },
            { id: "ocr", name: "Copy text from the screen", keys: ["ocr", "copy text", "text recognition", "grab text", "read text"], glyph: "text_fields", sub: "Select an area", ipc: ["region", "ocr"] },
            { id: "lock", name: "Lock screen", keys: ["lock", "lock screen"], glyph: "lock", sub: "" },
            { id: "restart", name: "Restart", keys: ["restart", "reboot"], glyph: "restart_alt", sub: "Opens the power menu" },
            { id: "shutdown", name: "Shut down", keys: ["shut down", "shutdown", "power off", "poweroff", "turn off"], glyph: "power_settings_new", sub: "Opens the power menu" },
            { id: "logout", name: "Log out", keys: ["log out", "logout", "sign out"], glyph: "logout", sub: "Opens the power menu" },
            { id: "display", name: "Display mode", keys: ["display mode", "project", "projector", "mirror", "duplicate", "extend", "second screen", "second monitor"], glyph: "monitor", sub: "Super P" },
            { id: "darklight", name: "Toggle dark / light", keys: ["dark", "light", "dark mode", "light mode", "night"], glyph: "contrast", sub: "" },
            { id: "themes", name: "Theme presets", keys: ["theme presets", "presets"], glyph: "palette", sub: "Settings  ›  Theme" },
            { id: "wifi", name: "Restart Wi-Fi", keys: ["wifi", "wi-fi", "restart wifi", "wireless"], glyph: "wifi", sub: "Drops SSH / remote desktop for a few seconds", confirm: true },
            { id: "rdp", name: "Toggle remote desktop", keys: ["remote desktop", "rdp", "remote"], glyph: "connected_tv", sub: "Starts or stops nexus-rdp", confirm: true },
            { id: "settings", name: "Open Settings", keys: ["settings", "preferences", "control panel", "system settings", "system preferences", "pc settings"], glyph: "settings", sub: "" },
            // inline toggles: run in place, Spotlight stays open and shows the result (Win 26H2 quick settings in search)
            { id: "bt", name: "Toggle Bluetooth", keys: ["bluetooth", "bt", "bluetooth on", "bluetooth off"], glyph: "bluetooth", sub: "Turns the adapter on or off  ·  stays open",
              sh: 'if bluetoothctl show | grep -q "Powered: yes"; then bluetoothctl power off >/dev/null && echo "Bluetooth off"; else rfkill unblock bluetooth; bluetoothctl power on >/dev/null && echo "Bluetooth on"; fi' },
            { id: "dnd", name: "Do not disturb", keys: ["do not disturb", "dnd", "silence", "notifications off", "focus"], glyph: "do_not_disturb_on", sub: "Toggles notification popups  ·  stays open",
              sh: 'q="qs -c nexus ipc call notifications"; if [ "$($q dnd)" = true ]; then $q setDnd false && echo "Do not disturb off"; else $q setDnd true && echo "Do not disturb on"; fi' },
            { id: "mute", name: "Mute / Unmute", keys: ["mute", "unmute", "sound off", "sound on"], glyph: "volume_off", sub: "Speakers  ·  stays open",
              sh: 'wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle || exit 1; qs -c nexus ipc call osdVolume trigger >/dev/null 2>&1; wpctl get-volume @DEFAULT_AUDIO_SINK@ | grep -q MUTED && echo "Sound muted" || echo "Sound on"' },
            { id: "micmute", name: "Mute microphone", keys: ["mute mic", "microphone", "mic", "unmute mic"], glyph: "mic_off", sub: "Default input  ·  stays open",
              sh: 'wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle || exit 1; wpctl get-volume @DEFAULT_AUDIO_SOURCE@ | grep -q MUTED && echo "Microphone muted" || echo "Microphone on"' },
            { id: "volup", name: "Volume up", keys: ["volume up", "louder"], glyph: "volume_up", sub: "+5 %  ·  stays open",
              // as the volume keys: sound comes back on, and the limit is the one of Settings > Sound > Over-amplification
              sh: 'l=1; [ "$(jq -r .audio.overAmplify ~/.config/nexusos/config.json 2>/dev/null)" = true ] && l=1.5; bash ~/.config/quickshell/nexus/scripts/media/volume.sh up 5 $l || exit 1; qs -c nexus ipc call osdVolume trigger >/dev/null 2>&1; LC_ALL=C wpctl get-volume @DEFAULT_AUDIO_SINK@ | awk \'{printf "Volume %.0f %%", $2*100}\'' },
            { id: "voldown", name: "Volume down", keys: ["volume down", "quieter", "softer"], glyph: "volume_down", sub: "−5 %  ·  stays open",
              sh: 'bash ~/.config/quickshell/nexus/scripts/media/volume.sh down 5 || exit 1; qs -c nexus ipc call osdVolume trigger >/dev/null 2>&1; LC_ALL=C wpctl get-volume @DEFAULT_AUDIO_SINK@ | awk \'{printf "Volume %.0f %%", $2*100}\'' },
            { id: "brightup", name: "Brightness up", keys: ["brightness up", "brighter", "brightness"], glyph: "brightness_high", sub: "Screen  ·  stays open",
              sh: 'qs -c nexus ipc call brightness increment >/dev/null && echo "Brightness up"' },
            { id: "brightdown", name: "Brightness down", keys: ["brightness down", "dimmer", "darker screen"], glyph: "brightness_low", sub: "Screen  ·  stays open",
              sh: 'qs -c nexus ipc call brightness decrement >/dev/null && echo "Brightness down"' }
        ]
        return c
    }
    readonly property var pageCommands: settingsPages.map(p => ({ id: "page:" + p.name, name: p.name, keys: p.keys, words: p.words, glyph: p.glyph, sub: "Settings", page: p.name, low: true }))
    property bool rdpInstalled: false
    Process {
        running: true
        command: ["test", "-x", root.home + "/.local/bin/nexus-rdpd"]
        onExited: code => root.rdpInstalled = code === 0
    }
    // programs that are not installed: ~/.local/bin/nexus-open offers them (Settings > Apps shows the list)
    property bool canGetApps: false
    FileView { path: root.home + "/.local/bin/nexus-open"; printErrors: false; onLoaded: root.canGetApps = true }
    function getCommand(kind, name) { return { id: "get:" + kind, name: name, keys: [], glyph: "download", sub: "None is installed yet", page: "Apps" } }
    function allCommands() { return builtinCommands.filter(c => c.id !== "rdp" || rdpInstalled).concat(pageCommands, scripts) }

    // one of its names is typed already and the text goes on towards its full name: it stays first ("lock", "lock s", "lock screen")
    function cmdBegun(c, q) {
        const p = Rank.plain(q)
        return !c.page && Rank.plain(c.name).startsWith(p) && c.keys.some(k => p.startsWith(Rank.plain(k) + " "))
    }
    function cmdScore(c, q) {
        if (q.length < 2 || (c.confirm && q.length < 3)) return 0
        const p = Rank.plain(q)
        let s = Rank.text(Rank.plain(c.name), p)
        for (const k of c.keys) s = Math.max(s, Rank.text(Rank.plain(k), p) * 0.95)
        if (c.low) s *= 0.97
        if (cmdBegun(c, q)) s = Math.max(s, 941)
        // half a name must not act before the page that fits ("volume": Sound, then Volume up)
        if (s < 940 && !c.id.startsWith("mode:") && !c.page && c.id !== "remind") s *= 0.9
        // a page's loose keywords rank below any command that has the word in its own name ("trash": Empty trash first)
        for (const k of (c.words ?? [])) s = Math.max(s, Rank.text(Rank.plain(k), p) >= 700 ? 460 : 0)
        return s >= 450 ? s : 0
    }

    function runCommand(c) {
        const offer = ({ "get:mail": "mail", "get:office": "office", "get:calendar": "calendar", "get:camera": "camera", "get:text": "editor" })[c.id] // these have one answer: ask at once
        if (offer) { hide(); Quickshell.execDetached([root.home + "/.local/bin/nexus-open", "offer", offer]); return }
        if (c.id.startsWith("mode:")) { enterMode(c.id.slice(5), false); return }
        if (c.id === "remind") { if (mode) leaveMode(); input.text = "remind "; onQueryEdited(input.text); return }
        if (c.sh) { runSwitch(c); return }
        if (c.script) { runScript(c); return }
        // screen tools start when the panel is really gone, so it is never in the picture
        if (c.ipc) { hide(); runAfterClose([nxdo, "Couldn't start: " + c.name, "--", "timeout", "5", "qs", "-c", "nexus", "ipc", "call"].concat(c.ipc)); return }
        hide()
        const ipc = ["qs", "-c", "nexus", "ipc", "call"]
        switch (c.id) {
        case "lock": Quickshell.execDetached([nxdo, "--lock"]); break
        case "restart": case "shutdown": case "logout": Hyprland.dispatch('hl.dsp.global("quickshell:sessionOpen")'); break
        case "display": Hyprland.dispatch('hl.dsp.global("quickshell:displayModeCycle")'); break
        case "clipclear": clipClearAll(); break
        case "darklight": Hyprland.dispatch('hl.dsp.global("quickshell:toggleLightDark")'); break
        case "themes":   // a "Theme" page if Settings has one, else Appearance
            launch(["sh", "-c", 'r=$(qs -c nexus ipc call settings page Theme 2>/dev/null); [ "$r" = ok ] || qs -c nexus ipc call settings page Appearance'], "Couldn't open Settings")
            break
        case "settings": launch(ipc.concat(["settings", "open", ""]), "Couldn't open Settings"); break
        case "wifi": Quickshell.execDetached([nxdo, "--wait", "Couldn't restart Wi-Fi", "--", "sh", "-c", "nmcli radio wifi off; sleep 3; nmcli radio wifi on"]); break
        case "rdp":
            Quickshell.execDetached([nxdo, "--wait", "Couldn't switch the remote desktop", "--", "sh", "-c", "if systemctl --user -q is-active nexus-rdp; then systemctl --user stop nexus-rdp; else systemctl --user start nexus-rdp; fi"])
            break
        default:
            // a single setting: its page, scrolled to the row and marked
            if (c.page && c.id.startsWith("row:")) launch(ipc.concat(["settings", "row", c.page, c.group ?? "", c.name]), "Couldn't open Settings")
            else if (c.page) launch(ipc.concat(["settings", "page", c.page]), "Couldn't open Settings")
        }
    }

    // ---------- script commands (~/.config/nexusos/commands) ----------
    function commandsRead() { if (query.length || mode === "cmds" || homeMode) rebuild() }
    function loadScripts() {
        if (scriptsLoaded) return
        scriptsLoaded = true
        if (!settingsPagesPath) settingsPagesPath = root.home + "/.config/quickshell/nexus/modules/settings/SettingsPages.qml"
        if (!settingRowsPath) settingRowsPath = root.home + "/.config/quickshell/nexus/modules/settings/settings_search_index.json"
        runP("scripts", ["sh", "-c",
            'd="$1"; [ -d "$d" ] || exit 0; for f in "$d"/*; do [ -f "$f" ] && [ -x "$f" ] || continue; h=$(head -n 30 "$f");' +
            ' g() { printf "%s\\n" "$h" | sed -n "s/^[#\\/; -]*@$1[[:space:]]*//p" | head -n 1; };' +
            ' printf "%s\\t%s\\t%s\\t%s\\n" "$f" "$(g title)" "$(g icon)" "$(g mode)"; done', "sh", commandsDir], out => {
            const list = []
            for (const line of out.split("\n")) {
                const p = line.split("\t")
                if (p.length < 4) continue
                const title = p[1] || p[0].split("/").pop().replace(/\.[^.]*$/, "")
                const ic = p[2].trim()
                const ascii = /^[a-z0-9_]+$/.test(ic)
                const m = ["silent", "output", "terminal", "markdown"].includes(p[3].trim()) ? p[3].trim() : "output"
                list.push({ id: "script:" + p[0], name: title, keys: [lower(title), lower(p[0].split("/").pop())],
                            glyph: ascii && ic ? ic : (ic ? "" : "terminal"), emoji: ascii ? "" : ic,
                            sub: "Script  ·  " + m, script: p[0], smode: m })
            }
            scripts = list
            commandsRead()
        })
    }
    readonly property var scriptRunner: ["python3", "-I", Quickshell.shellPath("files/run-script.py")]
    function runScript(c) {
        if (c.smode === "terminal") {
            hide()
            launch(["kitty", "--hold", c.script], "Couldn't open a terminal")
        } else if (c.smode === "silent") {
            hide()
            Quickshell.execDetached(["sh", "-c", 's=$1 n=$2; shift 2; o=$("$@" 30 400 "$s" | sed "s/&/\\&amp;/g; s/</\\&lt;/g; s/>/\\&gt;/g"); notify-send -a Spotlight -- "$n" "${o:-Done}"', "sh", c.script, c.name].concat(scriptRunner))
        } else {
            outTitle = c.name
            outText = ""
            outMarkdown = c.smode === "markdown"
            enterMode("out", false)
            runP("out", scriptRunner.concat(["20", outMarkdown ? "20000" : "200000", c.script]), out => {
                outText = out.replace(/\s+$/, "") || "(no output)"
                rebuild()
            })
        }
    }

    // ---------- process helpers: one live process per provider; stale results are dropped ----------
    function runP(name, cmd, cb) {
        killP(name)
        const g = (gens[name] ?? 0) + 1
        gens[name] = g
        const p = run(cmd, (out, code) => {
            if (gens[name] !== g) return
            delete procs[name]
            cb(out, code)
        })
        procs[name] = p
        return p
    }
    function killP(name) {
        gens[name] = (gens[name] ?? 0) + 1
        const p = procs[name]
        delete procs[name]
        if (p) p.running = false
    }

    // ---------- file index: built at idle priority at most every 10 min (started on open), kept in memory and filtered
    // per keystroke; no process per keystroke (DMS DSearchService / plocate idea: search a warm index). The list from
    // before is used until the new one is complete, and stays when making it fails.
    readonly property string fileIndexPath: root.home + "/.cache/nexus/spotlight-files.tsv"
    property string fileIndexSrc: ""         // set on the first open (nothing is read before Spotlight is used)
    // the list as it is in the file, one line per entry: "d<tab>depth<tab>path". One piece of text and not an object per
    // entry: 50 000 entries (the limit below) took 46 to 82 MB more as objects
    property string fileIndex: ""
    readonly property int fileIndexMax: 50000   // entries kept; files/filelist.py decides which when there are more
    property string fileIndexNote: ""           // set when the list is not complete
    property bool fileIndexLoaded: false
    property real fileIndexAt: 0
    property real fileIndexEvery: 600000
    property bool fileIndexFailed: false
    property string fileIndexKey: ""
    property var fileIndexProc: null
    FileView {
        path: root.fileIndexSrc
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            root.fileIndex = text()
            const more = /^# (\d+)(\+?)\n/.exec(root.fileIndex.slice(0, 40))
            const n = v => Number(v).toLocaleString(Qt.locale(), "f", 0)
            root.fileIndexNote = more ? (more[2] ? "More than " : "") + n(more[1]) + " files, " + n(root.fileIndexMax) + " are listed" : ""
            root.fileIndexLoaded = true
            if (root.open && root.query && (root.mode === "files" || root.mode === "")) { root.searchFiles(); root.rebuild() }
        }
    }
    function fileDirs() {
        const dirs = [].concat(prefs.folders ?? ["~"]).filter(f => typeof f === "string" && f).map(f => f.replace(/^~/, root.home))
        return dirs.concat(dirs.includes(root.home) ? [root.home + "/.config/nexusos"] : [])
    }
    function refreshFileIndex(force) {
        if (prefs.files === false && !force) return
        if (!fileIndexSrc) fileIndexSrc = fileIndexPath
        const dirs = fileDirs()
        const key = dirs.join("|")
        if (fileIndexProc || (Math.abs(Date.now() - fileIndexAt) < fileIndexEvery && key === fileIndexKey)) return
        fileIndexAt = Date.now(); fileIndexKey = key
        // not runP: closing Spotlight must not kill the build
        fileIndexProc = run(["nice", "-n", "19", "ionice", "-c3", "timeout", "90", "python3", "-I", Quickshell.shellPath("files/filelist.py"), fileIndexPath,
            String(fileIndexMax), "60"].concat(dirs), (out, code) => {
            root.fileIndexProc = null
            // at most 1 % of the time, also for a very big home folder or a slow disk
            root.fileIndexEvery = Math.max(600000, 100 * Math.min(90000, Date.now() - root.fileIndexAt))    // it is stopped after 90 s; a longer time was sleep
            root.fileIndexFailed = code !== 0      // the list from before stays
            if (code !== 0) console.warn("spotlight: the list of files was not renewed, files/filelist.py ended with code " + code)
        })
    }
    // ranks index entries whose name contains the query. "ü" is one letter or, in names from a Mac, a u and its dots
    function fileMatch(path, base, ql) {
        ql = ql.normalize("NFC"); base = base.normalize("NFC")
        if (!ql.includes("/")) return base.includes(ql)
        const p = lower(path.normalize("NFC")), t = lower(path.replace(root.home, "~").normalize("NFC"))
        return /^[~/]/.test(ql) ? t.startsWith(ql) || p.startsWith(ql) : t.includes(ql)
    }
    function searchFiles() {
        const q = query, deep = mode === "files", qp = q.toLowerCase().normalize("NFC")
        const pathQ = q.includes("/"), ql = pathQ ? qp.split("/").pop() : qp
        const list = [], all = fileIndex, want = pathQ && qp.startsWith("~") ? root.home + qp.slice(1) : qp
        // the rest of a line from the query on; without a "/" in the query only inside the name (no "/" may follow).
        // İ and ẞ by hand: "ignore case" does not pair them with their small letters
        const hits = new RegExp(want.replace(/[.*+?^${}()|[\]\\]/g, "\\$&").replace(/i\u0307/g, "(?:i\u0307|\u0130)").replace(/ß/g, "[ß\u1e9e]")
                                .replace(/[^\x00-\x7f]/g, c => c.normalize("NFD") === c ? c : "(?:" + c + "|" + c.normalize("NFD") + ")")
                                + (pathQ ? ".*$" : "[^/\\n]*$"), "gim")
        while (hits.test(all)) {
            const end = hits.lastIndex, p = all.slice(all.lastIndexOf("\n", end - 1) + 1, end).split("\t")
            if (p.length < 3) continue
            const f = { path: p[2], base: p[2].slice(p[2].lastIndexOf("/") + 1).toLowerCase().normalize("NFC"), dir: p[0] === "d", depth: parseInt(p[1]) }
            if (pathQ && !fileMatch(f.path, f.base, qp)) continue
            let s = 100 - f.depth * 6
            // prefer the user's own folders; deep source trees rank last
            if (root.preferredDirs.some(p => f.path.startsWith(p + "/"))) s += 80
            if (f.path.startsWith(root.home + "/src/")) s -= 60
            if (/(^|[\/._-])(backup|backups|bak|old|orig|rejected)([\/._\d-]|$)|~$/i.test(f.path.slice(root.home.length))) s -= 90
            if (f.base === ql) s += 200
            else if (f.base.startsWith(ql)) s += 120
            else if (f.base.split(/[\s\-_.]+/).some(w => w.startsWith(ql))) s += 60
            list.push({ path: f.path, dir: f.dir, depth: f.depth, s: s, i: list.length })
        }
        list.sort((a, b) => b.s - a.s || a.i - b.i) // sort() here mixes what is equal
        files = list.slice(0, deep ? 60 : 40)
        filesFor = q
    }

    // ---------- modes ----------
    // rest: text typed after a prefix (":smi" -> emoji mode with "smi"); it becomes the mode's query
    function enterMode(m, direct, rest) {
        mode = m
        snipDraft = null
        userPicked = false
        modeDirect = !!direct
        actionsOpen = false; confirmKey = ""
        input.text = rest ?? ""
        query = ""
        modeEntered()
        if (rest) onQueryEdited(rest)
        else rebuild()
        input.forceActiveFocus()
    }
    function modeEntered() {
        emojiFor = null
        if (mode === "clip") loadClips()      // refresh on every entry; the kept list shows meanwhile
        else if (mode === "win") loadWindows()
        else if (mode === "emoji") loadEmoji()
        else if (mode === "cmds") loadScripts()
        else if (mode === "files") refreshFileIndex(true)
        if (mode === "svc") { loadServices(); svcTimer.start() } else svcTimer.stop()
    }
    function leaveMode() {
        mode = ""
        snipDraft = null
        modeDirect = false
        actionsOpen = false; confirmKey = ""
        svcTimer.stop()
        input.text = ""
        onQueryEdited("")
        if (homeMode) loadClipHead()
    }

    // ---------- clipboard (cliphist) ----------
    SafeFile {
        id: pinsFile
        path: root.pinsPath
        label: "pinned clipboard items"
        kind: "array"
        // valid JSON that isn't a list ("null", "{}") made clipPins.forEach throw and clip mode empty
        onLoaded: { try { const v = JSON.parse(text()); root.clipPins = Array.isArray(v) ? v.filter(x => typeof (x?.image ?? x?.text) === "string") : [] } catch (e) { root.clipPins = [] } }
    }
    // text snippets: picked in clipboard mode, or typed by name in the main search
    property var snippets: ({ notes: "", list: [] })
    property var snipDraft: null         // { text
    readonly property string snippetsPath: root.home + "/.local/share/nexus/snippets.md"
    SafeFile {
        id: snippetsFile
        path: root.snippetsPath
        label: "snippets"
        kind: "text"
        watch: true
        onLoaded: { root.snippets = Snippets.parse(text()); if (root.open && root.mode === "clip") root.rebuild() }
        onLoadFailed: root.snippets = ({ notes: "", list: [] })
    }
    function saveSnippets(data) {
        snippets = data
        Quickshell.execDetached(["mkdir", "-p", root.home + "/.local/share/nexus"])
        snippetsFile.setText(Snippets.format(data))
    }
    function snipRow(s, sec) {
        return mk({ key: "snip:" + s.name, section: sec, title: s.name, subtitle: oneLine(s.text).slice(0, 120), glyph: "short_text", kind: "snip", text: s.text })
    }
    function snipItems(q, max, sec) {
        return snippets.list.filter(s => !q || lower(s.name).includes(q) || (mode === "clip" && lower(s.text).includes(q))).slice(0, max).map(s => snipRow(s, sec))
    }
    function snipAsk(text, was) {
        if (!text.trim()) { flash("Nothing to save"); return }
        if (mode !== "clip") enterMode("clip", false, "")
        snipDraft = { text: text, was: was ?? "" }
        input.text = was ?? ""
        onQueryEdited(input.text)
        if (was) input.selectAll()
    }
    function snipFromClip(it) {
        if (it.pin !== undefined) { snipAsk(it.text, ""); return }
        act(["cliphist", "decode", it.id], "That entry is no longer in the history", out => {
            if (!open) return
            if (out.length > maxKeep) failed("Too long for a snippet (more than 1 MB)"); else snipAsk(out, "")
        })
    }
    function snipCancel() { snipDraft = null; input.text = ""; onQueryEdited("") }
    function snipSave() {
        const name = Snippets.cleanName(input.text)
        if (!name || !snipDraft) return
        saveSnippets(Snippets.put(snippets, name, snipDraft.text, snipDraft.was))
        snipCancel(); flash("Saved “" + name + "”")
    }
    function savePins() {
        Quickshell.execDetached(["mkdir", "-p", root.home + "/.local/share/nexus"])
        pinsFile.setText(JSON.stringify(clipPins, null, 1))
    }
    // "id<TAB>text" lines -> entries; the first maxThumbs images get a thumbnail path
    function parseClips(out, maxThumbs) {
        const arr = []
        let images = 0
        for (const line of out.split("\n")) {
            const t = line.indexOf("\t")
            if (t < 0) continue
            const id = line.slice(0, t), txt = line.slice(t + 1)
            const m = /^\[\[ binary data (.*) \]\]$/.exec(txt)
            if (m) {
                const p = m[1].split(" ")         // 16 KiB png 310x110
                arr.push({ id: id, image: true, text: "Image  ·  " + (p[2] ?? "").toUpperCase() + " " + (p[3] ?? "").replace("x", "×") + "  ·  " + p[0] + " " + p[1],
                           thumb: images++ < maxThumbs && clipThumbs[id] ? root.thumbDir + "/" + id + ".png" : "" })
            } else arr.push({ id: id, image: false, text: txt })
        }
        return arr
    }
    // Home: only the newest 3 entries, no image decoding (noctalia ClipboardProvider: bounded list on open)
    function loadClipHead() {
        runP("cliphead", ["sh", "-c", "cliphist list 2>/dev/null | head -n 3"], out => {
            homeClips = parseClips(out, 0)
            if (homeMode) rebuild()
        })
    }
    // Clipboard mode: the history (newest 500) at once, with the thumbnails that are there (a line without a tab names one). Those
    // still missing of the first 40 images come after it, each written once as a small PNG at idle priority; old ones go once a day.
    property var clipThumbs: ({})       // ids with a thumbnail; a picture that can't be read has none and keeps its symbol
    function loadClips() {
        const clean = Date.now() - lastThumbClean > 86400000
        if (clean) lastThumbClean = Date.now()
        killP("clipthumb")
        runP("clip", ["sh", "-c",
            'd="$1"; mkdir -p "$d"; [ "$3" = 1 ] && { find "$d" -type f -mtime +7 -delete; rm -rf -- "$2"; } 2>/dev/null;' +
            ' for f in "$d"/*.png; do [ -s "$f" ] && { f=${f##*/}; printf "%s\\n" "${f%.png}"; }; done;' +
            ' cliphist -preview-width 2000 list 2>/dev/null | head -n 500', "sh", thumbDir, oldThumbDir, clean ? "1" : "0"], out => {
            const have = {}
            for (const line of out.split("\n")) if (/^\d+$/.test(line)) have[line] = true
            clipThumbs = have
            clips = parseClips(out, 40)
            clipsLoaded = true
            rebuild()
            makeThumbs(clips.filter(c => c.image).slice(0, 40).map(c => c.id).filter(id => !have[id]))
        })
    }
    function makeThumbs(ids) {
        if (!ids.length) return
        runP("clipthumb", ["sh", "-c", 'd="$1"; shift; t="$d/$$.tmp"; trap \'rm -f "$t"\' EXIT; trap exit TERM; for i in "$@"; do' +
            ' cliphist decode "$i" 2>/dev/null | nice -n 19 magick - -thumbnail "288x288>" "png:$t" 2>/dev/null && mv -f "$t" "$d/$i.png" && printf "%s\\n" "$i"; done', "sh", thumbDir].concat(ids), out => {
            const have = Object.assign({}, clipThumbs)
            for (const id of out.split("\n")) if (id) have[id] = true
            clipThumbs = have
            clips = clips.map(c => c.image && have[c.id] ? Object.assign({}, c, { thumb: root.thumbDir + "/" + c.id + ".png" }) : c)
            if (mode === "clip") rebuild()
        })
    }
    function oneLine(s) { return (s ?? "").replace(/\s+/g, " ").trim() }
    // shell prompts copied with a command ("┌─[user@host] - [~] - [date] └─[$] <> cmd") -> "cmd"
    function cleanTitle(s) {
        const one = oneLine(s)
        let t = one
        const m = /[└╰]─*\[[$#]\]\s*(?:<>)?\s*/.exec(t)
        if (m && t.slice(m.index + m[0].length).trim()) t = t.slice(m.index + m[0].length)
        t = t.replace(/^[\s\u2500-\u259F●•·]+/, "")
        t = t.replace(/^(\[[^\]]*\]\s*-?\s*)+/, "")
        t = t.replace(/^[\s\u2500-\u259F$#>]+/, "")
        return t.trim() || one
    }
    // the clipboard shows every entry in full; nothing is masked, hidden or redacted
    function clipRow(c, sec) {
        return mk({ key: "clip:" + c.id, section: sec, title: c.image ? c.text : cleanTitle(c.text).slice(0, 200),
                    glyph: c.image && c.thumb ? "" : (c.image ? "image" : "notes"), thumb: c.thumb ? "file://" + c.thumb : "",
                    tall: !!c.thumb, kind: "clip", id: c.id, isImage: c.image, preview: c.text })
    }
    function clipItems(q) {
        if (snipDraft) {
            const name = Snippets.cleanName(input.text)
            if (!name) return [info("Type a name for this snippet", oneLine(snipDraft.text).slice(0, 80), "short_text")]
            const taken = lower(name) !== lower(snipDraft.was) && snippets.list.some(s => lower(s.name) === lower(name))
            return [mk({ key: "snipsave", section: "Snippets", title: (taken ? "Replace snippet “" : "Save as “") + name + "”", subtitle: oneLine(snipDraft.text).slice(0, 120), glyph: "save", kind: "snipsave", text: snipDraft.text })]
        }
        const out = []
        clipPins.forEach((p, i) => {
            if (q && !lower(p.text ?? "image").includes(q)) return
            out.push(mk({ key: "pin:" + i, section: "Pinned", title: p.image ? "Pinned image" : cleanTitle(p.text).slice(0, 200), glyph: p.image ? "" : "push_pin",
                          thumb: p.image ? "file://" + p.image : "", tall: !!p.image, kind: "clip", pin: i, text: p.text ?? "", image: p.image ?? "" }))
        })
        for (const x of snipItems(q, 40, "Snippets")) out.push(x)
        for (const c of clips) {
            if (q && !lower(c.text).includes(q)) continue
            out.push(clipRow(c, "Recent"))
        }
        if (!out.length) out.push(!clipsLoaded ? info("Loading clipboard…", "", "hourglass_empty")
                                  : q ? info("No matching clipboard entries", "", "search_off")
                                  : info("Clipboard history is empty", "Copied text and images appear here", "content_paste"))
        return out
    }
    // copy (and paste into the window that had focus before Spotlight: Ctrl+V, or Ctrl+Shift+V in terminals).
    // nexus-paste-plain --key presses it through Hyprland, so it is V on every keyboard layout.
    function clipCopy(it, paste) {
        if (it.pin !== undefined && !it.image && tooLong(it.text)) { hide(); copyLong(it.text, paste); return }
        let src
        // read first, copy then: an entry that is gone from the history must not empty the clipboard
        const bad = ' || { "$3" --say "Couldn\'t copy it" "The clipboard is unchanged."; exit 1; }'
        if (it.pin !== undefined) src = (it.image ? '[ -s "$2" ] && wl-copy < "$2"' : 'printf %s "$2" | wl-copy') + bad
        else src = 'f=$(mktemp "${XDG_RUNTIME_DIR:-/tmp}/nexus-clip.XXXXXX") || exit 1; trap \'rm -f "$f"\' EXIT;' +
            ' cliphist decode "$1" > "$f" 2>/dev/null && [ -s "$f" ] || { "$3" --say "That entry is no longer in the history" "The clipboard is unchanged."; exit 1; };' +
            ' wl-copy < "$f"' + bad
        const pasteSh = '; NEXUS_PASTE_TO="$4" "$HOME/.local/bin/nexus-paste-plain" --key'
        const cmd = ["sh", "-c", src + (paste ? pasteSh : ""), "sh", it.id ?? "", it.image || it.text || "", nxdo, prevAddr]
        hide()
        if (paste) runAfterClose(cmd)
        else Quickshell.execDetached(cmd)
    }
    function pastePlain(it) {
        hide()
        if (it.pin !== undefined && tooLong(it.text)) { copyLong(it.text, true); return }
        const bin = root.home + "/.local/bin/nexus-paste-plain"
        runAfterClose(["env", "NEXUS_PASTE_TO=" + prevAddr, bin].concat(it.pin !== undefined ? ["--text", it.text] : ["--id", it.id]))
    }
    function clipTogglePin(it) {
        if (it.pin !== undefined) {
            // by its content: the row's number is old when the list changed since it was drawn
            const same = p => it.image ? p.image === it.image : !p.image && p.text === it.text
            const at = clipPins[it.pin] && same(clipPins[it.pin]) ? it.pin : clipPins.findIndex(same)
            if (at < 0) return
            clipPins = clipPins.filter((p, i) => i !== at)
            savePins(); rebuild(); flash("Unpinned")
            if (it.image && it.image.startsWith(root.home + "/.local/share/nexus/clip-pins/")) Quickshell.execDetached(["rm", "-f", "--", it.image])
        } else if (it.isImage) {
            const path = root.home + "/.local/share/nexus/clip-pins/" + it.id + "-" + Date.now() + ".png"
            act(["sh", "-c", 'mkdir -p "${2%/*}" && cliphist decode "$1" > "$2" && [ -s "$2" ] || { rm -f "$2"; exit 1; }', "sh", it.id, path], "Couldn't pin the picture", () => {
                clipPins = [{ image: path }].concat(clipPins)
                savePins(); rebuild(); flash("Pinned")
            })
        } else {
            act(["cliphist", "decode", it.id], "Couldn't pin it: the entry is gone from the history", out => {
                if (!out || out.length > maxKeep) { failed(out ? "Too long to pin (more than 1 MB)" : "Couldn't pin an empty entry"); return }
                clipPins = [{ text: out }].concat(clipPins.filter(p => p.text !== out))
                savePins(); rebuild(); flash("Pinned")
            })
        }
    }
    readonly property int maxKeep: 1048576   // pins and snippets are kept whole or not at all, never cut short
    // wipe cliphist, the live clipboard and cached thumbnails; pinned entries stay
    function clipClearAll() {
        act(["sh", "-c", 'cliphist wipe && wl-copy --clear && rm -rf -- "$1" "$2"', "sh", root.thumbDir, root.oldThumbDir], "The clipboard history was NOT cleared", () => {
            for (const k of ["clip", "clipthumb", "cliphead", "clipd"]) killP(k)     // read before the wipe: must not come back
            homeClips = []
            clips = []; clipsLoaded = true; clipDetail = ""; clipDetailId = ""
            if (root.open) rebuild()
            if (root.open) flash("Clipboard history cleared")
            else Quickshell.execDetached(["notify-send", "-a", "Spotlight", "-h", "int:transient:1", "--", "Clipboard history cleared"])
        })
    }
    function clipDelete(it) {
        if (it.pin !== undefined) { clipTogglePin(it); return }
        act(["sh", "-c", 'printf "%s\\t\\n" "$1" | cliphist delete && rm -f -- "$2/$1.png"', "sh", it.id, root.thumbDir], "Couldn't delete it", () => {
            clips = clips.filter(c => c.id !== it.id)
            homeClips = homeClips.filter(c => c.id !== it.id)
            rebuild(); flash("Deleted")
            if (homeMode) loadClipHead()
        })
    }
    Timer {
        id: clipDetailTimer
        interval: 60
        onTriggered: {
            const it = root.cur
            if (root.mode !== "clip" || !it || it.kind !== "clip" || it.pin !== undefined || it.isImage || root.clipDetailId === it.id) return
            const id = it.id
            // 4 bytes a letter at most, and one letter more than is shown
            root.runP("clipd", ["sh", "-c", 'cliphist decode "$1" | head -c 24004', "sh", id], out => {
                root.clipDetailCut = out.length > 6000
                root.clipDetailId = id; root.clipDetail = root.clipDetailCut ? out.slice(0, 6000).replace(/[\ud800-\udbff]$/, "") : out
            })
        }
    }

    // ---------- emoji (data: the shell's emoji list, ~1900 entries) ----------
    FileView {
        path: root.emojiPath
        printErrors: false
        onLoadFailed: if (root.emojiPath) root.emojiFailed = true
        onLoaded: {
            root.emojiFailed = false
            const t = text()
            const i = t.lastIndexOf("\n### DATA ###")
            const arr = []
            for (const line of (i >= 0 ? t.slice(i + 14) : "").split("\n")) {
                const sp = line.indexOf(" ")
                if (sp > 0) arr.push({ e: line.slice(0, sp), n: line.slice(sp + 1).trim() })
            }
            root.emojis = arr
            if (root.mode === "emoji") root.rebuild()
        }
    }
    function loadEmoji() {
        if (!emojiPath) { emojiFailed = false; emojiPath = root.home + "/.config/hypr/hyprland/scripts/fuzzel-emoji.sh" }
        if (!emojiNamesLoaded) {
            emojiNamesLoaded = true
            // Unicode names (GNOME Characters / macOS Character Viewer show only the name), once per session.
            // Old Unicode 1.0 names ("heavy black heart", "black sun with rays", "white medium star") are cut back
            // to the list's own CLDR name where they share the last word: ❤️ red heart, ☀️ sun, ⭐ star (as macOS)
            run(["python3", "-c",
                "import json,sys,re,unicodedata as u\n" +
                "t=open(sys.argv[1],encoding='utf-8').read(); i=t.rfind('\\n### DATA ###'); o={}\n" +
                "for l in (t[i+14:] if i>=0 else '').splitlines():\n" +
                " e=l.split(' ')[0]; c=[x for x in e if x not in '\\ufe0f\\u200d' and not 0x1f3fb<=ord(x)<=0x1f3ff]\n" +
                " if len(c)==1:\n" +
                "  try: n=u.name(c[0]).lower()\n" +
                "  except ValueError: continue\n" +
                "  L=l.split(' ')[1:6]; W=n.split(); old=re.search(r'\\b(black|white|heavy|medium|sign)\\b',n)\n" +
                "  for k,w in enumerate(reversed(W)):\n" +
                "   if w in L and (k==0 or old): n=' '.join(L[:L.index(w)+1]); break\n" +
                "  o[e]=n\n" +
                "print(json.dumps(o))", emojiPath], out => { try { root.emojiNames = JSON.parse(out) } catch (e) { root.emojiNamesLoaded = false } })
        }
    }
    property var emojiNames: ({})
    property bool emojiNamesLoaded: false
    property bool emojiFailed: false
    // the emoji's name: its Unicode name, else the first words of the list entry before its keywords repeat
    function emojiName(it) {
        let n = emojiNames[it.value]
        if (!n) {
            const w = (it.title ?? "").split(" "), out = []
            for (const x of w) { if (out.includes(x) || x.includes(":") || out.length >= 4) break; out.push(x) }
            n = out.join(" ")
        }
        return n ? n.charAt(0).toUpperCase() + n.slice(1) : "Emoji"
    }
    property var emojiShown: []
    property var emojiFor: null         // the search emojiShown answers; null: the page has just been opened
    property int emojiSel: 0
    readonly property int emojiCols: 10
    // the everyday answer for a generic word comes first (Unicode names alone rank ♥ "heart suit" over ❤️)
    readonly property var popularEmoji: ({ heart: "❤️", love: "❤️", smile: "🙂", happy: "😊", laugh: "😂", lol: "😂", like: "👍", thumbs: "👍",
        ok: "👌", fire: "🔥", star: "⭐", check: "✅", yes: "✅", no: "❌", thanks: "🙏", pray: "🙏", cry: "😢", sad: "😢", party: "🎉",
        eyes: "👀", rocket: "🚀", clap: "👏", wave: "👋", think: "🤔", cool: "😎", wink: "😉", kiss: "😘", angry: "😠", sun: "☀️", moon: "🌙" })
    function emojiItems(q) {
        let arr
        if (!q) {
            const rec = (usage.emoji ?? []).map(e => emojis.find(x => x.e === e)).filter(x => x)
            arr = rec.concat(emojis.filter(x => !(usage.emoji ?? []).includes(x.e)))
        } else {
            const words = q.split(/\s+/).filter(w => w)
            const stem = w => w.replace(/(ing|es|s|e)$/, "")
            const w0 = words[0], s0 = stem(w0)
            const hits = []
            emojis.forEach((x, i) => {
                const n = lower(x.n)
                if (!words.every(w => n.includes(w))) return
                const name = lower(emojiNames[x.e] ?? "") || n
                const nw = name.split(/[\s:-]+/), kw = n.split(/\s+/)
                const s = (popularEmoji[q] ?? "").replace(/\ufe0f/g, "") === x.e.replace(/\ufe0f/g, "") ? 120
                        : name === q ? 100 : name.startsWith(q) && !name.startsWith(q + " ") ? 90
                        : nw.some(w => w === w0 || (s0.length >= 3 && stem(w) === s0)) ? 70
                        : kw.some(w => w === w0) ? 60
                        : nw.some(w => w.startsWith(w0)) ? 50
                        : kw.some(w => w.startsWith(w0)) ? 30 : 10
                hits.push({ x: x, s: s, len: nw.length, i: i, u: (usage.emoji ?? []).includes(x.e) ? 1 : 0, cp: x.e.codePointAt(0) })
            })
            // (Unicode names are not CLDR names: ❤️ is "heavy black heart", so name length is only the last tie-break)
            hits.sort((a, b) => (b.s - a.s) || (b.u - a.u) || (a.cp - b.cp) || (a.len - b.len) || (a.i - b.i))
            arr = hits.map(h => h.x)
        }
        return (q ? arr.slice(0, 300) : arr).map(x => mk({ key: "emoji:" + x.e, section: "", title: x.n, emoji: x.e, kind: "emoji", value: x.e }))
    }
    function useEmoji(it, typeIt) {
        const u = usage
        u.emoji = [it.value].concat((u.emoji ?? []).filter(e => e !== it.value)).slice(0, 20)
        usage = u
        usageFile.setText(JSON.stringify(u))
        if (typeIt) typeText(it.value)
        else copyClose(it.value)
    }
    function emojiMove(dx, dy) {
        if (!emojiShown.length) return
        let i = emojiSel + dx + dy * emojiCols
        i = Math.max(0, Math.min(emojiShown.length - 1, i))
        selAnim = true
        emojiSel = i
        egrid.positionViewAtIndex(i, GridView.Contain)
    }

    // ---------- windows (all screens) ----------
    function loadWindows() {
        if (windowsLoaded || procs.win) return     // asked already: the next letter must not start it again
        runP("win", ["hyprctl", "clients", "-j"], out => {
            let arr = []
            try { arr = JSON.parse(out) } catch (e) {}
            const mons = {}
            for (const m of Hyprland.monitors.values) mons[m.id] = m.name
            windows = arr.filter(c => c.mapped !== false && (c.title || c.class))
                .sort((a, b) => (a.focusHistoryID ?? 99) - (b.focusHistoryID ?? 99))
                .map(c => {
                    const e = c.class ? DesktopEntries.heuristicLookup(c.class) : null
                    const ws = c.workspace?.id ?? 0
                    const wsName = c.workspace?.name ?? ""
                    return { addr: c.address, title: c.title || c.class, cls: c.class ?? "", app: e?.name ?? c.class,
                             icon: e?.icon ?? lower(c.class), ws: ws, mon: mons[c.monitor] ?? "",
                             wsLabel: ws < 0 ? (wsName.replace("special:", "").replace(/^./, s => s.toUpperCase()) || "Hidden") : ws === 0 ? "Hidden"
                                    : wsName && wsName !== String(ws) ? wsName : "Desktop " + ws }
                })
            windowsLoaded = true
            rebuild()
        })
    }
    // an app may ask to save first, or refuse: the list shows what is really there
    Timer { id: closedTimer; interval: 500; onTriggered: { root.windowsLoaded = false; root.killP("win"); root.loadWindows() } }
    function windowItems(q, max, sec, minScore) {
        const hits = []
        for (const w of windows) {
            const s = q ? Math.max(scoreText(lower(w.title), q), scoreText(lower(w.app), q) * 0.95, scoreText(lower(w.cls), q) * 0.9) : 1
            if (s <= (minScore ?? 0)) continue
            hits.push({ w: w, s: s, i: hits.length })
        }
        if (q) hits.sort((a, b) => b.s - a.s || a.i - b.i)
        return hits.slice(0, max).map(h => mk({ key: "win:" + h.w.addr, section: sec, title: h.w.title,
            subtitle: h.w.app + "  ·  " + h.w.wsLabel + (h.w.mon ? "  ·  " + h.w.mon : ""), icon: iconUrl(h.w.icon, "application-x-executable"),
            kind: "win", addr: h.w.addr, ws: h.w.ws, mon: h.w.mon }))
    }
    // bring = show it on the screen the user is on (its desktop moves here; minimized windows come back)
    function focusWindow(it, bring) {
        const fm = Hyprland.focusedMonitor
        const a = `"address:${it.addr}"`
        let lua = "if NXDESK then NXDESK.leave() end; "      // "show desktop" is on: back to the real one first
        // refused as long as a panel has the keyboard (this one still has it now): again until none has and the window is in front
        const again = `local n, t = 0; t = hl.timer(function() n = n + 1
            local w, held = hl.get_active_window(), NXMIN and NXMIN.coming and NXMIN.coming["${it.addr}"]
            for _, l in ipairs(hl.get_layers() or {}) do held = held or l.mapped and l.keyboard_interactivity == 1 end
            if n > 100 or not hl.get_window(${a}) or not held and w and w.address == "${it.addr}" then t:set_enabled(false) return end
            if not held then hl.dispatch(hl.dsp.focus({ window = ${a} })); hl.dispatch(hl.dsp.window.bring_to_top()) end
        end, { timeout = 10, type = "repeat" }); `
        lua += again
        if (bring && it.ws < 0) lua += `if NXMIN and NXMIN.restore("${it.addr}") then return end; hl.dispatch(hl.dsp.window.move({ workspace = hl.get_active_workspace().id, follow = false, window = ${a} })); `
        else if (bring && it.ws > 0 && it.mon && it.mon !== fm?.name) lua += `hl.dispatch(hl.dsp.focus({ workspace = ${it.ws}, on_current_monitor = true })); `
        lua += `hl.dispatch(hl.dsp.focus({ window = ${a} })); hl.dispatch(hl.dsp.window.bring_to_top()); `
        hide()
        Hyprland.dispatch(`function() ${lua} end`)
    }

    // ---------- services (read-only: status dots, logs) ----------
    readonly property var serviceDefs: [
        { u: "sshd", name: "OpenSSH Server", glyph: "terminal" },
        { u: "cloudflared", name: "Cloudflare Tunnel", glyph: "cloud" },
        { u: "nexus-rdp", name: "Remote desktop", glyph: "connected_tv", user: true },
        { u: "NetworkManager", name: "NetworkManager", glyph: "lan" },
        { u: "bluetooth", name: "Bluetooth", glyph: "bluetooth" },
        { u: "fprintd", name: "Fingerprint", glyph: "fingerprint" }
    ]
    Timer { id: svcTimer; interval: 2000; repeat: true; onTriggered: if (root.open && root.mode === "svc") { if (!root.procs.svc) root.loadServices() } else stop() }
    function loadServices() {
        const sys = serviceDefs.filter(d => !d.user).map(d => d.u)
        const usr = serviceDefs.filter(d => d.user).map(d => d.u)
        runP("svc", ["sh", "-c", 'p=Id,LoadState,ActiveState,SubState,ActiveEnterTimestamp; systemctl show --timestamp=unix -p $p "$@" 2>/dev/null; echo; systemctl --user show --timestamp=unix -p $p ' + usr.join(" ") + ' 2>/dev/null', "sh"].concat(sys), out => {
            const st = {}
            for (const block of out.split(/\n\s*\n/)) {
                const o = {}
                for (const l of block.split("\n")) { const i = l.indexOf("="); if (i > 0) o[l.slice(0, i)] = l.slice(i + 1) }
                if (o.Id) st[o.Id.replace(/\.service$/, "")] = o
            }
            services = serviceDefs.map(d => Object.assign({}, d, { st: st[d.u] ?? null })).filter(d => d.st?.LoadState !== "not-found")   // only what is installed
            if (mode === "svc") rebuild()
        })
    }
    function since(ts) {
        // "@1765300619" (systemctl --timestamp=unix) -> "up 10 h 46 min"
        const m = /@(\d+)/.exec(ts ?? "")
        if (!m) return ""
        const s = Math.max(0, Date.now() / 1000 - parseInt(m[1]))
        if (s < 3600) return "up " + Math.floor(s / 60) + " min"
        if (s < 86400) return "up " + Math.floor(s / 3600) + " h " + Math.floor(s % 3600 / 60) + " min"
        return "up " + Math.floor(s / 86400) + " d " + Math.floor(s % 86400 / 3600) + " h"
    }
    function serviceItems(q) {
        const src = services.length ? services : serviceDefs
        const hits = src.filter(d => !q || lower(d.name + " " + d.u).includes(q))
        if (!hits.length) return [info("No matching services", "Lists " + serviceDefs.map(d => d.name).join(", "), "search_off")]
        return hits.filter(d => !q || lower(d.name + " " + d.u).includes(q)).map(d => {
            const s = d.st
            const state = s ? s.ActiveState + (s.SubState && s.SubState !== s.ActiveState ? " (" + s.SubState + ")" : "") : "checking…"
            const up = s && s.ActiveState === "active" ? since(s.ActiveEnterTimestamp) : (d.u === "fprintd" && s ? "starts on demand" : "")
            return mk({ key: "svc:" + d.u, section: "Services  ·  read-only", title: d.name, subtitle: d.u + (d.user ? " (user)" : "") + "  ·  " + state + (up ? "  ·  " + up : ""),
                        glyph: d.glyph, dot: !s ? "" : s.ActiveState === "active" ? "ok" : s.ActiveState === "failed" ? "err" : "off",
                        kind: "svc", unit: d.u, user: !!d.user, status: state })
        })
    }
    function serviceLogs(it) {
        hide()
        launch(["kitty", "--title", it.title + " logs", "journalctl"].concat(it.user ? ["--user"] : []).concat(["-u", it.unit, "-n", "200", "-f"]), "Couldn't open the logs")
    }

    // ---------- translate (translate-shell) ----------
    function trParse(raw) {
        const m = /^:([a-zA-Z-]{2,8})\s+([\s\S]*)$/.exec(raw)
        return m ? { lang: m[1], text: m[2].trim() } : { lang: prefs.translateTo || "en", text: raw.trim() }
    }
    function trItems(raw) {
        const p = trParse(raw)
        if (!p.text) return [info("Type text to translate  ·  tr :de good morning  (default → " + (prefs.translateTo || "en") + ")")]
        if (trFor === raw && trValue) return [mk({ key: "tr", section: "Translation  →  " + p.lang, title: trValue, glyph: "translate", kind: "tr", value: trValue, lang: p.lang, text: p.text,
                                                   subtitle: lower(trValue.trim()) !== lower(p.text) ? ""
                                                           : trCodes.length && !trCodes.includes(p.lang) ? "Unknown language “" + p.lang + "”  ·  try de, fr, es, hi, ja or zh-CN"
                                                           : "Already in “" + p.lang + "”  ·  pick a language: tr :de " + p.text })]
        if (trFor === raw) return [info("No translation (offline?)")]
        return [info("Translating…")]
    }
    property var trCodes: []            // trans -list-codes (offline), read once
    property bool trCodesAsked: false
    Timer {
        id: trTimer
        interval: 250        // network round trip per call: a slightly longer debounce than local providers
        onTriggered: {
            const raw = root.query
            const p = root.trParse(raw)
            if (!p.text) return
            if (!root.trCodesAsked) {
                root.trCodesAsked = true
                root.run(["trans", "-list-codes"], out => { root.trCodes = out.split("\n").map(x => x.trim()).filter(x => x); if (root.mode === "tr") root.rebuild() })
            }
            // the space: trans reads the file of a text that starts with file:// and opens the page of one with https://
            root.runP("tr", ["timeout", "8", "trans", "-b", "-no-ansi", ":" + p.lang, "--", " " + p.text], out => {
                root.trFor = raw
                root.trValue = out.trim()
                root.rebuild()
            })
        }
    }

    // ---------- time zones: "time in tokyo" (tzdata, offline) ----------
    Timer {
        id: tzTimer
        interval: 50
        onTriggered: {
            const q = root.query
            const m = /^(?:time|now)\s+in\s+(.+)$/i.exec(q)
            if (!m) return
            root.runP("tz", ["sh", "-c", Zones.FIND, "sh", Zones.place(m[1]), root.clock12 ? "%-I:%M %p" : "%H:%M"], out => {
                const p = out.trim().split("|")
                if (p.length === 2) { root.tzFor = q; root.tzValue = p[0]; root.tzSub = p[1] }
                else { root.tzFor = ""; root.tzValue = "" }
                root.rebuild()
            })
        }
    }

    // ---------- result builders ----------
    function mk(o) {
        return Object.assign({ key: "", section: "", title: "", subtitle: "", icon: "", glyph: "", emoji: "", thumb: "", dot: "", kind: "info", danger: false, tall: false }, o)
    }
    function info(text, hint, glyph) { return mk({ key: "info:" + text, section: modeInfo[mode]?.name ?? "", title: text, glyph: glyph ?? "info", kind: "info", hint: hint ?? "" }) }
    // a lone info row is shown as a centred empty state (icon, line, hint), like the Dashboard's
    readonly property bool clipWide: mode === "clip" && items.some(i => i.tall)   // the wide icon column only when a picture is listed
    readonly property bool emptyView: items.length === 1 && items[0].kind === "info" && mode !== "out" && mode !== "emoji"

    readonly property bool decimalComma: Qt.locale().decimalPoint === ","
    function calcResult(raw, forced) {
        if (prefs.calculator === false && !forced) return null
        const instant = Calc.looksArithmetic(raw) ? Calc.evaluate(raw, decimalComma) : null
        // a comma can mean two things: show the sum as it was read ("12*7.5")
        if (instant !== null) return { value: decimalComma ? instant.replace(".", ",") : instant, expr: raw.includes(",") && !decimalComma ? Calc.read(raw, false).trim() : raw }
        if (calcFor === raw && calcValue !== "") return { value: calcValue, expr: raw }
        if (calcValue !== "" && raw.startsWith(calcFor) && (forced || Calc.looksQalc(raw))) return { value: calcValue, expr: calcFor } // keep while qalc catches up
        return null
    }
    function shortNum(v) { return Calc.short(v) }
    function calcItems(raw) {
        const out = []
        const calc = raw ? calcResult(raw, true) : null
        if (calc) out.push(mk({ key: "calc", section: "Calculator", title: shortNum(calc.value), subtitle: calc.expr + (shortNum(calc.value) !== calc.value ? "  ·  " + calc.value : ""), glyph: "calculate", kind: "calc", value: calc.value, expr: calc.expr }))
        if (tzFor === raw && tzValue) out.push(mk({ key: "tz", section: "Time", title: tzValue, subtitle: tzSub, glyph: "schedule", kind: "calc", value: tzValue, expr: raw }))
        const failed = raw && (calcFailFor === raw || (Calc.looksArithmetic(raw) && Calc.evaluate(raw, decimalComma) === null))
        if (!out.length) out.push(failed ? info("No result for “" + raw + "”", "Try 5 km to mi  ·  10 usd to eur  ·  sqrt(2)*pi  ·  time in tokyo", "calculate")
                                         : info(raw ? "…" : "5 km to mi  ·  10 usd to eur  ·  sqrt(2)*pi  ·  time in tokyo  ·  now to UTC+9"))
        return out
    }
    function fileItems(q, max, sec, skipKey) {
        if (filesFor === "" || !q.startsWith(filesFor.toLowerCase())) return []
        const out = []
        for (const f of files) {
            if (!fileMatch(f.path, lower(f.path.split("/").pop()), q) || "file:" + f.path === skipKey) continue
            if (out.length >= max) break
            out.push(fileItem(f, sec))
        }
        return out
    }
    function fileItem(f, sec) {
        return mk({ key: "file:" + f.path, section: sec, title: f.path.split("/").pop(), subtitle: f.path.replace(root.home, "~").replace(/\/[^/]*$/, "") || "/",
                    icon: iconUrl(fileIcon(f.path, f.dir), "text-x-generic"), kind: "file", path: f.path, dir: f.dir })
    }
    function cmdItem(c, sec) {
        return mk({ key: "cmd:" + c.id, section: sec, title: c.name, subtitle: c.sub ?? "", glyph: c.glyph ?? "", emoji: c.emoji ?? "", kind: "cmd", cmd: c, danger: !!c.confirm && sec !== "Top Hit" })
    }

    function rebuild() {
        if (!open) return       // a late answer: the panel fades out as it is, and holds no rows while closed
        const raw = root.query
        const q = raw.toLowerCase()
        const prevKey = cur?.key ?? ""
        const prevWasTop = mode === "emoji" ? emojiSel <= 0 : (!userPicked || list.currentIndex <= 0)
        let out = []
        switch (mode) {
        case "clip": out = clipItems(q); break
        case "win":
            out = windowItems(q, 60, "Windows")
            if (!out.length) out = [windowsLoaded ? info(q ? "No matching windows" : "No open windows", q ? "" : "Super+Tab shows all desktops", q ? "search_off" : "select_window")
                                                  : info("Loading windows…", "", "hourglass_empty")]
            break
        case "svc": out = serviceItems(q); break
        case "cmds": out = commandItems(q); break
        case "tr": out = trItems(raw); break
        case "calc": out = calcItems(raw); break
        case "files":
            out = fileItems(q, 40, fileIndexNote ? "Files  ·  the list is not complete" : "Files")
            if (out.length && fileIndexNote) out.push(Object.assign(info("Some files are not listed"), { subtitle: fileIndexNote }))
            if (!out.length) out = [!q ? info("Type a file or folder name", "Searches your home folder  ·  hidden folders are skipped", "folder_open")
                                    : fileIndexLoaded ? info("No files found", fileIndexNote ? fileIndexNote + ". The deepest ones in the biggest folders are left out." : "The index refreshes every 10 minutes", "search_off")
                                    : fileIndexFailed ? info("Files can't be searched now", "The list of files couldn't be made. Spotlight tries again later.", "error")
                                    : info("Indexing files…", "", "hourglass_empty")]
            break
        case "out":
            out = outText === "" ? [info("Running " + outTitle + "…")]
                : outItems(q)
            break
        case "emoji": {
            const next = emojiItems(q), was = emojiShown[emojiSel]?.value
            // a late answer for the same search: the chosen one stays chosen
            const keep = emojiFor === q && emojiSel > 0 ? next.findIndex(x => x.value === was) : 0
            const same = emojiFor === q && next.length === emojiModel.count && next.every((x, i) => x.value === emojiShown[i].value)
            emojiShown = next
            if (!next.length && !q && view !== "emoji") return     // still being read: the page before stays as it is
            emojiFor = q
            items = []
            resultModel.clear()
            if (same) return
            emojiModel.clear()
            for (const it of next) emojiModel.append({ e: it.emoji })
            selAnim = false
            emojiSel = Math.max(0, keep)
            if (emojiSel) egrid.positionViewAtIndex(emojiSel, GridView.Contain)
            else egrid.positionViewAtBeginning()
            Qt.callLater(() => root.selAnim = true)
            return
        }
        default:
            if (q.length === 0) { setItems(appsMode ? [] : homeItems(), prevKey, prevWasTop); return }
            out = mixedItems(raw, q)
        }
        setItems(out, prevKey, prevWasTop)
    }

    // the output of a script, line by line; what is typed filters it
    function outItems(q) {
        const lines = outText.split("\n").filter(l => l.trim() && (!q || outMarkdown || lower(l).includes(q)))
        if (!lines.length) return [Object.assign(info("No matching lines", "", "search_off"), { subtitle: outText.endsWith("only the beginning is here.") ? "Only the beginning of the output is here" : "" })]
        const out = lines.slice(0, 200).map((l, i) => mk({ key: "out:" + i, section: outTitle, title: l, kind: "out", value: l }))
        if (lines.length > 200) out.push(Object.assign(info((lines.length - 200) + " more lines", "", "more_horiz"), { subtitle: "Type to filter them" }))
        return out
    }

    // home: frequently used apps, pinned commands (Ctrl+Shift+P on any command), the last clipboard items
    readonly property var defaultHomePins: ["mode:clip", "darklight", "mode:svc"]
    function homePins() { return usage.homePins ?? defaultHomePins }
    function setHomePin(id, pin) {
        const u = usage
        const l = homePins().filter(x => x !== id)
        u.homePins = pin ? l.concat([id]) : l
        usage = u
        usageFile.setText(JSON.stringify(u))
        flash(pin ? "Pinned to Home" : "Removed from Home")
        rebuild()
    }
    function homeItems() {
        const out = []
        for (const e of freqApps.slice(0, 3))
            out.push(mk({ key: "app:" + e.id, section: "Frequently used", title: e.name, icon: iconUrl(e.icon, "application-x-executable"), kind: "app", entry: e }))
        if (homePins().some(id => /^(script|page):/.test(id))) loadScripts()    // these are not known until they are read
        const all = allCommands()
        for (const id of homePins()) {
            const c = all.find(x => x.id === id)
            if (c) out.push(cmdItem(c, "Pinned"))
        }
        for (const c of homeClips) out.push(clipRow(c, "Clipboard"))
        return out
    }

    // every command, grouped; filtered when there is a query
    function commandItems(q) {
        const groups = [["Providers", c => c.id.startsWith("mode:")], ["System", c => !c.id.startsWith("mode:") && !c.page && !c.script],
                        ["Scripts", c => !!c.script], ["Settings", c => !!c.page]]
        const all = allCommands()
        const out = [], parts = []
        groups.forEach(([sec, f], gi) => {
            let list = all.filter(f).map((c, i) => ({ c: c, i: i, s: q ? Math.max(cmdScore(c, q), scoreText(lower(c.name), q)) : 0 }))
            if (q) list = list.filter(x => x.s > 0).sort((a, b) => b.s - a.s || a.i - b.i)
            parts.push({ sec: sec, list: list, best: list.length ? list[0].s : 0, gi: gi })
        })
        if (q) parts.sort((a, b) => (b.best - a.best) || (a.gi - b.gi))
        for (const p of parts) for (const x of p.list) out.push(cmdItem(x.c, p.sec))
        if (!out.length) out.push(info("No matching commands", "", "search_off"))
        return out
    }

    function mixedItems(raw, q, corrected) {
        const out = []
        const calc = calcResult(raw, false)
        const tz = tzFor === raw && tzValue ? tzValue : ""

        // applications
        const seen = {}
        const apps = []
        for (const a of (prefs.apps ? rankApps : [])) {
            const s = appScore(a, q)
            if (s <= 0 || seen[a.name] || (lower(a.name) !== lower(q) && isHidden(a.id))) continue
            seen[a.name] = true
            const typo = s <= 300 && appIsTypo(a.e, q)
            apps.push({ s: s, typo: typo, order: 0, key: "app:" + a.id, item: sec => mk({ key: "app:" + a.id, section: sec, title: a.name, subtitle: Rank.about(a), icon: iconUrl(a.e.icon, "application-x-executable"), kind: "app", entry: a.e, typo: typo }) })
        }

        // commands (system, modes, scripts), settings, and what is not installed but asked for ("chrome" without a browser)
        const cmds = []
        const cmd = (c, s, order) => cmds.push({ c: c, s: s, order: order, key: "cmd:" + c.id, item: sec => cmdItem(c, sec) })
        if (prefs.system !== false) {
            for (const c of allCommands()) if (!c.page) { const s = cmdScore(c, q); if (s > 0) cmd(c, s, 1) }
            for (const x of settingItems(q, 5)) cmd(x.c, x.s, 2)
        }
        if (canGetApps) for (const o of Rank.offers(q, rankApps)) cmd(getCommand(o.kind, o.name), o.score, 3)
        // best first; the same words always give the same order
        const byScore = (a, b) => b.s - a.s || a.order - b.order || (a.key < b.key ? -1 : a.key > b.key ? 1 : 0)
        apps.sort(byScore)
        cmds.sort(byScore)
        const safe = x => !x.c.confirm || lower(x.c.name) === q || x.c.keys.some(k => k === q && k.includes(" ")) || cmdBegun(x.c, q)

        const fileHits = prefs.files && q.length >= 2 ? fileItems(q, 40, "Files") : []
        // letters inside a word of a file name ("chrome" in "Night monochrome"): listed, never what Enter opens by itself
        for (const f of fileHits) if (!q.includes("/") && Rank.text(Rank.plain(f.title), Rank.plain(q)) < 700) f.typo = true
        const fileTop = fileHits.length ? files.find(f => f.depth <= 2 && lower(f.path.split("/").pop()).startsWith(q) && "file:" + f.path === fileHits[0].key) : null

        // top hit: reminder > calculator > time > the best of apps, commands and settings > a file whose name starts like this
        let topKey = ""
        const rem = remindItems(raw)
        for (const x of rem) out.push(x)
        const best = apps.filter(x => x.s >= 450).concat(cmds.filter(safe)).sort(byScore)[0]
        if (rem.length) topKey = rem[0].key
        else if (calc) { out.push(mk({ key: "calc", section: "Top Hit", title: shortNum(calc.value), subtitle: calc.expr + (shortNum(calc.value) !== calc.value ? "  ·  " + calc.value : ""), glyph: "calculate", kind: "calc", value: calc.value, expr: calc.expr })); topKey = "calc" }
        else if (tz) { out.push(mk({ key: "tz", section: "Top Hit", title: tz, subtitle: tzSub, glyph: "schedule", kind: "calc", value: tz, expr: raw })); topKey = "tz" }
        else if (best && (best.s >= 700 || !fileTop)) { out.push(best.item("Top Hit")); topKey = best.key }
        else if (fileTop) { out.push(fileItem(fileTop, "Top Hit")); topKey = "file:" + fileTop.path }

        // a snippet whose name starts with what was typed
        if (q.length >= 2) for (const x of snippets.list.filter(x => lower(x.name).startsWith(q)).slice(0, 3)) out.push(snipRow(x, "Snippets"))
        let n = 0
        const didYouMean = [], listApps = [], listCmds = []
        for (const x of apps) {
            if (x.key === topKey) continue
            if (x.typo) { if (didYouMean.length < 2) didYouMean.push(x.item("Did you mean")); continue }
            if (n++ >= maxApps) break
            listApps.push(x)
        }
        for (const x of cmds) if (x.key !== topKey && listCmds.length < 6) listCmds.push(x)
        // programs first, unless a command or setting fits much better than the best of them
        const cmdsFirst = listCmds.length > 0 && (!listApps.length || (listApps[0].s < 700 && listCmds[0].s >= 700))
        if (cmdsFirst) for (const x of listCmds) out.push(x.item("Commands and settings"))
        for (const x of listApps) out.push(x.item("Apps"))
        if (!cmdsFirst) for (const x of listCmds) out.push(x.item("Commands and settings"))
        if (q.length >= 2) for (const w of windowItems(q, 3, "Windows", 500)) out.push(w)
        n = 0
        for (const f of fileHits) {
            if (f.key === topKey) continue
            if (n++ >= maxFiles) break
            out.push(f)
        }
        if (!out.length && !corrected) { // nothing fits: a typing mistake?
            const names = rankApps.map(a => a.name).concat(...allCommands().filter(c => !c.page).map(c => [c.name].concat(c.keys)))
            const word = Rank.correct(q, names)
            if (word) for (const x of mixedItems(word, word, true)) {
                if (["web", "info", "file", "calc"].includes(x.kind) || out.length >= 6) continue
                x.section = "Did you mean “" + word + "”?"
                if (x.kind === "cmd") x.typo = !x.cmd.page && !x.cmd.id.startsWith("mode:") // never runs an action by Enter alone
                out.push(x)
            }
        }
        if (corrected) return out
        if (!out.length) for (const d of didYouMean) if (lower(d.title)[0] === q[0] || lower((d.entry.command ?? [])[0]).split("/").pop()[0] === q[0]) out.push(d)
        const browser = Rank.has("web", rankApps)
        if (prefs.web && (browser || canGetApps)) out.push(mk({ key: "web", section: "Web", title: "Search the web for “" + raw + "”", subtitle: browser ? "" : "Needs a web browser: shows which ones you can get",
            icon: iconUrl(DesktopEntries.byId("brave-browser") ? "brave-browser" : "web-browser", "web-browser"), kind: "web", noBrowser: !browser }))
        if (!out.length) out.push(info("No results for “" + raw + "”", "Check the spelling, or try fewer letters", "search_off"))
        return out
    }

    // reminders (Remind.js parses, ~/.local/bin/nexus-reminder keeps and fires them; Omarchy omarchy-reminder)
    property var reminders: []
    property bool remindShown: false // the list is read once, when the query becomes a reminder
    function loadReminders() {
        runP("remind", [root.home + "/.local/bin/nexus-reminder", "list", "--json"], out => {
            try { root.reminders = JSON.parse(out) } catch (e) { root.reminders = [] }
            root.rebuild()
        })
    }
    function remindTime(ms) {
        const d = new Date(ms), days = Math.round((new Date(ms).setHours(0, 0, 0, 0) - new Date().setHours(0, 0, 0, 0)) / 864e5)
        return (days === 0 ? "Today" : days === 1 ? "Tomorrow" : Qt.formatDate(d, "ddd d MMM")) + ", " + Qt.formatTime(d, clock12 ? "h:mm AP" : "HH:mm") + "  ·  " + Remind.left(ms - Date.now())
    }
    function remindItems(raw) {
        const r = Remind.parse(raw, Date.now(), clock12)
        if (!r) return []
        const out = [r.at ? mk({ key: "remind", section: "Top Hit", title: r.text || "Reminder", subtitle: remindTime(r.at), glyph: "alarm", kind: "remind", expr: raw })
                          : mk({ key: "remind:help", section: "Reminder", title: r.text ? "When?  Add a time: in 20 min, at 15:30, friday at 17:00, in 2 weeks" : "remind 20 check the oven", subtitle: "remind me in 1 h to call home  ·  remind me to leave at 15:30", glyph: "alarm", kind: "info" })]
        for (const p of reminders) out.push(mk({ key: "rem:" + p.id, section: "Pending reminders  ·  kept after a restart", title: p.text, subtitle: remindTime(p.at * 1000), glyph: "alarm_on", kind: "pending", rid: p.id }))
        return out
    }

    property bool filling: false        // rows are being created for a new result list
    function setItems(out, prevKey, prevWasTop) {
        const prevIndex = list.currentIndex
        selAnim = false
        items = out
        // update rows in place (delegates are reused, not recreated); only changed rows are written
        const roles = ["key", "section", "title", "subtitle", "icon", "glyph", "emoji", "thumb", "dot", "kind", "tall"]
        for (let i = 0; i < out.length; i++) {
            const it = out[i]
            const row = {}
            for (const r of roles) row[r] = it[r]
            if (i >= resultModel.count) { resultModel.append(row); continue }
            const old = resultModel.get(i)
            if (roles.some(r => old[r] !== row[r])) resultModel.set(i, row)
        }
        if (resultModel.count > out.length) resultModel.remove(out.length, resultModel.count - out.length)
        // a changed `section` role redraws the header but leaves the rows where they were: lay out again now
        filling = true
        list.forceLayout()
        filling = false
        // never preselect Restart Wi-Fi / Toggle remote desktop unless typed in full (then it is the Top Hit)
        // never preselect a dangerous command, nor a "Did you mean" guess while anything else is listed
        let idx = out.findIndex(it => !it.danger && !it.typo)
        if (idx < 0) idx = Math.max(0, out.findIndex(it => !it.danger))
        // snippets come first in the clipboard list, but Super+V, Enter still pastes the last thing copied
        if (mode === "clip" && !query && out[idx]?.kind === "snip") idx = Math.max(0, out.findIndex(it => it.kind === "clip"))
        if (!prevWasTop && prevKey) {
            const j = out.findIndex(it => it.key === prevKey)
            // the chosen row is gone (deleted, closed): the one that took its place, not the top of the list
            const k = Math.min(prevIndex, out.length - 1)
            if (j >= 0) idx = j
            else if (k >= 0 && !out[k].danger && !out[k].typo) idx = k
        }
        list.currentIndex = out.length ? idx : -1
        if (idx === 0) list.positionViewAtBeginning()
        else list.positionViewAtIndex(idx, ListView.Contain)
        Qt.callLater(() => root.selAnim = true)
    }

    function onQueryEdited(text) {
        userPicked = false
        // optional prefixes switch provider: "cb ", ":", "w ", "tr ", "=", "f ", "svc "
        // (DMS DLauncherV2 / noctalia: the prefix is parsed, never applied from inside the edit handler).
        // The mode switch runs on the next tick through enterMode(), the one entry point for every mode.
        if (mode === "") {
            const m = /^(cb|w|tr|f|svc)\s([\s\S]*)$/.exec(text) ?? /^([:=>])([\s\S]*)$/.exec(text)
            if (m) {
                const nm = ({ cb: "clip", w: "win", tr: "tr", f: "files", svc: "svc", ":": "emoji", "=": "calc", ">": "cmds" })[m[1]]
                const typed = text
                Qt.callLater(() => {
                    if (root.open && root.mode === "" && input.text === typed) root.enterMode(nm, false, m[2])
                })
                return
            }
        }
        if (mode === "emoji" && text.startsWith(":")) { text = text.slice(1); input.text = text }
        query = mode === "tr" ? text.replace(/^\s+/, "") : text.trim()
        menuEntry = null
        actionsOpen = false
        confirmKey = ""
        if (query.length === 0 && mode === "") { gridSel = -1; grid.positionViewAtBeginning() }
        const calcy = mode === "calc" || (mode === "" && prefs.calculator !== false)
        if (calcy && query && (mode === "calc" || Calc.looksQalc(query)) && !Calc.looksArithmetic(query)) calcTimer.restart()
        if (calcy && /^(time|now)\s+in\s+\S/i.test(query)) tzTimer.restart()
        if ((mode === "" && prefs.files && query.length >= 2) || (mode === "files" && query.length >= 1)) searchFiles()
        else { files = []; filesFor = "" }
        if (mode === "tr" && query) trTimer.restart()
        if (mode === "" && query.length >= 2) { loadScripts(); loadWindows() }
        const remindy = mode === "" && Remind.parse(query, 1, false) !== null
        if (remindy && !remindShown) loadReminders()
        remindShown = remindy
        requestRebuild()
    }

    // leading-edge debounce (DMS DLauncherV2 Controller.requestSearch, MIT): rebuild at once when idle,
    // coalesce a burst of keystrokes into one trailing rebuild. Keys flush a pending rebuild first.
    property bool rebuildPending: false
    function requestRebuild() {
        if (rebuildDebounce.running) { rebuildPending = true; rebuildDebounce.restart(); return }
        rebuildPending = false
        rebuild()
        rebuildDebounce.restart()
    }
    function flushRebuild() {
        if (!rebuildPending) return
        rebuildPending = false
        rebuildDebounce.stop()
        rebuild()
    }
    Timer { id: rebuildDebounce; interval: 24; onTriggered: if (root.rebuildPending) { root.rebuildPending = false; root.rebuild() } }

    // what qalc gets: "10 km in miles" -> "to" (qalc reads "in" as inches), bare f / c / k -> °F / °C / K
    // (Raycast / macOS Spotlight accept both "in" and "to")
    // qalc dates: "\"2026-12-11T02:15:56+09:00\"" -> "2:15 AM  ·  Friday 11 December  ·  UTC+09:00" (OS time format)
    function prettyDate(v) {
        const m = /^"?(\d{4})-(\d\d)-(\d\d)(?:T(\d\d):(\d\d)(?::\d\d)?([+-]\d\d:\d\d|Z)?)?"?$/.exec(v ?? "")
        if (!m) return v
        const d = new Date(+m[1], +m[2] - 1, +m[3], +(m[4] ?? 0), +(m[5] ?? 0))
        const day = Qt.formatDate(d, "dddd d MMMM yyyy")
        if (m[4] === undefined) return day
        return Qt.formatTime(d, clock12 ? "h:mm AP" : "HH:mm") + "  ·  " + day + (m[6] ? "  ·  UTC" + (m[6] === "Z" ? "" : m[6]) : "")
    }
    property string calcFailFor: ""     // qalc had no answer for this query: "No result" instead of "…"
    Timer {
        id: calcTimer
        interval: 120
        onTriggered: {
            const q = root.query, ex = Calc.qalcExpr(q, root.decimalComma)
            const fail = () => { root.calcFor = ""; root.calcValue = ""; root.calcFailFor = q; root.rebuild() }
            // degrees, as macOS Spotlight / Raycast: sin(90) = 1
            root.runP("calc", ["qalc", "-t", "-s", "angle 2", " " + ex], out => {
                if (q !== root.query) return
                const v = out.trim().split("\n").pop().trim()
                // words read as a product of units ("how to" -> "100 t·B²") are not an answer
                const junk = /[·²³⁴⁵⁶⁷⁸⁹]/.test(v) && !/[*^·×]|[a-z]\d/i.test(q)
                if (!v || v === q || v.replace(/\s+/g, "") === q.replace(/\s+/g, "") || junk || /error|warning/i.test(v)) return fail()
                if (/[()]/.test(v) && !/[()]/.test(q)) return fail()       // "1 usd to xyz" -> "$(xyz) / (xyz)"
                const set = val => { const day = root.prettyDate(val); val = day !== val ? day : Calc.local(val, root.decimalComma); root.calcFor = q; root.calcValue = val; root.calcFailFor = ""; root.rebuild() }
                // "6 mi + 376 yd + 4.79 in" (below zero with minus signs): ask again for one decimal number in the target unit
                const mm = /^(.*)\s+to\s+(.+)$/.exec(ex)
                if (mm && /^\S+ \S+ [+−-] /.test(v)) {
                    const unit = v.split(" ")[1]
                    root.runP("calc", ["qalc", "-t", " (" + mm[1] + ") / (1 " + unit + ")"], o2 => {
                        if (q !== root.query) return
                        const n = o2.trim().split("\n").pop().trim()
                        set(/^[−-]?[\d.,]+(E[−-]?\d+)?$/.test(n) ? n + " " + unit : v)
                    })
                    return
                }
                set(v)
            })
        }
    }

    Component {
        id: runner
        Process {
            id: proc
            property var done
            // a binary that isn't installed never starts and Quickshell emits neither exited() nor a
            // finished stream: the caller waited forever ("…" calc row, "Running …" output). Report empty output.
            property bool started: false
            property bool fin: false
            property int code: -1      // the exit code arrives apart from the output: done(text, code) waits for both
            property bool ended: false
            property string send: ""   // for its standard input
            function finish(c) { if (proc.fin) return; proc.fin = true; proc.done(col.text, c); proc.destroy() }
            running: true
            onStarted: { proc.started = true; if (proc.send) { proc.write(proc.send); proc.send = ""; proc.stdinEnabled = false } }
            onRunningChanged: if (!running && !proc.started) proc.finish(127)
            onExited: c => { proc.code = c; if (proc.ended) proc.finish(c) }
            stdout: StdioCollector {
                id: col
                onStreamFinished: { proc.ended = true; if (proc.code >= 0) proc.finish(proc.code) }
            }
        }
    }
    // qalc reads and writes numbers the way Calc.js does, whatever the language: see Calc.local
    // (a sum it can't finish must not keep a processor busy for ever)
    function run(cmd, cb) { return runner.createObject(root, { command: cmd[0] === "qalc" ? ["timeout", "10"].concat(cmd) : cmd, done: cb, environment: cmd[0] === "qalc" ? { LC_ALL: "C.UTF-8" } : {} }) }

    // ---------- actions (Enter, Ctrl+Enter, shortcuts, Ctrl+K panel) ----------
    readonly property var cur: mode === "emoji" ? (emojiShown[emojiSel] ?? null) : (items[list.currentIndex] ?? null)
    onCurChanged: { if (mode === "clip") clipDetailTimer.restart() }

    // Linux starts no program with an argument of 128 KiB or more: a text that may reach that goes in through standard input
    function tooLong(text) { return (text ?? "").length > 40000 }
    function sendText(text, cmd) { runner.createObject(root, { command: cmd, send: text, stdinEnabled: true, done: () => {} }) }
    function copyLong(text, paste) {
        const cmd = ["sh", "-c", 'wl-copy --type "text/plain;charset=utf-8" >/dev/null 2>&1 || { "$1" --say "Couldn\'t copy it" "The clipboard is unchanged."; exit 1; }; [ -z "$3" ] || NEXUS_PASTE_TO="$2" "$3" --key',
                     "sh", nxdo, prevAddr, paste ? root.home + "/.local/bin/nexus-paste-plain" : ""]
        if (paste) runAfterClose(cmd, text)
        else sendText(text, cmd)
    }
    function copyClose(text) { hide(); if (tooLong(text)) copyLong(text, false); else Quickshell.execDetached([nxdo, "--wait", "Couldn't copy it", "--", "wl-copy", "--", text]) }
    function typeText(text) { hide(); runAfterClose(["sh", "-c", '"$2" --window "$3" && wtype -- "$1" || wl-copy -- "$1" || "$2" --say "Couldn\'t type or copy it"', "sh", text, nxdo, prevAddr]) }
    function cleanNum(v) { return (v ?? "").replace(/−/g, "-") }
    function flash(t, bad) { toast = t; toastBad = !!bad; toastTimer.interval = bad ? 4000 : t.length > 30 ? 2800 : 1400; toastTimer.restart() }
    // ---------- what the user asked for did not work: always said, in the footer while the panel is open, else as a
    // notification (~/.local/bin/nexus-do, shared with the shell and the key bindings)
    readonly property string nxdo: root.home + "/.local/bin/nexus-do"
    function failed(t) { if (root.open) root.flash(t, true); else Quickshell.execDetached([root.nxdo, "--say", t]) }
    // a short command: ok(out) only when it worked. Never cancelled by the next one (runP is, that is for searches)
    function act(cmd, fail, ok) { root.run(cmd, (out, code) => { if (code !== 0) root.failed(fail); else if (ok) ok(out) }) }
    // an app, file or page that opens after the panel has gone
    function launch(cmd, fail) { Quickshell.execDetached([root.nxdo, fail, "--"].concat(cmd)) }
    function fileUri(path) { return "file://" + path.split("/").map(encodeURIComponent).join("/") }
    // switches run one after the other: a second press must not stop the first one half way
    property var switches: []
    function runSwitch(c) { switches.push(c); if (switches.length === 1) nextSwitch() }
    function nextSwitch() {
        const c = switches[0]
        if (!c) return
        // the limit: one that hangs (bluetoothctl without its service) must not hold up the others for ever
        run(["timeout", "10", "sh", "-c", c.sh], (out, code) => {
            if (code !== 0) failed((code === 124 ? "No answer: " : "Didn't work: ") + c.name)
            else flash(out.trim() || c.name)
            switches.shift(); nextSwitch()
        })
    }
    // typing leaves up to 10 MB of used-up script memory: collected once (10 ms), a while after closing
    Timer { interval: 20000; running: !root.open && !root.shown; onTriggered: gc() }
    Timer { id: toastTimer; interval: 1400; onTriggered: root.toast = "" }
    Timer { id: confirmTimer; interval: 4000; onTriggered: root.confirmKey = "" }

    // label, keys (first one is shown), Material glyph, fn; confirm = second Enter needed
    function actionsFor(it) {
        if (!it) return []
        const A = (label, keys, glyph, fn, extra) => Object.assign({ label: label, keys: keys, glyph: glyph, fn: fn }, extra ?? {})
        switch (it.kind) {
        case "app": {
            const pinned = isPinned(it.entry.id), hidden = isHidden(it.entry.id)
            return [A("Open", ["enter"], "open_in_new", () => launchEntry(it.entry)),
                    A(pinned ? "Remove from Dock" : "Keep in Dock", ["ctrl+d"], "keep", () => setPinned(it.entry.id, !pinned)),
                    A(hidden ? "Show with the apps" : "Hide", ["ctrl+h"], hidden ? "visibility" : "visibility_off", () => setHidden(it.entry.id, !hidden)),
                    A("Copy name", ["ctrl+c"], "content_copy", () => copyClose(it.title))]
        }
        case "calc":
            return [A("Copy result", ["enter", "ctrl+c"], "content_copy", () => copyClose(cleanNum(it.value))),
                    A("Paste result", ["ctrl+enter"], "content_paste", () => typeText(cleanNum(it.value))),
                    A("Copy expression", ["ctrl+shift+c"], "functions", () => copyClose(it.expr))]
        case "remind":
            return [A("Set reminder", ["enter"], "alarm_add", () => {
                const r = Remind.parse(it.expr, Date.now(), clock12)
                if (!r?.at) { rebuild(); return }
                hide()
                Quickshell.execDetached([root.home + "/.local/bin/nexus-reminder", "add", "@" + Math.round(r.at / 1000), r.text])
            })]
        case "pending":
            return [A("Cancel reminder", ["enter", "del"], "alarm_off", () => act([root.home + "/.local/bin/nexus-reminder", "cancel", it.rid], "The reminder was NOT cancelled", () => { loadReminders(); flash("Reminder cancelled") }), { confirm: true }),
                    A("Copy text", ["ctrl+c"], "content_copy", () => copyClose(it.title))]
        case "file": {
            const dir = it.path.replace(/\/[^/]*$/, "")
            return [A("Open", ["enter"], "open_in_new", () => { hide(); launch(["xdg-open", it.path], "Couldn't open " + it.path.split("/").pop()) }),
                    A("Reveal in Files", ["ctrl+enter"], "folder_open", () => { hide(); launch(["nautilus", "--select", it.path], "Couldn't show the file") }),
                    A("Copy path", ["ctrl+c"], "content_copy", () => copyClose(it.path)),
                    A("Copy file", ["ctrl+shift+c"], "file_copy", () => { hide(); Quickshell.execDetached([nxdo, "--wait", "Couldn't copy the file", "--", "sh", "-c", 'printf "%s\\r\\n" "$1" | wl-copy -t text/uri-list', "sh", fileUri(it.path)]) }),
                    A("Open terminal here", ["ctrl+t"], "terminal", () => { hide(); launch(["kitty", "--directory", it.dir ? it.path : dir], "Couldn't open a terminal") })]
        }
        case "clip":
            return [A("Paste", ["enter"], "content_paste", () => clipCopy(it, true)),
                    A("Copy", ["ctrl+enter", "ctrl+c"], "content_copy", () => clipCopy(it, false))]
                .concat(it.isImage || it.image ? [] : [A("Paste as plain text", ["shift+enter"], "match_case", () => pastePlain(it)),
                                                    A("Save as snippet", ["ctrl+s"], "short_text", () => snipFromClip(it))]).concat(it.pin !== undefined ? [
                    // the pin may be the only copy left: ask, as for a snippet
                    A("Unpin", ["ctrl+p", "del"], "push_pin", () => clipTogglePin(it), { confirm: true })] : [
                    A("Pin", ["ctrl+p"], "push_pin", () => clipTogglePin(it)),
                    A("Delete", ["del"], "delete", () => clipDelete(it))]).concat([
                    A("Clear all history", ["ctrl+shift+del"], "delete_sweep", () => clipClearAll(), { confirm: true })])
        case "snip":
            return [A("Paste", ["enter", "shift+enter"], "content_paste", () => pastePlain({ pin: true, text: it.text })),
                    A("Copy", ["ctrl+enter", "ctrl+c"], "content_copy", () => copyClose(it.text)),
                    A("Rename", ["ctrl+r"], "edit", () => snipAsk(it.text, it.title)),
                    A("Edit snippets file", ["ctrl+e"], "edit_note", () => { hide(); launch(["kitty", "micro", snippetsPath], "Couldn't open the editor") }),
                    A("Delete", ["del"], "delete", () => { saveSnippets(Snippets.remove(snippets, it.title, it.text)); rebuild(); flash("Deleted") }, { confirm: true })]
        case "snipsave":
            return [A("Save", ["enter"], "save", () => snipSave())]
        case "emoji":
            return [A("Type", ["enter"], "keyboard", () => useEmoji(it, true)),
                    A("Copy", ["ctrl+enter", "ctrl+c"], "content_copy", () => useEmoji(it, false))]
        case "win":
            return [A("Bring here and focus", ["enter"], "move_down", () => focusWindow(it, true)),
                    A("Go to window", ["ctrl+enter"], "arrow_outward", () => focusWindow(it, false)),
                    A("Copy title", ["ctrl+c"], "content_copy", () => copyClose(it.title)),
                    A("Close window", ["ctrl+w"], "close", () => { Hyprland.dispatch(`hl.dsp.window.close({ window = "address:${it.addr}" })`); flash("Asked it to close"); closedTimer.restart() })]
        case "svc":
            return [A("View logs", ["enter"], "receipt_long", () => serviceLogs(it)),
                    A("Show status", ["ctrl+enter"], "info", () => { hide(); launch(["kitty", "--hold", "systemctl"].concat(it.user ? ["--user"] : []).concat(["status", "--no-pager", it.unit]), "Couldn't open a terminal") }),
                    A("Copy status", ["ctrl+c"], "content_copy", () => copyClose(it.unit + ": " + it.status))]
        case "cmd": {
            const c = it.cmd
            const acts = [A(c.id.startsWith("mode:") ? "Open" : c.page ? "Open page" : "Run", ["enter"], c.glyph || "play_arrow", () => runCommand(c), { confirm: !!c.confirm })]
            const pinned = homePins().includes(c.id)
            if (!c.confirm && !c.id.startsWith("row:")) acts.push(A(pinned ? "Remove from Home" : "Pin to Home", ["ctrl+shift+p"], "push_pin", () => setHomePin(c.id, !pinned)))
            if (c.script) {
                acts.push(A("Edit script", ["ctrl+e"], "edit", () => { hide(); launch(["kitty", "micro", c.script], "Couldn't open the editor") }))
                acts.push(A("Reveal in Files", ["ctrl+enter"], "folder_open", () => { hide(); launch(["nautilus", "--select", c.script], "Couldn't show the file") }))
            }
            return acts
        }
        case "tr":
            return [A("Copy translation", ["enter", "ctrl+c"], "content_copy", () => copyClose(it.value)),
                    A("Paste translation", ["ctrl+enter"], "content_paste", () => typeText(it.value)),
                    A("Open in browser", ["ctrl+o"], "open_in_new", () => { hide(); launch(["xdg-open", "https://translate.google.com/?sl=auto&tl=" + it.lang + "&text=" + encodeURIComponent(it.text)], "Couldn't open the browser") })]
        case "web":
            if (it.noBrowser) return [A("Get a web browser", ["enter"], "download", () => { hide(); Quickshell.execDetached([root.home + "/.local/bin/nexus-open", "https://duckduckgo.com/?q=" + encodeURIComponent(query)]) })]
            return [A("Search", ["enter"], "travel_explore", () => { hide(); launch(["xdg-open", (prefs.webSearchUrl || "https://www.google.com/search?q=") + encodeURIComponent(root.query)], "Couldn't open the browser") }),
                    A("Copy query", ["ctrl+c"], "content_copy", () => copyClose(root.query))]
        case "out":
            if (outMarkdown) return [A("Copy all", ["enter", "ctrl+c"], "select_all", () => copyClose(outText))]
            return [A("Copy line", ["enter", "ctrl+c"], "content_copy", () => copyClose(it.value)),
                    A("Copy all", ["ctrl+enter", "ctrl+shift+c"], "select_all", () => copyClose(outText))]
        }
        return []
    }
    function keyLabel(k) {
        return (k ?? "").split("+").map(p => ({ ctrl: "Ctrl", shift: "Shift", enter: "↵", del: "Del" })[p] ?? p.toUpperCase()).join(" ")
    }
    function runAction(it, a) {
        if (!it || !a) return
        actionsOpen = false
        if (a.confirm && !(confirmKey === it.key && confirmAct?.label === a.label)) {
            const at = items.findIndex(x => x.key === it.key)
            if (at >= 0 && at !== list.currentIndex) { userPicked = true; list.currentIndex = at }   // the answer is asked for on its own row
            confirmKey = it.key
            confirmAct = a
            confirmAt = Date.now()
            confirmTimer.restart()
            return
        }
        if (a.confirm && Date.now() - confirmAt < 300) { confirmAt = Date.now(); return }   // a double press, or many, is not an answer
        confirmKey = ""
        a.fn()
    }
    function trigger(id) {
        const it = cur
        // Enter confirms what was asked for, not the row's own Enter action ("Clear all history", then Enter, pasted the row)
        const a = id === "enter" && it && confirmKey === it.key ? confirmAct : actionsFor(it).find(x => x.keys.includes(id))
        if (!a) return false
        runAction(it, a)
        return true
    }
    function openActions() {
        const acts = actionsFor(cur)
        if (!acts.length) return
        actionList = acts
        actionItem = cur
        actionSel = 0
        actionsOpen = true
    }
    function keyId(k, ctrl, shift) {
        let base = ""
        if (k === Qt.Key_Return || k === Qt.Key_Enter) base = "enter"
        else if (k === Qt.Key_Delete) base = "del"
        else if (k >= Qt.Key_A && k <= Qt.Key_Z && ctrl) base = String.fromCharCode(k).toLowerCase()
        else return ""
        return (ctrl ? "ctrl+" : "") + (shift ? "shift+" : "") + base
    }

    function handleKey(event) {
        if (moreComing) noteTyped(event)
        flushRebuild()
        const k = event.key
        const ctrl = !!(event.modifiers & Qt.ControlModifier)
        const shift = !!(event.modifiers & Qt.ShiftModifier)
        if (k === Qt.Key_Escape && dragArea.dragging) { event.accepted = true; dragArea.giveUp(); return }
        // Ctrl+1..8 = rail entries in order (DMS LauncherKeybinds: the digit row by physical key,
        // so it also works where the row types &é"… ; xkb keycodes 10..17 are the keys 1..8)
        if (ctrl && !menuEntry && !fieldMenu) {
            const sc = event.nativeScanCode ?? 0
            const dg = sc >= 10 && sc <= 17 ? sc - 9 : (k >= Qt.Key_1 && k <= Qt.Key_8 ? k - Qt.Key_0 : 0)
            if (dg > 0 && dg <= railItems.length) { event.accepted = true; actionsOpen = false; railSelect(railItems[dg - 1].m); return }
        }
        if (menuEntry || fieldMenu) {
            const n = menuItems().length
            event.accepted = true
            if (k === Qt.Key_Escape) { menuEntry = null; fieldMenu = false }
            else if (k === Qt.Key_Down || k === Qt.Key_Tab) menuSel = Math.min(n - 1, menuSel + 1)
            else if (k === Qt.Key_Up || k === Qt.Key_Backtab) menuSel = Math.max(0, menuSel - 1)
            else if (k === Qt.Key_Home) menuSel = 0
            else if (k === Qt.Key_End) menuSel = n - 1
            else if (k === Qt.Key_Return || k === Qt.Key_Enter || k === Qt.Key_Space) { const m = menuItems()[menuSel]; if (m) menuActivate(m.act) }
            return
        }
        if (actionsOpen) {
            event.accepted = true
            if (k === Qt.Key_Escape || (ctrl && k === Qt.Key_K)) actionsOpen = false
            else if (k === Qt.Key_Down || k === Qt.Key_Tab || (ctrl && k === Qt.Key_N)) actionSel = Math.min(actionList.length - 1, actionSel + 1)
            else if (k === Qt.Key_Up || k === Qt.Key_Backtab || (ctrl && k === Qt.Key_P)) actionSel = Math.max(0, actionSel - 1)
            else if (k === Qt.Key_Return || k === Qt.Key_Enter) runAction(actionItem, actionList[actionSel])
            else {
                const id = keyId(k, ctrl, shift)
                const a = id ? actionList.find(x => x.keys.includes(id)) : null
                if (a) runAction(actionItem, a)
                else event.accepted = false
            }
            return
        }
        if (appsMode) {
            const page = Math.max(1, Math.floor((grid.height - panel.gridHeaderHeight) / root.cellH))
            event.accepted = true
            if (k === Qt.Key_Escape) hide()
            else if (k === Qt.Key_Menu || (shift && k === Qt.Key_F10)) openMenuForSel()
            else if (k === Qt.Key_Left) gridMove(-1, 0)
            else if (k === Qt.Key_Right || k === Qt.Key_Tab) gridMove(1, 0)
            else if (k === Qt.Key_Backtab) gridMove(-1, 0)
            else if (k === Qt.Key_Down || (ctrl && k === Qt.Key_N)) gridMove(0, 1)
            else if (k === Qt.Key_Up || (ctrl && k === Qt.Key_P)) gridMove(0, -1)
            else if (k === Qt.Key_PageDown) gridMove(0, page)
            else if (k === Qt.Key_PageUp) gridMove(0, -page)
            else if (k === Qt.Key_Home) setGridSel(0, true)
            else if (k === Qt.Key_End) setGridSel(freqCount + allApps.length - 1, true)
            else if (k === Qt.Key_Return || k === Qt.Key_Enter) { if (gridSel >= 0) launchEntry(entryAt(gridSel)) }
            else event.accepted = false
            return
        }
        event.accepted = true
        if (k === Qt.Key_Escape && snipDraft) { snipCancel(); return }
        if (k === Qt.Key_Escape) { if (mode && !modeDirect) leaveMode(); else hide(); return }
        if (k === Qt.Key_Backspace && input.text.length === 0 && mode && !moreComing) { leaveMode(); return }
        if (ctrl && k === Qt.Key_K) { openActions(); return }
        const id = keyId(k, ctrl, shift)
        if (id === "enter" && mode === "win" && (!windowsLoaded || moreComing)) { if (!event.isAutoRepeat) enterSoon.restart(); return }
        if ((id === "enter" || id === "ctrl+enter") && answerComing()) { if (!event.isAutoRepeat) { answerSoon.key = id; answerSoon.asked = query; answerSoon.until = Date.now() + 2000; answerSoon.restart() } return }
        // a key held down repeats: it must not answer its own question ("Clear all history" twice) or delete row after row
        if (event.isAutoRepeat && id && (id === "enter" || confirmKey !== "" || (id.endsWith("del") && input.cursorPosition >= input.text.length))) return
        const textOwns = (id === "del" && input.cursorPosition < input.text.length) || (id === "ctrl+c" && input.selectedText.length > 0)
        if (id && !textOwns && trigger(id)) return
        const em = mode === "emoji"
        if (mode === "out" && outMarkdown && [Qt.Key_Down, Qt.Key_Up, Qt.Key_PageDown, Qt.Key_PageUp, Qt.Key_Home, Qt.Key_End].includes(k)) {
            const f = mdFlick, step = (k === Qt.Key_Down || k === Qt.Key_Up) ? 48 : f.height - 40
            const maxY = Math.max(0, f.contentHeight - f.height)
            f.contentY = k === Qt.Key_Home ? 0 : k === Qt.Key_End ? maxY
                : Math.max(0, Math.min(maxY, f.contentY + ((k === Qt.Key_Down || k === Qt.Key_PageDown) ? step : -step)))
            return
        }
        if (k === Qt.Key_Down || (ctrl && k === Qt.Key_N)) em ? emojiMove(0, 1) : move(1)
        else if (k === Qt.Key_Up || (ctrl && k === Qt.Key_P)) em ? emojiMove(0, -1) : move(-1)
        else if (em && k === Qt.Key_Right) emojiMove(1, 0)
        else if (em && k === Qt.Key_Left) emojiMove(-1, 0)
        else if (k === Qt.Key_Tab) em ? emojiMove(1, 0) : jumpSection(1)
        else if (k === Qt.Key_Backtab) em ? emojiMove(-1, 0) : jumpSection(-1)
        else if (k === Qt.Key_PageDown) em ? emojiMove(0, 4) : move(8)
        else if (k === Qt.Key_PageUp) em ? emojiMove(0, -4) : move(-8)
        else event.accepted = false
    }
    // ipc "key" (screenshots / tests); never used for Enter on dangerous items
    function testKey(name) {
        const map = { down: Qt.Key_Down, up: Qt.Key_Up, tab: Qt.Key_Tab, esc: Qt.Key_Escape, right: Qt.Key_Right, left: Qt.Key_Left, k: Qt.Key_K,
                      enter: Qt.Key_Return, p: Qt.Key_P, r: Qt.Key_R, s: Qt.Key_S, del: Qt.Key_Delete, backspace: Qt.Key_Backspace, home: Qt.Key_Home, end: Qt.Key_End, menu: Qt.Key_Menu,
                      "1": Qt.Key_1, "2": Qt.Key_2, "3": Qt.Key_3, "4": Qt.Key_4, "5": Qt.Key_5, "6": Qt.Key_6, "7": Qt.Key_7, "8": Qt.Key_8 }
        const parts = name.split("+")
        const key = map[parts.pop()]
        if (key === undefined) return
        handleKey({ key: key, modifiers: parts.includes("ctrl") ? Qt.ControlModifier : Qt.NoModifier, accepted: false })
    }

    function move(d) {
        if (!items.length) return
        userPicked = true
        const i = Math.max(0, Math.min(items.length - 1, list.currentIndex + d))
        list.currentIndex = i
        if (i === 0) list.positionViewAtBeginning()
        else list.positionViewAtIndex(i, ListView.Contain)
    }
    function jumpSection(d) {
        if (!items.length) return
        userPicked = true
        const cur = items[list.currentIndex]?.section
        let i = list.currentIndex
        if (d > 0) {
            while (i < items.length && items[i].section === cur) i++
            if (i >= items.length) i = 0
        } else {
            while (i > 0 && items[i - 1].section === cur) i--
            i = i > 0 ? i - 1 : items.length - 1
            const s = items[i].section
            while (i > 0 && items[i - 1].section === s) i--
        }
        list.currentIndex = i
        if (i === 0) list.positionViewAtBeginning()
        else list.positionViewAtIndex(i, ListView.Contain)
    }

    ListModel { id: resultModel }
    ListModel { id: allModel }
    ListModel { id: freqModel }
    ListModel { id: emojiModel }

    // one app tile (used by the frequently-used row and the grid)
    component AppCell: Item {
        id: cell
        required property string name
        required property string icon
        property int uIndex: 0
        readonly property bool selected: root.gridSel === uIndex
        // noctalia LauncherGridDelegate `ignoreMouseHover`, DMS DLauncherV2 TileItem: the pointer gets its
        // own light hover tile and no longer moves the keyboard selection; press squeezes the icon (springs back)
        readonly property bool hovered: cellMouse.containsMouse
        Accessible.role: Accessible.Button
        Accessible.name: name
        Accessible.selectable: true
        Accessible.selected: selected
        Accessible.onPressAction: root.launchEntry(root.entryAt(uIndex))
        width: root.cellW
        height: root.cellH

        Rectangle {
            anchors.fill: parent
            anchors.margins: 3
            radius: Tokens.radius.small
            color: cell.selected ? root.cSel : cellMouse.pressed ? Tokens.colLayer1Active : Tokens.colLayer1Hover
            opacity: cell.selected || cell.hovered ? 1 : 0
            Behavior on opacity { Anim { type: Anim.FastEffects } }
            Behavior on color { CAnim { baseDuration: Tokens.motion.fastEffects } }
        }
        IconImage {
            id: cellIcon
            anchors.horizontalCenter: parent.horizontalCenter
            y: 9
            implicitSize: 46
            source: cell.icon
            asynchronous: true
            scale: cellMouse.pressed ? 0.9 : 1
            Behavior on scale { enabled: !Tokens.reduceMotion; Anim { type: Anim.StandardSmall; baseDuration: 120 } }
        }
        Text {
            anchors.top: cellIcon.bottom
            anchors.topMargin: 6
            anchors.horizontalCenter: parent.horizontalCenter
            width: parent.width - 10
            horizontalAlignment: Text.AlignHCenter
            text: root.shortName(cell.name)
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            maximumLineCount: 2
            lineHeight: 0.92
            elide: Text.ElideRight
            font.family: Tokens.font.main
            font.pixelSize: Tokens.pixelSize.smaller
            font.weight: cell.selected ? Font.Medium : Font.Normal
            color: cell.selected ? root.cSelText : root.cText
        }
        MouseArea {
            id: cellMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: mouse => {
                const e = root.entryAt(cell.uIndex)
                if (mouse.button === Qt.RightButton) { root.gridSel = cell.uIndex; root.openMenu(e, cell, mouse.x, mouse.y) }
                else root.launchEntry(e)
            }
        }
    }

    // ---------- UI ----------
    Variants { // the other screens, only while the grab rests
        id: catchers
        model: root.open && root.catching ? Quickshell.screens.filter(s => s.name !== root.targetScreen?.name) : []
        PanelWindow {
            id: other
            required property var modelData
            readonly property var osk: root.osk && root.osk.screen === modelData.name ? root.osk : null
            readonly property var oskButton: root.oskButtons.find(b => b.screen === modelData.name) ?? null
            screen: modelData
            color: "transparent"
            WlrLayershell.namespace: "spotlight-outside"
            WlrLayershell.layer: WlrLayer.Overlay
            exclusionMode: ExclusionMode.Ignore
            anchors { top: true; bottom: true; left: true; right: true }
            mask: Region {
                item: otherCatch
                Region { intersection: Intersection.Subtract; x: other.osk?.x ?? 0; y: other.osk?.y ?? 0; width: other.osk?.width ?? 0; height: other.osk?.height ?? 0 }
                Region { intersection: Intersection.Subtract; x: other.oskButton?.x ?? 0; y: other.oskButton?.y ?? 0; width: other.oskButton?.width ?? 0; height: other.oskButton?.height ?? 0 }
            }
            MouseArea { id: otherCatch; anchors.fill: parent; acceptedButtons: Qt.AllButtons; onPressed: root.clickedOutside() }
        }
    }
    PanelWindow {
        id: win
        visible: root.shown || root.premap
        screen: root.targetScreen
        color: "transparent"
        WlrLayershell.namespace: "spotlight"
        WlrLayershell.layer: root.shown ? WlrLayer.Overlay : WlrLayer.Background
        WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        exclusionMode: ExclusionMode.Ignore
        // full-screen, input-masked to the panel: the panel can be dragged anywhere and a drag
        // never leaves our surface, so it can't count as an outside click
        anchors { top: true; bottom: true; left: true; right: true }
        mask: !root.open ? noInput : root.catching ? catchRegion : panelRegion
        Region { id: panelRegion; item: panel }
        readonly property var osk: root.osk && root.osk.screen === screen?.name ? root.osk : null // on this screen
        readonly property var oskButton: root.oskButtons.find(b => b.screen === screen?.name) ?? null
        Region {
            id: catchRegion
            item: catcher
            Region { intersection: Intersection.Subtract; x: win.osk?.x ?? 0; y: win.osk?.y ?? 0; width: win.osk?.width ?? 0; height: win.osk?.height ?? 0 }
            Region { intersection: Intersection.Subtract; x: win.oskButton?.x ?? 0; y: win.oskButton?.y ?? 0; width: win.oskButton?.width ?? 0; height: win.oskButton?.height ?? 0 }
            Region { item: panel }
        }
        MouseArea { id: catcher; anchors.fill: parent; enabled: root.catching; acceptedButtons: Qt.AllButtons; onPressed: root.clickedOutside() }
        Region { id: noInput }

        // the layer surface is 0x0 until the compositor configures it; drawing before that put the
        // panel in the top-left corner for a frame
        readonly property bool sized: width > root.panelWidth && height > 200
        readonly property real defX: Math.round((width - root.panelWidth) / 2)
        readonly property real defY: Math.round(height * 0.22) + 16

        HyprlandFocusGrab {
            windows: [win]
            active: root.open && root.grabOn && !root.catching
            onCleared: {
                root.lastGrabClear = Date.now()
                if (root.open) console.info("spotlight: closed because the focus grab was cleared (click outside / another surface took focus)")
                root.hide()
            }
        }

        RectangularShadow {
            visible: win.sized && root.shown
            anchors.fill: panel
            radius: panel.radius
            // style shadow (Tokens.style.shadow): soft (default) | hard (Ink / Pixel) | glow (Glass) | none (Terminal)
            readonly property string kind: Tokens.style.shadow
            blur: kind === "hard" ? 0 : kind === "glow" ? 40 : 36
            spread: 0
            offset.x: kind === "hard" ? Tokens.style.shadowOffset : 0
            offset.y: kind === "hard" ? Tokens.style.shadowOffset : kind === "glow" ? 0 : 10
            color: kind === "none" ? "transparent" : kind === "hard" && Tokens.style.shadowColor ? Tokens.style.shadowColor
                : kind === "glow" ? Qt.alpha(Tokens.m3primary, 0.35) : Qt.alpha(Tokens.m3shadow, 0.30)
            opacity: panel.opacity
            transform: Translate { y: panel.slide }
        }

        Rectangle {
            id: panel
            visible: win.sized && root.shown
            // stored spot (or default), clamped so the whole panel stays on screen; if results grow past
            // the bottom edge (or the on-screen keyboard) the panel is nudged up rather than cut off
            x: Math.max(8, Math.min(win.width - width - 8, root.posX >= 0 ? root.posX : root.curPos ? Math.round(root.curPos.fx * win.width) : win.defX))
            y: Math.max(8, Math.min((win.osk?.y ?? win.height) - height - 8, root.posY >= 0 ? root.posY : root.curPos ? Math.round(root.curPos.fy * win.height) : win.defY))
            width: root.panelWidth
            height: root.fieldHeight + (root.appsMode ? 1 + appsHeight + 8 : bodyShown ? 1 + bodyHeight + root.footerHeight : 0)
            readonly property bool bodyShown: !root.appsMode && (root.mode !== "" || root.items.length > 0)
            readonly property int bodyHeight: root.mode === "emoji" ? 372 : listWrap.height
            readonly property int gridHeaderHeight: (root.freqCount ? root.headerHeight + root.cellH + 4 : 0) + root.headerHeight
            readonly property int appsHeight: Math.max(root.railMinH, Math.min(gridHeaderHeight + Math.ceil(allModel.count / root.gridCols) * root.cellH + 12,
                                                       Math.round(win.height * 0.6) - root.fieldHeight - 1))
            radius: Tokens.radius.windowRounding
            color: Tokens.panelColor                // opaque (like Settings); translucent only in the Glass style
            border.width: Tokens.borderWidth
            border.color: Tokens.panelBorder
            clip: true

            Behavior on height { enabled: root.animateHeight; Anim { type: Anim.StandardSmall } }

            // The panel is laid out at its final size, then the whole of it (text included) fades and moves a few pixels
            // (Caelestia launcher Wrapper: offsetScale + opacity; DankMaterialShell popouts: 200 ms). Neither animation has
            // a `from`: a close turned into an open, or the other way round, continues from where the panel is.
            property real slide: 0
            readonly property var ease: [0.25, 0.1, 0.25, 1, 1, 1]     // CSS "ease": spreads the fade over its whole length
            transform: Translate { y: panel.slide }
            ParallelAnimation {
                id: disappear
                Anim { target: panel; property: "slide"; to: Tokens.reduceMotion ? 0 : -12; curve: panel.ease; baseDuration: 150 }
                Anim { target: panel; property: "opacity"; to: 0; curve: panel.ease; baseDuration: 150 }
                onFinished: root.finishClose()
            }
            ParallelAnimation {
                id: appear
                Anim { target: panel; property: "slide"; to: 0; curve: panel.ease; baseDuration: 200 }
                Anim { target: panel; property: "opacity"; to: 1; curve: panel.ease; baseDuration: 200 }
                onFinished: root.animateHeight = root.open
            }

            Item {
                id: content
                anchors.fill: parent

                // content pane: Settings' surfaceContainerLow page inside the m3background window
                Rectangle {
                    id: pane
                    visible: panel.bodyShown || root.appsMode
                    x: root.railShown ? root.railW : 8
                    y: root.fieldHeight
                    width: parent.width - x - 8
                    height: panel.height - y - (footer.visible ? root.footerHeight : 8)
                    radius: Math.max(0, Tokens.radius.windowRounding - 8)
                    color: Tokens.paneColor
                }

                // search field
                Item {
                    id: field
                    width: parent.width
                    height: root.fieldHeight

                    // Settings text field: filled colLayer1, radius verysmall, primary outline while focused
                    Rectangle {
                        id: fieldBox
                        x: 8
                        width: parent.width - 16
                        height: Tokens.size.field + 2
                        anchors.verticalCenter: parent.verticalCenter
                        radius: Tokens.radius.verysmall
                        color: Tokens.colLayer1
                        border.width: input.activeFocus ? 2 : 1
                        border.color: input.activeFocus ? Tokens.colPrimary : Qt.alpha(Tokens.colOutlineVariant, 0.9)
                    }

                    // drag the panel by its search field (1:1 with the pointer, scene coords so the moving
                    // panel doesn't feed back); a plain click places the text cursor; double-click re-centres
                    MouseArea {
                        id: dragArea
                        anchors.fill: parent
                        z: 10
                        property real px: 0
                        property real py: 0
                        property real sx: 0
                        property real sy: 0
                        property real wasX: -1
                        property real wasY: -1
                        property bool dragging: false
                        property bool gaveUp: false   // until the next press of the left button
                        // Esc, a right click or a lost pointer: the panel goes back to where it was taken
                        function giveUp() {
                            if (!dragging) return
                            dragging = false; gaveUp = true
                            if (Tokens.reduceMotion) atHome(); else glideBack.start()
                        }
                        function atHome() { root.posX = wasX; root.posY = wasY }
                        ParallelAnimation {
                            id: glideBack // not `home`: an id hides the property of that name, and every path built with it was wrong
                            Anim { target: root; property: "posX"; to: dragArea.sx; type: Anim.StandardSmall; baseDuration: 150 }
                            Anim { target: root; property: "posY"; to: dragArea.sy; type: Anim.StandardSmall; baseDuration: 150 }
                            onFinished: dragArea.atHome()
                        }
                        onCanceled: giveUp()
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        cursorShape: dragging ? Qt.ClosedHandCursor : Qt.ArrowCursor
                        onPressed: m => {
                            if (m.button === Qt.RightButton) {
                                if (dragging || (gaveUp && (pressedButtons & Qt.LeftButton))) { giveUp(); return }
                                const c = mapToItem(content, m.x, m.y)
                                root.menuX = Math.min(c.x, root.panelWidth - 196); root.menuY = c.y
                                root.fieldMenu = true
                                return
                            }
                            if (glideBack.running) { glideBack.stop(); atHome() }
                            const p = mapToItem(null, m.x, m.y)
                            px = p.x; py = p.y; sx = panel.x; sy = panel.y
                            wasX = root.posX; wasY = root.posY
                            dragging = false; gaveUp = false
                            input.forceActiveFocus()
                        }
                        onPositionChanged: m => {
                            if (gaveUp || !pressed || !(pressedButtons & Qt.LeftButton)) return
                            const p = mapToItem(null, m.x, m.y)
                            const dx = p.x - px, dy = p.y - py
                            if (!dragging && Math.abs(dx) + Math.abs(dy) < 4) return
                            dragging = true
                            root.posX = Math.max(8, Math.min(win.width - panel.width - 8, sx + dx))
                            root.posY = Math.max(8, Math.min(win.height - panel.height - 8, sy + dy))
                        }
                        onReleased: m => {
                            if (m.button === Qt.RightButton || gaveUp) return
                            if (dragging) root.savePosition(panel.x, panel.y)
                            else if (input.text.length) {
                                const q = mapToItem(input, m.x, m.y)
                                input.cursorPosition = input.positionAt(q.x, q.y)
                            }
                            dragging = false
                        }
                        onDoubleClicked: root.resetPosition()
                    }

                    Text {
                        id: glass
                        anchors.left: fieldBox.left
                        anchors.leftMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.modeInfo[root.mode]?.glyph ?? "search"
                        font.family: Tokens.font.icon
                        font.pixelSize: Tokens.iconSize.small
                        color: root.mode ? root.cAccent : root.cDim
                    }

                    // active provider ("Clipboard History", …): Backspace on an empty field leaves it
                    Rectangle {
                        id: modeChip
                        anchors.left: glass.right
                        anchors.leftMargin: root.mode ? 10 : 0
                        anchors.verticalCenter: parent.verticalCenter
                        width: root.mode ? chipText.implicitWidth + 18 : 0
                        height: fieldBox.height - 12
                        radius: Tokens.radius.unsharpenmore
                        visible: width > 0
                        clip: true
                        color: root.cSel
                        Behavior on width { enabled: root.animateHeight; Anim { type: Anim.StandardSmall } }
                        Text {
                            id: chipText
                            anchors.centerIn: parent
                            readonly property string name: root.mode === "out" ? root.outTitle : (root.modeInfo[root.mode]?.name ?? "")
                            property string last: ""
                            onNameChanged: if (root.mode) last = name
                            text: root.mode ? name : last     // the word it had, while the chip closes
                            font.family: Tokens.font.main; font.pixelSize: Tokens.pixelSize.smallie; font.weight: Font.Medium
                            color: root.cSelText
                        }
                    }

                    TextInput {
                        id: input
                        anchors.left: modeChip.right
                        anchors.leftMargin: root.mode ? 8 : 10
                        anchors.right: fieldBox.right
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        font.family: Tokens.font.main
                        font.pixelSize: Tokens.pixelSize.large
                        font.weight: Font.Normal
                        color: root.cText
                        selectionColor: Tokens.colPrimary
                        selectedTextColor: Tokens.colOnPrimary
                        selectByMouse: false
                        clip: true
                        focus: true
                        onTextEdited: root.onQueryEdited(text)
                        // Orca met an unnamed text field and never heard the results (focus stays here while
                        // arrows move the selection). Named, and the selected result is announced (GNOME Shell search
                        // reads the selected result the same way)
                        Accessible.role: Accessible.EditableText
                        Accessible.name: root.mode ? "Search, " + (root.modeInfo[root.mode]?.name ?? "") : "Search"
                        Accessible.description: "Up and Down choose a result, Enter opens it, Control K lists its actions"
                        readonly property string a11yCur: root.cur ? [root.cur.title, root.cur.subtitle].filter(s => !!s).join(", ") : ""
                        onA11yCurChanged: if (a11yCur.length > 0) Accessible.announce(a11yCur)
                        readonly property string a11yAct: root.actionsOpen ? (root.actionList[root.actionSel]?.label ?? "")
                            : root.menuEntry || root.fieldMenu ? (root.menuItems()[root.menuSel]?.text ?? "")
                            : root.appsMode && root.gridSel >= 0 ? (root.entryAt(root.gridSel)?.name ?? "") : ""
                        onA11yActChanged: if (a11yAct.length > 0) Accessible.announce(a11yAct)

                        Text {
                            anchors.fill: parent
                            verticalAlignment: Text.AlignVCenter
                            text: ({ "": "Search apps, files and commands  ·  = math  ·  : emoji", cmds: "Search commands", clip: root.snipDraft ? "Name of the snippet" : "Search clipboard", emoji: "Search emoji", win: "Search open windows",
                                     tr: "Text to translate  (:de for German)", calc: "5 km to mi, 10 usd to eur, time in tokyo", files: "File or folder name",
                                     svc: "Filter services", out: root.outMarkdown ? "" : "Filter the lines" })[root.mode] ?? ""
                            font: input.font
                            elide: Text.ElideRight
                            color: Tokens.colSubtext
                            visible: input.text.length === 0
                        }

                        Keys.onPressed: event => root.handleKey(event)
                    }
                }

                // provider rail: mouse switching between providers (keyboard: prefixes, Backspace goes back)
                Item {
                    id: rail
                    z: 5
                    y: root.fieldHeight + 1
                    width: root.railW
                    height: panel.height - y - (footer.visible ? root.footerHeight : 0)
                    opacity: root.railShown ? 1 : 0
                    visible: opacity > 0
                    Behavior on opacity { enabled: root.animateHeight; Anim { type: Anim.DefaultEffects } }
                    Column {
                        x: Math.round((root.railW - 40) / 2)
                        y: 10
                        spacing: 4
                        Repeater {
                            model: root.railItems
                            delegate: Rectangle {
                                id: tile
                                required property var modelData
                                required property int index
                                readonly property bool active: modelData.m === "" ? root.homeMode : modelData.m === "apps" ? root.appsMode : root.mode === modelData.m
                                // Settings nav row: 38 px, radius verysmall, selected colSelected, hover colLayer1Hover
                                Accessible.role: Accessible.PageTab
                                Accessible.name: modelData.label
                                Accessible.selectable: true
                                Accessible.selected: active
                                Accessible.onPressAction: root.railSelect(modelData.m)
                                width: 40; height: 38
                                radius: Tokens.radius.verysmall
                                color: active ? root.cSel : tileArea.pressed ? Tokens.colLayer1Active : tileArea.containsMouse ? Tokens.colLayer1Hover : "transparent"
                                Behavior on color { CAnim { baseDuration: Tokens.motion.fastEffects } }
                                Text {
                                    anchors.centerIn: parent
                                    text: tile.modelData.glyph
                                    font.family: Tokens.font.icon
                                    font.pixelSize: Tokens.iconSize.normal
                                    font.variableAxes: ({ "FILL": tile.active ? 1 : 0 })
                                    renderType: Text.NativeRendering   // the curve renderer breaks filled glyphs (as nexus MaterialSymbol)
                                    color: tile.active ? root.cSelText : Tokens.colOnLayer1
                                }
                                MouseArea {
                                    id: tileArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    onClicked: root.railSelect(tile.modelData.m)
                                    property bool rested: false     // the desktop's one delay for tooltips (nexus Appearance.tooltips)
                                    onContainsMouseChanged: rested = false
                                    Timer { interval: 400; running: tileArea.containsMouse && !tileArea.rested; onTriggered: tileArea.rested = true }
                                }
                                // label bubble
                                Rectangle {
                                    visible: tileArea.rested
                                    x: parent.width + 10
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: tipText.implicitWidth + 16
                                    height: Tokens.size.control - 8
                                    radius: Tokens.radius.unsharpenmore
                                    z: 60
                                    color: Tokens.m3surfaceContainerHigh
                                    border.width: 1
                                    border.color: Tokens.colHairline
                                    Text {
                                        id: tipText
                                        anchors.centerIn: parent
                                        text: tile.modelData.label + "   Ctrl " + (tile.index + 1)
                                        font.family: Tokens.font.main; font.pixelSize: Tokens.pixelSize.smallie; font.weight: Font.Medium
                                        color: root.cText
                                    }
                                }
                            }
                        }
                    }
                }

                // What lies between the field and the footer. The lists take their new height at once and the panel glides after
                // them: this uncovers only what the panel has room for, so no row lies on the footer or below the panel's edge.
                Item {
                    id: body
                    width: parent.width
                    height: panel.height - (footer.visible ? root.footerHeight : 0)
                    clip: true
                    Item { id: bodyHold; width: parent.width; height: content.height; y: root.bodyRise }
                }

                Item {
                    id: listWrap
                    parent: bodyHold
                    y: root.fieldHeight + 1
                    x: root.railShown ? root.railW : 8
                    width: parent.width - x - 8
                    // when results overflow, the list ends on a whole row (never a half-cut row); the rest scrolls
                    // behind a soft bottom fade with a scroll bar
                    readonly property bool overflow: list.contentHeight + 12 > root.maxListHeight
                    property real fitH: root.maxListHeight
                    function updateFit() {
                        let best = 0
                        for (let i = 0; i < list.count; i++) {
                            const d = list.itemAtIndex(i)
                            if (!d) break
                            const b = d.y + d.height - list.originY
                            if (b + 12 > root.maxListHeight) break
                            best = b
                        }
                        fitH = best > 0 ? best + 12 : root.maxListHeight
                    }
                    Connections {
                        target: list
                        function onContentHeightChanged() { Qt.callLater(listWrap.updateFit) }
                        function onCountChanged() { Qt.callLater(listWrap.updateFit) }
                    }
                    // while somebody types the panel only grows; it takes its new, smaller size once, when the typing pauses
                    property real keptH: 0
                    onWantHChanged: if (wantH >= keptH) keptH = wantH; else keep.restart()
                    Timer { id: keep; interval: 700; onTriggered: listWrap.keptH = listWrap.wantH }
                    Connections {
                        target: root
                        function onQueryChanged() { if (root.query) keep.restart(); else listWrap.keptH = listWrap.wantH }
                        function onModeChanged() { listWrap.keptH = listWrap.wantH }
                    }
                    height: root.mode === "" && root.query && root.animateHeight ? Math.max(wantH, keptH) : wantH
                    readonly property real wantH: root.emptyView ? Math.max(root.railShown ? root.railMinH : 0, emptyCol.implicitHeight + 48)
                          : root.detailMode ? root.modeListHeight
                          : Math.max(root.railShown ? root.railMinH : 0, overflow ? fitH : list.contentHeight + 12)
                    visible: root.view === "list"

                    Column {
                        id: emptyCol
                        anchors.centerIn: parent
                        width: parent.width - 48
                        spacing: 6
                        visible: root.emptyView
                        readonly property var it: root.emptyView ? root.items[0] : null
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: emptyCol.it?.glyph || "info"
                            font.family: Tokens.font.icon; font.pixelSize: Tokens.iconSize.large * 2
                            color: Tokens.colSubtext
                        }
                        Text {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.Wrap
                            text: emptyCol.it?.title ?? ""
                            textFormat: Text.PlainText
                            font.family: Tokens.font.main; font.pixelSize: Tokens.pixelSize.small; font.weight: Font.Medium
                            color: Tokens.colOnLayer1
                        }
                        Text {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.Wrap
                            visible: text.length > 0
                            text: emptyCol.it?.hint ?? ""
                            textFormat: Text.PlainText
                            font.family: Tokens.font.main; font.pixelSize: Tokens.pixelSize.smallie
                            color: Tokens.colSubtext
                        }
                    }

                    ListView {
                        id: list
                        Accessible.role: Accessible.List
                        Accessible.name: "Results"
                        visible: !root.emptyView
                        anchors.fill: parent
                        anchors.topMargin: 4
                        anchors.bottomMargin: 8
                        anchors.leftMargin: 8
                        anchors.rightMargin: root.detailMode ? Math.round(parent.width * 0.42) : 8
                        Behavior on anchors.rightMargin { enabled: root.animateHeight; Anim { type: Anim.StandardSmall } }
                        model: resultModel
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        currentIndex: -1
                        // soft fade where rows continue above / below (only while the list overflows)
                        layer.enabled: list.contentHeight > list.height + 1
                        layer.effect: MultiEffect {
                            maskEnabled: true
                            maskSource: listMask
                            maskThresholdMin: 0.5
                            maskSpreadAtMin: 1.0
                        }
                        highlightFollowsCurrentItem: true
                        highlightMoveDuration: root.selAnim ? Tokens.ms(Tokens.motion.fastEffects) : 0
                        highlightResizeDuration: root.selAnim ? Tokens.ms(Tokens.motion.fastEffects) : 0
                        highlightMoveVelocity: -1
                        highlightResizeVelocity: -1
                        highlight: Rectangle {
                            radius: Tokens.radius.verysmall
                            color: root.cSel
                            visible: list.currentIndex >= 0 && root.cur?.kind !== "info"
                        }
                        // no `add` transition: the view keeps the place a row had when its transition began, so a header
                        // that changed in the same pass left two rows on top of each other. New rows fade in by themselves (rowIn)
                        section.property: "section"
                        section.delegate: Item {
                            required property string section
                            Accessible.role: Accessible.Heading
                            Accessible.name: section === "Top Hit" ? "Top hit" : section
                            Accessible.ignored: section.length === 0
                            width: ListView.view.width
                            height: section.length ? root.headerHeight : 6
                            Text {
                                anchors.left: parent.left
                                anchors.leftMargin: 12
                                anchors.bottom: parent.bottom
                                anchors.bottomMargin: 5
                                text: parent.section === "Top Hit" ? "Top hit" : parent.section // sentence case (the id stays "Top Hit")
                                textFormat: Text.PlainText
                                font.family: Tokens.font.main        // SettingsGroup title
                                font.pixelSize: Tokens.pixelSize.small
                                font.weight: Font.DemiBold
                                color: Tokens.colOnLayer1
                            }
                        }

                        delegate: Item {
                            id: row
                            // rows added to the end fade in (rows are otherwise updated in place, so nothing jumps)
                            Component.onCompleted: if (root.filling && root.animateHeight) rowIn.start()
                            Anim { id: rowIn; target: row; property: "opacity"; from: 0; to: 1; type: Anim.DefaultEffects }
                            required property int index
                            required property string key
                            required property string title
                            required property string subtitle
                            required property string icon
                            required property string glyph
                            required property string emoji
                            required property string thumb
                            required property string dot
                            required property string kind
                            required property bool tall
                            readonly property bool selected: ListView.isCurrentItem && kind !== "info"
                            readonly property bool confirming: root.confirmKey !== "" && root.confirmKey === key
                            Accessible.role: kind === "info" ? Accessible.StaticText : Accessible.ListItem
                            Accessible.name: title
                            Accessible.description: sub.text
                            Accessible.selectable: kind !== "info"
                            Accessible.selected: selected
                            Accessible.onPressAction: { list.currentIndex = index; root.trigger("enter") }
                            width: ListView.view.width
                            height: tall ? 58 : root.rowHeight

                            // leading visual: thumbnail, Material glyph tile, emoji or app/file icon
                            Item {
                                id: lead
                                anchors.left: parent.left
                                anchors.leftMargin: 12
                                anchors.verticalCenter: parent.verticalCenter
                                // clipboard rows share one lead width so text and image titles line up
                                width: root.clipWide ? 64 : 28
                                height: row.thumb ? 44 : 28

                                ClippingRectangle {
                                    anchors.fill: parent
                                    visible: row.thumb.length > 0
                                    radius: Tokens.radius.unsharpenmore
                                    color: Tokens.colLayer2
                                    Image {
                                        anchors.fill: parent
                                        source: row.thumb
                                        sourceSize.width: 144
                                        fillMode: Image.PreserveAspectCrop
                                        asynchronous: true
                                        cache: false
                                    }
                                }
                                Rectangle {
                                    anchors.centerIn: parent
                                    width: 28; height: 28
                                    visible: !row.thumb && row.glyph.length > 0
                                    radius: Tokens.radius.verysmall
                                    color: row.confirming ? Tokens.m3errorContainer : row.selected ? Qt.alpha(root.cSelText, 0.16)
                                                          : Qt.rgba(root.cAccent.r, root.cAccent.g, root.cAccent.b, row.kind === "info" ? 0.08 : 0.16)
                                    Text {
                                        anchors.centerIn: parent
                                        text: row.glyph
                                        font.family: Tokens.font.icon
                                        font.pixelSize: Tokens.iconSize.small
                                        color: row.confirming ? Tokens.m3onErrorContainer : row.selected ? root.cSelText : root.cAccent
                                    }
                                }
                                Text {
                                    anchors.centerIn: parent
                                    visible: !row.thumb && !row.glyph && row.emoji.length > 0
                                    text: row.emoji
                                    font.pixelSize: Tokens.iconSize.normal
                                }
                                IconImage {
                                    anchors.centerIn: parent
                                    visible: !row.thumb && !row.glyph && !row.emoji && row.icon.length > 0
                                    implicitSize: 26
                                    source: visible ? row.icon : ""
                                    asynchronous: true
                                }
                            }

                            Text {
                                id: ttl
                                anchors.left: lead.right
                                anchors.leftMargin: 12
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.min(implicitWidth, parent.width - lead.width - 40 - (row.dot ? 18 : 0) - (sub.text ? 110 : 0))
                                text: row.title
                                textFormat: Text.PlainText
                                elide: Text.ElideRight
                                maximumLineCount: 1
                                font.family: row.kind === "out" ? Tokens.font.mono : Tokens.font.main
                                font.pixelSize: row.kind === "calc" || row.kind === "tr" ? Tokens.pixelSize.large : row.kind === "out" ? Tokens.pixelSize.smallie : Tokens.pixelSize.small
                                font.weight: row.kind === "calc" || row.kind === "tr" ? Font.DemiBold : Font.Normal
                                color: row.kind === "info" ? root.cDim : row.selected ? root.cSelText : root.cText
                            }

                            Text {
                                id: sub
                                anchors.left: ttl.right
                                anchors.leftMargin: 10
                                anchors.right: dotItem.visible ? dotItem.left : parent.right
                                anchors.rightMargin: 12
                                anchors.verticalCenter: parent.verticalCenter
                                text: row.confirming ? "Press ↵ again to confirm" : row.subtitle
                                textFormat: Text.PlainText
                                visible: text.length > 0
                                elide: Text.ElideMiddle
                                font.family: Tokens.font.main
                                font.pixelSize: Tokens.pixelSize.smallie
                                font.weight: row.confirming ? Font.DemiBold : Font.Normal
                                color: row.selected ? root.cSelText : row.confirming ? root.cError : Tokens.colSubtext
                            }

                            // service status
                            Rectangle {
                                id: dotItem
                                visible: row.dot.length > 0
                                anchors.right: parent.right
                                anchors.rightMargin: 14
                                anchors.verticalCenter: parent.verticalCenter
                                width: 10; height: 10; radius: height / 2
                                // running = filled success, failed = filled error, stopped = hollow ring (readable without colour)
                                color: row.dot === "ok" ? root.cSuccess : row.dot === "err" ? root.cError : "transparent"
                                border.width: row.dot === "off" || row.selected ? 1.5 : 0
                                border.color: row.selected ? root.cSelText : Qt.rgba(root.cDim.r, root.cDim.g, root.cDim.b, 0.8)
                                Behavior on color { CAnim {} }
                            }

                            // press feedback (caelestia StateLayer: a 0.1 on-colour veil while pressed)
                            Rectangle {
                                anchors.fill: parent
                                radius: Tokens.radius.verysmall
                                color: Qt.alpha(row.selected ? root.cSelText : Tokens.m3onSurface, 0.10)
                                opacity: rowArea.pressed && row.kind !== "info" ? 1 : 0
                                Behavior on opacity { Anim { type: Anim.FastEffects } }
                            }
                            MouseArea {
                                id: rowArea
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                onPositionChanged: m => { if (root.pointerMoved(rowArea, m) && !root.actionsOpen && list.currentIndex !== row.index) { root.selAnim = true; root.userPicked = true; list.currentIndex = row.index } }
                                onClicked: mouse => {
                                    list.currentIndex = row.index
                                    if (mouse.button === Qt.RightButton) root.openActions()
                                    else root.trigger((mouse.modifiers & Qt.ControlModifier) ? "ctrl+enter" : "enter")
                                }
                            }
                        }
                    }

                    Item {
                        id: listMask
                        anchors.fill: list
                        visible: false
                        layer.enabled: list.layer.enabled
                        Rectangle {
                            anchors.fill: parent
                            gradient: Gradient {
                                GradientStop { position: 0; color: list.atYBeginning ? "black" : "transparent" }
                                GradientStop { position: Math.min(0.2, 22 / Math.max(1, listMask.height)); color: "black" }
                                GradientStop { position: Math.max(0.8, 1 - 30 / Math.max(1, listMask.height)); color: "black" }
                                GradientStop { position: 1; color: list.atYEnd ? "black" : "transparent" }
                            }
                        }
                    }
                    Rectangle {      // scroll bar
                        visible: list.contentHeight > list.height + 1
                        x: list.x + list.width + 2
                        y: list.y + list.visibleArea.yPosition * list.height
                        width: 3
                        height: Math.max(24, list.visibleArea.heightRatio * list.height)
                        radius: width / 2
                        color: Qt.alpha(Tokens.colSubtext, 0.6)
                    }

                    // detail pane (clipboard entry / script output)
                    Item {
                        id: detail
                        visible: opacity > 0
                        opacity: root.detailMode && !root.emptyView ? 1 : 0
                        Behavior on opacity { enabled: root.animateHeight; Anim { type: Anim.DefaultEffects } }
                        anchors.top: parent.top
                        anchors.bottom: parent.bottom
                        anchors.right: parent.right
                        anchors.topMargin: 10
                        anchors.bottomMargin: 10
                        anchors.rightMargin: 12
                        width: root.mode === "out" && root.outMarkdown ? parent.width - 24 : Math.round(parent.width * 0.42) - 20
                        z: root.outMarkdown ? 5 : 0
                        readonly property var it: root.cur
                        readonly property string img: root.mode === "clip" && it?.kind === "clip" ? (it.pin !== undefined && it.image ? "file://" + it.image : (it.thumb ?? "")) : ""
                        readonly property string txt: root.mode === "out" ? root.outText
                            : it?.kind === "snip" || it?.kind === "snipsave" ? it.text
                            : !it || it.kind !== "clip" ? ""
                            : it.pin !== undefined ? (it.text ?? "")
                            : it.isImage ? "" : (root.clipDetailId === it.id ? root.clipDetail : (it.preview ?? ""))

                        Rectangle {      // SettingsGroup card
                            anchors.fill: parent
                            radius: Tokens.card.radius
                            color: Tokens.card.color
                            border.width: 1
                            border.color: Tokens.card.border
                        }
                        // file preview (macOS Spotlight preview, DMS FileLauncherPreview): files mode only,
                        // so the home list never changes width under the pointer
                        Loader {
                            anchors.fill: parent
                            active: root.mode === "files" && detail.it?.kind === "file"
                            sourceComponent: FilePreview {
                                tk: Tokens
                                textColor: root.cText
                                dateTimeFormat: root.dateFmt ? root.dateFmt + "  " + (root.clock12 ? "h:mm AP" : "HH:mm") : ""
                                path: detail.it?.path ?? ""
                                isDir: !!detail.it?.dir
                                iconSource: detail.it?.icon ?? ""
                                onOpenRequested: { const a = root.actionsFor(root.cur); if (a.length) root.runAction(root.cur, a[0]) }
                                onMenuRequested: root.openActions()
                            }
                        }
                        Image {
                            anchors.fill: parent
                            anchors.margins: 10
                            anchors.bottomMargin: 34
                            visible: detail.img.length > 0
                            source: detail.img
                            sourceSize.width: 520
                            fillMode: Image.PreserveAspectFit
                            asynchronous: true
                            cache: false
                        }
                        // markdown document (script "@mode markdown"): rendered, scrollable (arrows / PgUp / PgDn / wheel)
                        Rectangle {
                            anchors.fill: parent
                            radius: Tokens.card.radius
                            visible: root.mode === "out" && root.outMarkdown
                            color: Tokens.card.color
                            border.width: 1
                            border.color: Tokens.card.border
                        }
                        Flickable {
                            id: mdFlick
                            anchors.fill: parent
                            anchors.margins: 16
                            anchors.bottomMargin: 34
                            visible: root.mode === "out" && root.outMarkdown
                            clip: true
                            contentWidth: width
                            contentHeight: mdText.implicitHeight
                            boundsBehavior: Flickable.StopAtBounds
                            Behavior on contentY { Anim { type: Anim.StandardSmall } }
                            Text {
                                id: mdText
                                width: mdFlick.width
                                text: root.outMarkdown ? root.outText : ""
                                textFormat: Text.MarkdownText
                                wrapMode: Text.Wrap
                                font.family: Tokens.font.main
                                font.pixelSize: Tokens.pixelSize.smallie
                                lineHeight: 1.2
                                color: root.cText
                                linkColor: root.cAccent
                                onLinkActivated: link => Qt.openUrlExternally(link)
                            }
                        }
                        Text {
                            anchors.fill: parent
                            anchors.margins: 12
                            anchors.bottomMargin: 34
                            visible: !detail.img && !(root.mode === "out" && root.outMarkdown)
                            text: detail.txt
                            wrapMode: Text.WrapAnywhere
                            elide: Text.ElideRight
                            textFormat: Text.PlainText
                            font.family: Tokens.font.mono
                            font.pixelSize: Tokens.pixelSize.smaller
                            lineHeight: 1.15
                            clip: true
                            color: root.cText
                        }
                        Text {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            anchors.margins: 12
                            text: root.mode === "out" && root.outMarkdown ? "PgUp / PgDn: page  ·  Enter: copy all"
                                : root.mode === "out" ? root.outText.split("\n").length + " lines"
                                : detail.img ? (detail.it?.pin !== undefined ? "Pinned image" : (detail.it?.title ?? ""))
                            : detail.txt ? detail.txt.length + (detail.it?.kind === "clip" && detail.it.pin === undefined && root.clipDetailId === detail.it.id && root.clipDetailCut ? "+" : "") + " characters" + (detail.it?.pin !== undefined ? "  ·  pinned" : "") : ""
                            elide: Text.ElideRight
                            font.family: Tokens.font.main; font.pixelSize: Tokens.pixelSize.smallie
                            color: Tokens.colSubtext
                        }
                    }
                }

                // emoji grid
                Item {
                    id: egridWrap
                    parent: bodyHold
                    y: root.fieldHeight + 1
                    x: root.railW
                    width: parent.width - x - 8
                    height: 372
                    visible: root.view === "emoji"

                    GridView {
                        id: egrid
                        anchors.fill: parent
                        anchors.margins: 8
                        anchors.leftMargin: Math.floor((parent.width - root.emojiCols * cellWidth) / 2)
                        cellWidth: 64
                        cellHeight: 58
                        model: emojiModel
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        currentIndex: root.emojiSel
                        highlightFollowsCurrentItem: true
                        highlightMoveDuration: root.selAnim ? Tokens.ms(Tokens.motion.fastEffects) : 0
                        highlight: Rectangle { radius: Tokens.radius.small; color: root.cSel; visible: emojiModel.count > 0 }
                        delegate: Item {
                            id: ecell
                            required property int index
                            required property string e
                            Accessible.role: Accessible.ListItem
                            Accessible.name: root.emojiShown[index] ? root.emojiName(root.emojiShown[index]) : e
                            Accessible.selectable: true
                            Accessible.selected: root.emojiSel === index
                            Accessible.onPressAction: { root.emojiSel = index; root.trigger("enter") }
                            width: 64; height: 58
                            Text {
                                anchors.centerIn: parent
                                text: ecell.e
                                font.pixelSize: 30
                                scale: root.emojiSel === ecell.index ? 1.12 : 1
                                Behavior on scale { Anim { type: Anim.StandardSmall } }
                            }
                            MouseArea {
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                id: ecellArea
                                onPositionChanged: m => { if (root.pointerMoved(ecellArea, m) && !root.actionsOpen && root.emojiSel !== ecell.index) { root.selAnim = true; root.emojiSel = ecell.index } }
                                onClicked: mouse => {
                                    root.emojiSel = ecell.index
                                    if (mouse.button === Qt.RightButton) root.openActions()
                                    else root.trigger((mouse.modifiers & Qt.ControlModifier) ? "ctrl+enter" : "enter")
                                }
                            }
                        }
                    }
                    Column {
                        anchors.centerIn: parent
                        width: parent.width - 48
                        spacing: 6
                        visible: emojiModel.count === 0
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: root.emojis.length ? "search_off" : "hourglass_empty"
                            font.family: Tokens.font.icon; font.pixelSize: Tokens.iconSize.large * 2
                            color: Tokens.colSubtext
                        }
                        Text {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            text: root.emojis.length ? "No matching emoji" : root.emojiFailed ? "The list of emoji can't be read" : "Loading emoji…"
                            font.family: Tokens.font.main; font.pixelSize: Tokens.pixelSize.small; font.weight: Font.Medium
                            color: Tokens.colOnLayer1
                        }
                        Text {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            visible: root.emojis.length > 0
                            text: "Search by name, like heart, fire or thumbs up"
                            font.family: Tokens.font.main; font.pixelSize: Tokens.pixelSize.smallie
                            color: Tokens.colSubtext
                        }
                    }
                }

                // footer: provider / selection on the left, primary action + Actions on the right
                Item {
                    id: footer
                    visible: panel.bodyShown
                    y: panel.height - root.footerHeight
                    width: parent.width
                    height: root.footerHeight
                    Text {
                        id: footGlyph
                        x: 16
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.toast ? (root.toastBad ? "error" : "check_circle") : (root.modeInfo[root.mode]?.glyph ?? "search")
                        font.family: Tokens.font.icon; font.pixelSize: Tokens.iconSize.small
                        color: root.toast ? (root.toastBad ? root.cError : root.cAccent) : root.cDim
                    }
                    Text {
                        anchors.left: footGlyph.right
                        anchors.leftMargin: 8
                        anchors.right: footHints.left
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                        text: root.toast ? root.toast
                            : root.mode === "emoji" ? (root.cur ? root.emojiName(root.cur) : "Emoji & symbols")
                            : root.mode === "clip" ? "Clipboard history  ·  " + root.clips.length + (root.clips.length === 1 ? " entry" : " entries") + (root.clipPins.length ? ", " + root.clipPins.length + " pinned" : "") + (root.snippets.list.length ? ", " + root.snippets.list.length + (root.snippets.list.length === 1 ? " snippet" : " snippets") : "")
                            : root.mode === "out" ? root.outTitle
                            : root.mode ? root.modeInfo[root.mode].name
                            : root.homeMode ? "Home  ·  cb clipboard  ·  w windows  ·  tr translate  ·  > commands"
                            : "NexusOS Spotlight"
                        font.family: Tokens.font.main; font.pixelSize: Tokens.pixelSize.smallie
                        color: root.toast ? (root.toastBad ? root.cError : root.cAccent) : root.cDim
                    }
                    Row {
                        id: footHints
                        anchors.right: parent.right
                        anchors.rightMargin: 8
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8
                        readonly property var acts: root.actionsFor(root.cur)
                        // the markdown reader: scrolling is the main thing, Esc goes back
                        HintChip {
                            visible: root.mode === "out" && root.outMarkdown
                            label: "Scroll"
                            keys: "↑↓"
                        }
                        HintChip {
                            visible: root.mode === "out" && root.outMarkdown
                            label: "Back"
                            keys: "Esc"
                        }
                        HintChip {
                            visible: footHints.acts.length > 0 && !(root.mode === "out" && root.outMarkdown)
                            label: root.confirmKey && root.confirmKey === root.cur?.key ? "Confirm" : (footHints.acts[0]?.label ?? "")
                            keys: "↵"
                            destructive: !!root.confirmKey && root.confirmKey === root.cur?.key
                        }
                        HintChip {
                            visible: footHints.acts.length > 1
                            label: "Actions"
                            keys: "Ctrl K"
                            strong: root.actionsOpen
                        }
                    }
                }

                // action panel (Ctrl+K): every action of the selected result with its shortcut
                MouseArea {
                    anchors.fill: parent
                    z: 48
                    visible: root.actionsOpen
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onPressed: root.actionsOpen = false
                    onWheel: {}
                }
                Rectangle {
                    id: actionPanel
                    z: 49
                    width: 290
                    height: actCol.implicitHeight + 12
                    x: parent.width - width - 10
                    y: panel.height - root.footerHeight - height - 6
                    radius: Tokens.radius.small
                    color: Tokens.m3surfaceContainerHigh
                    border.width: 1
                    border.color: Tokens.colHairline
                    opacity: root.actionsOpen ? 1 : 0
                    scale: root.actionsOpen || Tokens.reduceMotion ? 1 : 0.96
                    transformOrigin: Item.BottomRight
                    visible: opacity > 0
                    Behavior on opacity { Anim { type: Anim.DefaultEffects } }
                    Behavior on scale { Anim { type: Anim.StandardSmall } }

                    Column {
                        id: actCol
                        x: 6; y: 6
                        width: parent.width - 12
                        Text {
                            width: parent.width
                            leftPadding: 8; topPadding: 4; bottomPadding: 6
                            text: root.actionItem?.title ?? ""
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            font.family: Tokens.font.main; font.pixelSize: Tokens.pixelSize.smallie; font.weight: Font.DemiBold
                            color: root.cDim
                        }
                        Repeater {
                            model: root.actionList
                            delegate: Rectangle {
                                id: act
                                required property var modelData
                                required property int index
                                readonly property bool sel: root.actionSel === index
                                Accessible.role: Accessible.MenuItem
                                Accessible.name: modelData.label
                                Accessible.description: root.keyLabel(modelData.keys[0])
                                Accessible.onPressAction: root.runAction(root.actionItem, modelData)
                                width: actCol.width
                                height: Tokens.size.control
                                radius: Tokens.radius.verysmall
                                color: sel ? root.cSel : "transparent"
                                Behavior on color { CAnim { baseDuration: Tokens.motion.fastEffects } }
                                Text {
                                    id: actGlyph
                                    x: 9
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: act.modelData.glyph
                                    font.family: Tokens.font.icon; font.pixelSize: Tokens.iconSize.small
                                    color: act.sel ? root.cSelText : root.cAccent
                                }
                                Text {
                                    anchors.left: actGlyph.right
                                    anchors.leftMargin: 10
                                    anchors.right: actKeys.left
                                    anchors.rightMargin: 8
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: act.modelData.label + (act.modelData.confirm ? "  (confirm)" : "")
                                    elide: Text.ElideRight
                                    font.family: Tokens.font.main; font.pixelSize: Tokens.pixelSize.smallie
                                    color: act.sel ? root.cSelText : root.cText
                                }
                                HintChip {
                                    id: actKeys
                                    anchors.right: parent.right
                                    anchors.rightMargin: 6
                                    anchors.verticalCenter: parent.verticalCenter
                                    keys: root.keyLabel(act.modelData.keys[0])
                                    height: Tokens.size.control - 10
                                    onSel: act.sel
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    onPositionChanged: root.actionSel = act.index
                                    onClicked: root.runAction(root.actionItem, act.modelData)
                                }
                            }
                        }
                    }
                }

                // all applications (empty query)
                Item {
                    id: gridWrap
                    parent: bodyHold
                    y: root.fieldHeight + 1
                    x: root.railW
                    width: parent.width - x - 8
                    height: panel.appsHeight
                    visible: root.view === "apps"

                    GridView {
                        id: grid
                        anchors.fill: parent
                        anchors.leftMargin: Math.floor((parent.width - root.gridCols * root.cellW) / 2)
                        anchors.rightMargin: anchors.leftMargin
                        anchors.bottomMargin: 6
                        model: allModel
                        cellWidth: root.cellW
                        cellHeight: root.cellH
                        clip: true
                        reuseItems: true
                        cacheBuffer: root.cellH * 2
                        boundsBehavior: Flickable.StopAtBounds
                        interactive: !root.menuEntry
                        onMovementStarted: scrollAnim.stop()

                        header: Column {
                            width: grid.width
                            Item {
                                width: parent.width
                                height: root.headerHeight
                                visible: root.freqCount > 0
                                Text {
                                    x: 12; anchors.bottom: parent.bottom; anchors.bottomMargin: 5
                                    text: "Frequently used"
                                    font.family: Tokens.font.main; font.pixelSize: Tokens.pixelSize.small; font.weight: Font.DemiBold
                                    color: Tokens.colOnLayer1
                                }
                            }
                            Row {
                                visible: root.freqCount > 0
                                bottomPadding: 4
                                Repeater {
                                    model: freqModel
                                    delegate: AppCell {
                                        required property int index
                                        uIndex: index
                                    }
                                }
                            }
                            Item {
                                width: parent.width
                                height: root.headerHeight
                                Text {
                                    x: 12; anchors.bottom: parent.bottom; anchors.bottomMargin: 5
                                    text: "Apps"
                                    font.family: Tokens.font.main; font.pixelSize: Tokens.pixelSize.small; font.weight: Font.DemiBold
                                    color: Tokens.colOnLayer1
                                }
                            }
                        }

                        delegate: AppCell {
                            required property int index
                            uIndex: root.freqCount + index
                        }

                        Anim { id: scrollAnim; target: grid; property: "contentY"; type: Anim.StandardSmall }

                        // mouse wheel: eased steps (touchpad pixel scrolling passes through to the GridView)
                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.NoButton
                            onWheel: wheel => {
                                if (wheel.phase !== Qt.NoScrollPhase || wheel.angleDelta.y === 0) { wheel.accepted = false; return }
                                const minY = grid.originY
                                const maxY = Math.max(minY, grid.originY + grid.contentHeight - grid.height)
                                const base = scrollAnim.running ? scrollAnim.to : grid.contentY
                                const to = Math.max(minY, Math.min(maxY, base - wheel.angleDelta.y / 120 * root.cellH))
                                if (to === grid.contentY) return
                                scrollAnim.to = to
                                scrollAnim.restart()
                            }
                        }
                    }
                }

                // the app screen has no footer: what was just done, or went wrong, is said here
                Rectangle {
                    parent: gridWrap
                    z: 1
                    visible: root.toast !== ""
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 12
                    width: Math.min(parent.width - 24, said.implicitWidth + 24)
                    height: Tokens.size.control
                    radius: Tokens.radius.small
                    color: Tokens.m3surfaceContainerHigh
                    border.width: 1
                    border.color: Tokens.colHairline
                    Text {
                        id: said
                        anchors.fill: parent
                        anchors.leftMargin: 12; anchors.rightMargin: 12
                        verticalAlignment: Text.AlignVCenter
                        elide: Text.ElideRight
                        text: root.toast
                        textFormat: Text.PlainText
                        font.family: Tokens.font.main; font.pixelSize: Tokens.pixelSize.smallie
                        color: root.toastBad ? root.cError : root.cText
                    }
                }

                // right-click menu for an app tile
                MouseArea {
                    anchors.fill: parent
                    z: 40
                    visible: root.menuEntry !== null || root.fieldMenu
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onPressed: { root.menuEntry = null; root.fieldMenu = false }
                    onWheel: {}
                }
                Rectangle {
                    id: menu
                    z: 41
                    visible: root.menuEntry !== null || root.fieldMenu
                    x: root.menuX
                    y: Math.min(root.menuY, panel.height - height - 8)
                    width: 188
                    height: menuCol.implicitHeight + 8
                    radius: Tokens.radius.small
                    color: Tokens.m3surfaceContainerHigh
                    border.width: 1
                    border.color: Tokens.colHairline

                    Column {
                        id: menuCol
                        x: 4; y: 4
                        width: parent.width - 8
                        Repeater {
                            model: root.menuItems()
                            delegate: Rectangle {
                                id: mi
                                required property var modelData
                                width: menuCol.width
                                height: Tokens.size.control
                                radius: Tokens.radius.verysmall
                                required property int index
                                Accessible.role: Accessible.MenuItem
                                Accessible.name: modelData.text
                                Accessible.onPressAction: root.menuActivate(modelData.act)
                                readonly property bool sel: miArea.containsMouse || root.menuSel === mi.index
                                color: mi.sel ? root.cSel : "transparent"
                                Text {
                                    x: 10
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: mi.modelData.text
                                    textFormat: Text.PlainText
                                    font.family: Tokens.font.main; font.pixelSize: Tokens.pixelSize.smallie
                                    color: mi.sel ? root.cSelText : root.cText
                                }
                                MouseArea {
                                    id: miArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    onEntered: root.menuSel = mi.index
                                    onClicked: root.menuActivate(mi.modelData.act)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
