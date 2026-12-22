import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.widgets.surface
import qs.modules.common.functions
import qs.modules.common.motion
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
 * Type to filter, Esc closes. Opens on the active screen. Nothing exists or runs while closed (Loader).
 */
Scope {
    id: root

    function toggle() { if (loader.active) loader.active = false; else open(); }
    function open() { screenName = ActiveScreen.name; loader.active = true; }
    function close() { loader.active = false; }
    property string screenName: ""

    // ---------- bind data -> categories ----------
    readonly property var categories: [
        { id: "windows",  name: Translation.tr("Windows"),        icon: "select_window" },
        { id: "desktops", name: Translation.tr("Desktops"),       icon: "view_carousel" },
        { id: "launch",   name: Translation.tr("Launch"),         icon: "rocket_launch" },
        { id: "extras",   name: Translation.tr("NexusOS extras"), icon: "auto_awesome" },
        { id: "media",    name: Translation.tr("Media"),          icon: "music_note" },
        { id: "screens",  name: Translation.tr("Screens"),        icon: "desktop_windows" },
    ]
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
    function keyName(k) {
        if (k in keyNames) return keyNames[k];
        if (/^XF86/.test(k)) return k.replace(/^XF86/, "").replace(/([a-z])([A-Z])/g, "$1 $2");
        return k.length === 1 ? k.toUpperCase() : k;
    }
    // clearer names for the collapsed rows; the rest just lose their "Category:" prefix
    // labels: the shared map in modules/common/shortcuts/ShortcutNames.qml (also used by Settings > Keyboard shortcuts)
    function strip(d) { return ShortcutNames.label(d); }

    function build(binds) {
        // 1) group "... N" and "... Left|Right|Up|Down" variants
        const groups = {};
        const order = [];
        for (const b of binds) {
            if (b.submap !== "" || !b.description || b.catch_all) continue;
            const d = b.description.trim();
            let m = /^(.*?)\s+(\d+|left|right|up|down)$/i.exec(d);
            // a direction is only a variant when the key really is that arrow ("Shut down" on Del is not)
            if (m && !/^\d+$/.test(m[2]) && !["Left", "Right", "Up", "Down"].includes(b.key)) m = null;
            const base = m ? m[1] : d;
            const gk = base + "|" + b.modmask + "|" + (m ? "v" : b.key);
            if (!groups[gk]) { groups[gk] = { desc: base, mask: b.modmask, keys: [], variants: [], cat: categoryOf(d) }; order.push(gk); }
            const g = groups[gk];
            if (m) g.variants.push(m[2]); else g.keys.push(b.key);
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

    Loader {
        id: loader
        active: false
        onActiveChanged: GlobalStates.cheatsheetOpen = active

        sourceComponent: PanelWindow {
            id: win
            visible: true
            screen: Quickshell.screens.find(s => s.name === root.screenName) ?? ActiveScreen.screen
            anchors { top: true; bottom: true; left: true; right: true }
            exclusiveZone: 0
            color: "transparent"
            WlrLayershell.namespace: "quickshell:cheatsheet"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

            property var rows: []
            property string filter: ""
            readonly property var shown: {
                const q = filter.trim().toLowerCase();
                if (!q) return rows;
                return rows.filter(r => r.title.toLowerCase().includes(q)
                    || r.combos.some(c => c.join(" ").toLowerCase().includes(q)));
            }

            Process {
                running: true
                command: ["hyprctl", "binds", "-j"]
                stdout: StdioCollector {
                    onStreamFinished: { try { win.rows = root.build(JSON.parse(text)); } catch (e) { console.log("cheatsheet: bad binds json", e); } }
                }
            }

            // dim + click outside closes
            Rectangle {
                anchors.fill: parent
                color: Appearance.m3colors.m3scrim
                opacity: 0.35 * panel.appear
                MouseArea { anchors.fill: parent; onClicked: root.close() }
            }

            // ---- the panel
            Rectangle {
                id: panel
                property real appear: 0
                Component.onCompleted: appear = 1
                Behavior on appear { Anim { type: Anim.Standard } }
                // keep clear of the bar (top) and the dock (bottom): centred in the space between them
                readonly property real topReserve: Appearance.sizes.barHeight + 8
                readonly property real bottomReserve: (Config.options?.dock?.height ?? 60) + 32
                anchors.centerIn: parent
                anchors.verticalCenterOffset: (topReserve - bottomReserve) / 2 + 16 * (1 - appear)
                opacity: appear
                scale: 0.97 + 0.03 * appear
                width: Math.min(win.width - 80, 1180)
                height: Math.min(win.height - topReserve - bottomReserve - 32, header.height + cardsFlick.contentHeight + 24 * 2 + 16)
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
                    subtitle: Translation.tr("%1 shortcuts · live from your Hyprland config").arg(win.rows.length)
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
                        icon: "close"
                        tooltip: Translation.tr("Close")
                        danger: true
                        onClicked: root.close()
                    }
                }

                // ---- cards (masonry: 3 columns, each card goes to the shortest column)
                StyledFlickable { // scrollbar + smooth wheel (was a plain Flickable: cut off with no cue)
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
                    visible: cardsFlick.contentY + cardsFlick.height < cardsFlick.contentHeight - 1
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
