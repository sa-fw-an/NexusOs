import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.widgets.surface
import qs.modules.common.panelmotion
import qs.modules.common.shortcuts
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

/**
 * NexusOS keyboard cheatsheet (SUPER + /, `qs -c nexus ipc call cheatsheet toggle|open|close`).
 *
 * Data-driven: every time it opens it reads the live binds (`hyprctl binds -j`: the base config and
 * ~/.config/hypr/custom/keybinds.lua together, with their `description`), so a new bind shows up as soon
 * as it has a description. Rows are sorted into six cards (Windows, Desktops, Launch, NexusOS extras,
 * Media, Screens); "... 1".."... 10" and "... Left/Right/Up/Down" variants collapse into one row; the
 * same action on two combos is one row with "or".
 * Clock language: a centred panel, category icons in cookies, key caps as small rounded pills.
 * Type to filter, Esc closes. Opens on the active screen. Built in the background at its first use, once the binds are
 * known, and then kept: hidden it has no window and nothing runs in it.
 */
Scope {
    id: root

    property bool wanted: false // the open state
    property bool built: false
    property bool sheetReady: false
    property var rows: []
    property string bindsText: ""
    function toggle() { if (root.wanted) root.close(); else root.open(); }
    function open() { if (GlobalStates.screenLocked) return; if (!root.wanted) screenName = ActiveScreen.name; root.wanted = true; bindsProc.running = true; }
    function close() { root.wanted = false; }
    onWantedChanged: GlobalStates.cheatsheetOpen = root.wanted
    Connections { // the lock and the setup switcher close it by the shared switch
        target: GlobalStates
        function onCheatsheetOpenChanged() { if (!GlobalStates.cheatsheetOpen) root.close(); }
    }
    property string screenName: ""
    GivesWay { active: root.wanted; onAsked: root.close() }

    // ---------- bind data -> categories ----------
    readonly property var categories: [
        { id: "windows",  name: Translation.tr("Windows"),        icon: "select_window" },
        { id: "desktops", name: Translation.tr("Desktops"),       icon: "view_carousel" },
        { id: "launch",   name: Translation.tr("Launch"),         icon: "rocket_launch" },
        { id: "extras",   name: Translation.tr("System and tools"), icon: "auto_awesome" },
        { id: "media",    name: Translation.tr("Media"),          icon: "music_note" },
        { id: "screens",  name: Translation.tr("Screens"),        icon: "desktop_windows" },
        { id: "apps",     name: Translation.tr("Inside most apps"), icon: "edit" },
    ]
    // what the programs themselves answer to; no list of the system knows these, and "copy" is what people look for first
    readonly property var appRows: [
        [Translation.tr("Copy"), ["Ctrl", "C"]], [Translation.tr("Cut"), ["Ctrl", "X"]], [Translation.tr("Paste"), ["Ctrl", "V"]],
        [Translation.tr("Undo"), ["Ctrl", "Z"]], [Translation.tr("Redo"), ["Ctrl", "Shift", "Z"], ["Ctrl", "Y"]],
        [Translation.tr("Select all"), ["Ctrl", "A"]], [Translation.tr("Find"), ["Ctrl", "F"]], [Translation.tr("Save"), ["Ctrl", "S"]],
        [Translation.tr("Open a file"), ["Ctrl", "O"]], [Translation.tr("New"), ["Ctrl", "N"]], [Translation.tr("Print"), ["Ctrl", "P"]],
        [Translation.tr("New tab"), ["Ctrl", "T"]], [Translation.tr("Close tab"), ["Ctrl", "W"]], [Translation.tr("Larger or smaller text"), ["Ctrl", "+"], ["Ctrl", "−"]],
        [Translation.tr("Rename a file"), ["F2"]], [Translation.tr("Copy and paste in the terminal"), ["Ctrl", "Shift", "C"], ["Ctrl", "Shift", "V"]]
    ].map(r => ({ cat: "apps", title: r[0], combos: r.slice(1) }))
    function categoryOf(d) {
        if (/^Media:/.test(d)) return "media";
        if (/^Window:/.test(d)) return "windows";
        if (/^(Project|Screen):|Screenshot|Screen snip|Record (region|screen)|Translate screen/i.test(d)) return "screens";
        if (/^App:|Spotlight|Clipboard history|Edit user keybinds|^Utilities: Emoji/i.test(d)) return "launch";
        if (/^Workspace|Mission Control|Switch windows|overview/i.test(d)) return "desktops";
        if (/minimi[sz]e/i.test(d)) return "windows";
        return "extras";
    }
    function modsOf(mask) {
        const out = [];
        if (mask & 64) out.push("Super");
        if (mask & 4) out.push("Ctrl");
        if (mask & 8) out.push("Alt");
        if (mask & 1) out.push("Shift");
        return out;
    }
    readonly property var keyNames: ({
        "Slash": "/", "Return": "Enter", "Period": ".", "Comma": ",", "Minus": "−", "Equal": "=", "Space": "Space",
        "Page_Up": "PgUp", "Page_Down": "PgDn", "Left": "←", "Right": "→", "Up": "↑", "Down": "↓",
        "Escape": "Esc", "Delete": "Del", "Print": "PrtSc", "Tab": "Tab", "BackSpace": "⌫",
        "mouse:272": "Left drag", "mouse:273": "Right drag", "SUPER_L": "", "mouse_down": "Scroll ↓", "mouse_up": "Scroll ↑"
    })
    // a bind on a key's place has no name: only its code, as on the key above Tab
    readonly property var codeNames: ({ 49: "`", 82: "Num −", 86: "Num +" })
    function keyOf(b) { return b.key || (codeNames[b.keycode] ?? (b.keycode ? `Key ${b.keycode}` : "")); }
    function keyName(k) {
        if (k in keyNames) return keyNames[k];
        if (/^XF86/.test(k)) return k.replace(/^XF86/, "").replace(/([a-z])([A-Z])/g, "$1 $2");
        return k.length === 1 ? k.toUpperCase() : k;
    }
    // clearer names for the collapsed rows; the rest just lose their "Category:" prefix
    // labels: the shared map in modules/common/shortcuts/ShortcutNames.qml (also used by Settings > Keyboard shortcuts)
    function strip(d) { return ShortcutNames.label(d); }

    function onDigit(b, n) { // the key of the number row or the keypad (by its place: 10-19 and 79-90)
        return b.key === String(n % 10) || /^(code:|KP_)/i.test(b.key) || !b.key && (b.keycode === (n % 10 || 10) + 9 || b.keycode >= 79 && b.keycode <= 90);
    }
    function build(binds) {
        // 1) group "... N" and "... Left|Right|Up|Down" variants
        const groups = {};
        const order = [];
        for (const b of binds) {
            if (b.submap !== "" || !b.description || b.catch_all) continue;
            const d = b.description.trim();
            let m = /^(.*?)\s+(\d+|left|right|up|down)$/i.exec(d);
            // a direction is only a variant when the key really is that arrow ("Shut down" on Del is not)
            if (m && !/^\d+$/.test(m[2]) && !["left", "right", "up", "down"].includes(String(b.key).toLowerCase())) m = null;
            // nor is a number when the key is another one ("Open notes 2" on N)
            if (m && /^\d+$/.test(m[2]) && !onDigit(b, Number(m[2]))) m = null;
            const base = m ? m[1] : d;
            const gk = base + "|" + b.modmask + "|" + (!m ? keyOf(b) : /^\d+$/.test(m[2]) ? "number" : "direction");
            if (!groups[gk]) { groups[gk] = { desc: base, mask: b.modmask, keys: [], variants: [], cat: categoryOf(d) }; order.push(gk); }
            const g = groups[gk];
            if (m) g.variants.push(m[2]); else g.keys.push(keyOf(b));
        }
        // 2) one combo per group, then merge rows with the same title ("or")
        const rows = {};
        const rowOrder = [];
        const dirs = { left: "←", right: "→", up: "↑", down: "↓" };
        for (const gk of order) {
            const g = groups[gk];
            let key;
            if (g.variants.length) {
                const v = g.variants.map(x => x.toLowerCase());
                if (v.every(x => dirs[x])) key = ["left", "up", "down", "right"].filter(x => v.includes(x)).map(x => dirs[x]).join(" ");
                else {
                    const nums = v.map(Number).sort((a, b) => a - b);
                    key = nums.length > 2 ? `${nums[0]} … ${nums[nums.length - 1] % 10}` : nums.join(" ");
                }
            } else key = keyName(g.keys[0] ?? "");
            const caps = root.modsOf(g.mask).concat(key ? [key] : []);
            const title = strip(g.desc);
            const rk = g.cat + "|" + title;
            if (!rows[rk]) { rows[rk] = { cat: g.cat, title: title, combos: [] }; rowOrder.push(rk); }
            if (!rows[rk].combos.some(c => c.join("+") === caps.join("+"))) rows[rk].combos.push(caps);
        }
        return rowOrder.map(k => rows[k]);
    }

    Process { // on every opening; the rows are only remade when the binds have changed
        id: bindsProc
        command: ["hyprctl", "binds", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (text !== root.bindsText) {
                    try { root.rows = root.build(JSON.parse(text)).concat(root.appRows); root.bindsText = text; } catch (e) { // the keys of the programs are still true
                        console.warn("[Cheatsheet] the shortcuts could not be read:", e);
                        root.rows = root.appRows;
                        root.bindsText = "";
                    }
                }
                root.built = true;
            }
        }
    }

    LazyLoader {
        activeAsync: root.built
        onItemChanged: root.sheetReady = true // every row exists now

        component: PanelWindow {
            id: win
            visible: motion.mapped
            // from the screen: a hidden window has another size, and the columns must not change with it
            readonly property real sw: win.screen?.width ?? 1920
            readonly property real sh: win.screen?.height ?? 1080
            screen: Quickshell.screens.find(s => s.name === root.screenName) ?? ActiveScreen.screen
            anchors { top: true; bottom: true; left: true; right: true }
            exclusiveZone: 0
            color: "transparent"
            WlrLayershell.namespace: "quickshell:cheatsheet"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: root.wanted ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            mask: root.wanted ? null : passThrough
            Region { id: passThrough }

            readonly property var rows: root.rows
            PanelMotion {
                id: motion
                wanted: root.wanted && root.sheetReady
                onClosed: { search.text = ""; cardsFlick.contentY = 0; } // the next opening starts afresh
            }
            Connections {
                target: root
                function onWantedChanged() { if (root.wanted) search.forceActiveFocus(); }
            }
            property string filter: ""
            readonly property var shown: {
                const q = filter.trim().toLowerCase();
                if (!q) return rows;
                const keys = q.replace(/\s*\+\s*(?=\S)/g, " "); // "Super+Q" is how shortcuts are written; the caps are joined with spaces
                return rows.filter(r => r.title.toLowerCase().includes(q)
                    || r.combos.some(c => c.join(" ").toLowerCase().includes(keys)));
            }

            // dim + click outside closes
            Rectangle {
                anchors.fill: parent
                color: Appearance.m3colors.m3scrim
                opacity: 0.35 * motion.fade
                MouseArea { anchors.fill: parent; onClicked: root.close() }
            }

            // ---- the panel
            Rectangle {
                id: panel
                // keep clear of the bar (top) and the dock (bottom): centred in the space between them
                readonly property real topReserve: Appearance.sizes.barHeight + 8
                readonly property real bottomReserve: (Config.options?.dock?.height ?? 60) + 32
                anchors.centerIn: parent
                anchors.verticalCenterOffset: (topReserve - bottomReserve) / 2
                opacity: motion.fade
                transform: Translate { y: 16 * motion.shift }
                width: Math.min(win.sw - 80, 1180)
                height: Math.min(win.sh - topReserve - bottomReserve - 32, header.height + cardsFlick.contentHeight + 24 * 2 + 16)
                radius: Appearance.rounding.windowRounding // a window, like Settings
                color: Appearance.m3colors.m3surfaceContainerLow
                border.width: 1
                border.color: Appearance.colors.colCardBorder
                MouseArea { anchors.fill: parent }   // clicks inside don't close

                Keys.onEscapePressed: root.close()

                // header: the shared Settings header (icon + title left; search + plain close right)
                SurfaceHeader {
                    id: header
                    x: 24; y: 16
                    width: parent.width - 48
                    leftPadding: 0
                    rightPadding: 0
                    icon: "keyboard"
                    title: Translation.tr("Keyboard shortcuts")
                    subtitle: root.bindsText === "" ? Translation.tr("Your own shortcuts could not be read") : Translation.tr("%1 shortcuts · your current keys").arg(win.rows.length)
                    SearchField {
                        id: search
                        Layout.preferredWidth: 300
                        Layout.rightMargin: Appearance.spacing.xs
                        placeholderText: Translation.tr("Filter shortcuts")
                        focus: true
                        onTextChanged: win.filter = text
                        Keys.onEscapePressed: { if (text) text = ""; else root.close(); }
                        // the sheet could only be scrolled with the mouse (focus stays in the filter field):
                        // Up / Down a line, Page Up / Page Down a page, Ctrl+Home / Ctrl+End the ends
                        Keys.onPressed: event => {
                            const f = cardsFlick, k = event.key;
                            const maxY = Math.max(0, f.contentHeight - f.height);
                            let y = f.contentY;
                            if (k === Qt.Key_Down) y += 48;
                            else if (k === Qt.Key_Up) y -= 48;
                            else if (k === Qt.Key_PageDown) y += f.height - 48;
                            else if (k === Qt.Key_PageUp) y -= f.height - 48;
                            else if ((event.modifiers & Qt.ControlModifier) && k === Qt.Key_Home) y = 0;
                            else if ((event.modifiers & Qt.ControlModifier) && k === Qt.Key_End) y = maxY;
                            else return;
                            f.contentY = Math.max(0, Math.min(maxY, y));
                            event.accepted = true;
                        }
                        Component.onCompleted: forceActiveFocus()
                    }
                    HeaderIconButton {
                        icon: "menu_book"
                        tooltip: Translation.tr("Guide book: what everything does")
                        onClicked: { root.close(); Hyprland.dispatch('hl.dsp.global("quickshell:guideToggle")'); }
                    }
                    HeaderIconButton {
                        icon: "close"
                        tooltip: Translation.tr("Close")
                        danger: true
                        onClicked: root.close()
                    }
                }

                // ---- cards (masonry: 3 columns, each card goes to the shortest column)
                StyledFlickable { // scrollbar + smooth wheel
                    id: cardsFlick
                    x: 24
                    y: header.y + header.height + 16
                    width: parent.width - 48
                    height: parent.height - y - 24
                    clip: true
                    contentWidth: width
                    contentHeight: cols.height
                    boundsBehavior: Flickable.StopAtBounds

                    readonly property int ncol: width > 1000 ? 3 : width > 640 ? 2 : 1
                    readonly property real colW: (width - 16 * (ncol - 1)) / ncol
                    readonly property var cards: root.categories.map(c => ({ cat: c, rows: win.shown.filter(r => r.cat === c.id) }))
                                                        .filter(c => c.rows.length > 0)
                    // estimated heights for column assignment (header 56 + rows)
                    readonly property var placement: {
                        const h = Array(ncol).fill(0), out = [];
                        for (const c of cards) {
                            const est = 64 + c.rows.reduce((n, r) => n + (r.combos.length > 1 ? 58 : 36), 0);
                            const i = h.indexOf(Math.min(...h));
                            out.push(i); h[i] += est + 16;
                        }
                        return out;
                    }

                    Row {
                        id: cols
                        spacing: Appearance.spacing.l
                        Repeater {
                            model: cardsFlick.ncol
                            Column {
                                required property int index
                                readonly property int colIndex: index
                                width: cardsFlick.colW
                                spacing: Appearance.spacing.l
                                Repeater {
                                    model: cardsFlick.cards.filter((c, i) => cardsFlick.placement[i] === colIndex)
                                    // a category: icon in a cookie, then one row per shortcut (title left, key caps right)
                                    delegate: Rectangle {
                                        width: cardsFlick.colW
                                    id: card
                                    required property var modelData
                                    height: cardCol.height + 28
                                    radius: Appearance.rounding.card
                                    color: Appearance.colors.colCard
                                    border.width: 1
                                    border.color: Appearance.colors.colCardBorder
                                    Column {
                                        id: cardCol
                                        x: 16; y: 14
                                        width: parent.width - 32
                                        spacing: Appearance.spacing.xs
                                        Row {
                                            spacing: Appearance.spacing.s
                                            height: 40
                                            MaterialCookie {
                                                sides: 9
                                                implicitSize: 36
                                                anchors.verticalCenter: parent.verticalCenter
                                                color: Appearance.colors.colSecondaryContainer
                                                MaterialSymbol {
                                                    anchors.centerIn: parent
                                                    text: card.modelData.cat.icon
                                                    iconSize: 19
                                                    color: Appearance.colors.colOnSecondaryContainer
                                                }
                                            }
                                            StyledText {
                                                anchors.verticalCenter: parent.verticalCenter
                                                text: card.modelData.cat.name
                                                font.pixelSize: Appearance.font.pixelSize.normal
                                                font.weight: Font.DemiBold
                                                color: Appearance.colors.colOnLayer1
                                            }
                                        }
                                        Repeater {
                                            model: card.modelData.rows
                                            delegate: Item {
                                                id: row
                                                required property var modelData
                                                width: cardCol.width
                                                height: Math.max(32, combos.height + 6, rowTitle.implicitHeight + 8)
                                                StyledText {
                                                    id: rowTitle
                                                    anchors.left: parent.left
                                                    anchors.right: combos.left; anchors.rightMargin: Appearance.spacing.m
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    text: row.modelData.title
                                                    wrapMode: Text.Wrap // long labels take two lines in the 3-column layout
                                                    maximumLineCount: 2
                                                    elide: Text.ElideRight
                                                    font.pixelSize: Appearance.font.pixelSize.smallie
                                                    color: Appearance.colors.colOnLayer1
                                                }
                                                Column {
                                                    id: combos
                                                    anchors.right: parent.right
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    spacing: Appearance.spacing.xs
                                                    Repeater {
                                                        model: row.modelData.combos
                                                        delegate: Row {
                                                            id: combo
                                                            required property var modelData
                                                            required property int index
                                                            anchors.right: parent.right
                                                            spacing: Appearance.spacing.xs
                                                            StyledText {
                                                                visible: combo.index > 0
                                                                anchors.verticalCenter: parent.verticalCenter
                                                                text: Translation.tr("or")
                                                                font.pixelSize: Appearance.font.pixelSize.smallest
                                                                color: Appearance.colors.colSubtext
                                                            }
                                                            Repeater {
                                                                model: combo.modelData
                                                                delegate: KeyCap { // shared (modules/common/shortcuts)
                                                                    required property string modelData
                                                                    key: modelData
                                                                }
                                                            }
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
    }
                                }
                            }
                        }
                    }
                    StyledText {
                        visible: cardsFlick.cards.length === 0 && win.rows.length > 0
                        text: Translation.tr("No shortcut matches “%1”").arg(win.filter)
                        color: Appearance.colors.colSubtext
                        font.pixelSize: Appearance.font.pixelSize.small
                    }
                }
                Rectangle { // bottom fade while more cards are below
                    x: cardsFlick.x
                    width: cardsFlick.width
                    y: cardsFlick.y + cardsFlick.height - height
                    height: 24
                    visible: Appearance.edgeFades && cardsFlick.contentY + cardsFlick.height < cardsFlick.contentHeight - 1
                    gradient: Gradient {
                        GradientStop { position: 0; color: Qt.alpha(Appearance.m3colors.m3surfaceContainerLow, 0) }
                        GradientStop { position: 1; color: Appearance.m3colors.m3surfaceContainerLow }
                    }
                }
            }
        }
    }

    IpcHandler {
        target: "cheatsheet"
        function toggle(): void { root.toggle(); }
        function close(): void { root.close(); }
        function open(): void { root.open(); }
    }
    GlobalShortcut {
        name: "cheatsheetToggle"
        description: "Toggles cheatsheet on press"
        onPressed: root.toggle()
    }
    GlobalShortcut {
        name: "cheatsheetOpen"
        description: "Opens cheatsheet on press"
        onPressed: root.open()
    }
    GlobalShortcut {
        name: "cheatsheetClose"
        description: "Closes cheatsheet on press"
        onPressed: root.close()
    }
}
