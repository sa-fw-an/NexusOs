// NexusOS Settings UI (header + sidebar + pages). Hosted by SettingsWindow.qml inside the nexus shell
// (`qs -c nexus ipc call settings open <page>`) or by the standalone settings.qml fallback.
// The window has no compositor title bar (hyprbars rule "nexus-nobar-settings" in hypr/custom/termbar.lua):
// the header here is the drag handle and carries the only maximize / close buttons.
import qs.modules.common.motion
import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import QtQuick.Window
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.widgets.surface
import qs.modules.common.functions as CF
import qs.modules.settings.components
import qs.modules.settings.components.pages


Item {
    id: root
    property real contentPadding: 8
    // Sidebar entries and groups (SettingsPages.qml)
    property var pages: SettingsPages.list
    property var sections: SettingsPages.sections
    property int currentPage
    readonly property var currentPageData: root.pages[root.currentPage] ?? ({})

    // ---------------------------------------------------------------- sidebar model
    // Expanded groups, remembered in <state>/user/settings-sidebar.json
    property var expanded: ({ personal: true })
    readonly property bool searching: navSearch.text.trim().length > 0

    function sectionOf(i) {
        return root.pages[i]?.section ?? "";
    }
    // [{ section: {id,name,icon} | null, pages: [{ index, page }] }] in list order
    readonly property var navGroups: {
        const out = [];
        root.pages.forEach((p, i) => {
            if (p.hidden) return;
            const sec = p.section ?? "";
            const last = out.length ? out[out.length - 1] : null;
            if (sec && last && last.section && last.section.id === sec) {
                last.pages.push({ index: i, page: p });
            } else {
                out.push({ section: sec ? (root.sections.find(s => s.id === sec) ?? { id: sec, name: sec, icon: "folder" }) : null,
                           pages: [{ index: i, page: p }] });
            }
        });
        return out;
    }
    // Per-setting search index (after DMS settings_search_index.json + SettingsSearchService):
    // scripts/settings/extract_settings_index.py writes one entry per row { page, group, label, description, keywords }.
    property var settingsIndex: []
    FileView {
        path: CF.FileUtils.trimFileProtocol(Quickshell.shellPath("modules/settings/settings_search_index.json"))
        printErrors: false
        onLoaded: { try { root.settingsIndex = JSON.parse(text()); } catch (e) { root.settingsIndex = []; } }
    }
    readonly property var searchResults: {
        const q = navSearch.text.trim().toLowerCase();
        if (!q) return [];
        const list = [];
        root.pages.forEach((p, i) => {
            const sec = root.sections.find(s => s.id === p.section);
            if (p.name.toLowerCase().includes(q) || Translation.tr(p.name).toLowerCase().includes(q) || (p.keywords ?? "").includes(q)
                || (sec && sec.name.toLowerCase().includes(q)))
                list.push({ index: i, page: p });
        });
        // single settings: every word must hit the label, description, group or keywords ("cursor size", "caps")
        const words = q.split(/\s+/).filter(w => w.length > 0);
        const rows = [];
        for (const e of root.settingsIndex) {
            const label = Translation.tr(e.label), desc = e.description ? Translation.tr(e.description) : "";
            const hay = `${label} ${e.label} ${desc} ${e.group} ${(e.keywords ?? []).join(" ")}`.toLowerCase();
            if (!words.every(w => hay.includes(w))) continue;
            const i = root.pageIndex(e.page);
            if (i < 0) continue;
            const inLabel = label.toLowerCase().includes(q) ? 0 : 1; // label matches first
            rows.push({ index: i, page: root.pages[i], row: label, group: e.group ? Translation.tr(e.group) : "", rank: inLabel });
        }
        rows.sort((a, b) => a.rank - b.rank);
        return list.concat(rows.slice(0, 40));
    }
    // jump to one setting: open its page, scroll the row into view, flash its ring
    property string pendingRow: ""
    property string pendingGroup: "" // two rows of a page can share a name ("Position"): then the group decides
    function jumpTo(pageIdx, label, group = "") {
        root.pendingRow = label;
        root.pendingGroup = group;
        if (root.currentPage !== pageIdx) root.currentPage = pageIdx;
        rowFinder.restart();
    }
    function groupOf(row) {
        let p = row.parent;
        while (p && p.headerSuffix === undefined) p = p.parent;
        return p?.title ?? "";
    }
    // qs -c nexus ipc call settings row <page> <group> <label>, as written in settings_search_index.json (English)
    function showRow(page, group, label) {
        const i = root.pageIndex(page);
        if (i < 0) return "unknown page";
        if (root.settingsIndex.length > 0 && !root.settingsIndex.some(e => e.page === root.pages[i].name && e.label === label && (!group || e.group === group))) return "unknown row";
        root.jumpTo(i, Translation.tr(label), group ? Translation.tr(group) : "");
        return "ok";
    }
    function findRow(item, label, depth, group = "") {
        if (!item || depth > 40) return null;
        if (item.isSettingsRow === true && item.title === label && item.visible && (!group || root.groupOf(item) === group)) return item;
        const kids = item.contentItem && item.contentItem !== item ? [item.contentItem].concat(Array.from(item.children)) : Array.from(item.children);
        for (const k of kids) {
            const r = root.findRow(k, label, depth + 1, group);
            if (r) return r;
        }
        return null;
    }
    Timer { // the page builds asynchronously: retry until the row exists (about 2 s at most)
        id: rowFinder
        interval: 120
        repeat: true
        property int tries: 0
        property var lastFlashed: null
        onRunningChanged: if (running) tries = 0
        onTriggered: {
            const page = root.pageLoader?.item;
            const row = page && root.pageLoader.status === Loader.Ready && root.pageLoader.opacity > 0.5 ? (root.findRow(page, root.pendingRow, 0, root.pendingGroup) ?? (rowFinder.tries > 8 ? root.findRow(page, root.pendingRow, 0) : null)) : null;
            if (row && page.contentItem) {
                const y = row.mapToItem(page.contentItem, 0, 0).y;
                page.contentY = Math.max(0, Math.min(Math.max(0, page.contentHeight - page.height), y - page.height / 3));
                if (rowFinder.lastFlashed && rowFinder.lastFlashed !== row) rowFinder.lastFlashed.highlighted = false;
                row.highlighted = true;
                rowFinder.lastFlashed = row;
                unflash.restart();
                root.pendingRow = "";
                rowFinder.stop();
                return;
            }
            if (++rowFinder.tries > 16) { root.pendingRow = ""; rowFinder.stop(); }
        }
    }
    Timer {
        id: unflash
        interval: 1800
        onTriggered: if (rowFinder.lastFlashed) rowFinder.lastFlashed.highlighted = false
    }
    // Flat sidebar rows: { kind: "section", section } | { kind: "page", index, page, sectionId, depth }
    readonly property var navEntries: {
        if (root.searching) return root.searchResults.map(e => ({ kind: "page", index: e.index, page: e.page, sectionId: "", depth: 0, row: e.row ?? "", group: e.group ?? "" }));
        const out = [];
        root.navGroups.forEach(g => {
            if (g.section) out.push({ kind: "section", section: g.section, holds: g.pages.map(e => e.index) });
            g.pages.forEach(e => out.push({ kind: "page", index: e.index, page: e.page, sectionId: g.section ? g.section.id : "", depth: g.section ? 1 : 0 }));
        });
        return out;
    }
    // Pages reachable with the arrow keys, top to bottom
    readonly property var visibleOrder: root.searching ? root.searchResults.map(e => e.index)
        : root.navGroups.reduce((acc, g) => acc.concat(!g.section || root.isExpanded(g.section.id) ? g.pages.map(e => e.index) : []), [])

    // groups opened because their page was opened (search, a link): for this window only, never saved
    property var autoExpanded: ({})
    function isExpanded(id) { return root.autoExpanded[id] ?? root.expanded[id] ?? false; }
    function setExpanded(id, value) {
        const auto = Object.assign({}, root.autoExpanded);
        delete auto[id];
        root.autoExpanded = auto;
        const e = Object.assign({}, root.expanded);
        e[id] = value;
        root.expanded = e;
        if (navState.path.toString().length > 0) navState.setText(JSON.stringify({ expanded: e }, null, 2));
    }
    function revealCurrent() {
        const sec = root.sectionOf(root.currentPage);
        if (sec && !root.isExpanded(sec)) root.autoExpanded = Object.assign({}, root.autoExpanded, { [sec]: true });
    }
    onCurrentPageChanged: root.revealCurrent()

    FileView {
        id: navState
        path: `${CF.FileUtils.trimFileProtocol(Directories.state)}/user/settings-sidebar.json`
        printErrors: false // no file = defaults (written on the first expand / collapse)
        onLoaded: {
            try {
                const j = JSON.parse(navState.text());
                if (j.expanded) root.expanded = j.expanded;
            } catch (e) {}
            root.revealCurrent();
        }
    }

    function pageIndex(name) {
        if (!name) return -1;
        const key = n => String(n).toLowerCase().replace(/[^a-z0-9]/g, "");
        return root.pages.findIndex(p => key(p.name) === key(name) || (p.aliases ?? []).includes(key(name)));
    }
    function showPage(name) {
        const i = root.pageIndex(name);
        if (i >= 0) root.currentPage = i;
        return i >= 0;
    }

    // Opening page, by name or alias (e.g. "sound", "wifi"); later page changes animate.
    property string initialPage: ""
    currentPage: Math.max(0, root.pageIndex(root.initialPage))
    // Asked to close (Esc / close button); the hosting window decides what that means.
    signal closeRequested()
    property Loader pageLoader: slotA // the page on screen
    readonly property Item pageItem: root.pageLoader?.item ?? null

    // ---------------------------------------------------------------- window controls
    property bool maximized: false
    function toggleMaximize() {
        root.maximized = !root.maximized;
        Hyprland.dispatch(`hl.dsp.window.fullscreen({ mode = "maximized", action = "${root.maximized ? "set" : "unset"}" })`);
    }
    // Minimize = the NexusOS minimize (SUPER+H, custom/keybinds.lua): move the window to special:minimized.
    // The header button is a click in this window, so it is the active window (like toggleMaximize).
    function minimize() {
        Hyprland.dispatch(`hl.dsp.window.move({ workspace = "special:minimized", follow = false })`);
    }

    Connections {
        target: HyprSettings
        function onNavigateRequested(pageName) {
            root.showPage(pageName);
        }
    }

    Shortcut {
        sequences: [StandardKey.Cancel]
        enabled: !HyprSettings.modalOpen
        onActivated: {
            if (navSearch.text.length > 0) navSearch.text = "";
            else if (root.goBack()) return; // Esc leaves a subpage first (libadwaita NavigationView pop-on-escape)
            else root.closeRequested();
        }
    }
    // subpages ("‹ Displays") had a mouse-only back link; Alt+Left goes back like GNOME Settings / a browser
    function goBack() {
        const to = root.pageItem?.backTo ?? "";
        if (!to) return false;
        HyprSettings.navigateTo(to);
        return true;
    }
    Shortcut {
        sequences: [StandardKey.Back]
        enabled: !HyprSettings.modalOpen
        onActivated: root.goBack()
    }
    Shortcut {
        sequences: [StandardKey.Find]
        onActivated: navSearch.forceActiveFocus()
    }
    // Ctrl+PgUp / Ctrl+PgDown walk the sidebar order (GNOME Settings / browser tabs). Was
    // currentPage +-1 over the raw list: it landed on the hidden System overview and only worked with focus in the panes.
    readonly property var pageOrder: root.navGroups.reduce((acc, g) => acc.concat(g.pages.map(e => e.index)), [])
    function stepPage(d) {
        const o = root.pageOrder;
        const at = o.indexOf(root.currentPage);
        root.currentPage = o[at < 0 ? 0 : Math.max(0, Math.min(o.length - 1, at + d))];
    }
    Shortcut {
        sequences: ["Ctrl+PgDown"]
        onActivated: root.stepPage(1)
    }
    Shortcut {
        sequences: ["Ctrl+PgUp"]
        onActivated: root.stepPage(-1)
    }
    // keyboard cursor over the search results (pages and single settings). The old arrows walked
    // page indexes, so "Page › setting" rows were unreachable and duplicates of one page stuck the cursor.
    property int searchCursor: 0
    function activateEntry(e) {
        if (!e) return;
        if (e.row) root.jumpTo(e.index, e.row, e.group ?? "");
        else root.currentPage = e.index;
    }

    ColumnLayout {
        anchors {
            fill: parent
            margins: root.contentPadding
            topMargin: 0
        }
        spacing: 0

        // ------------------------------------------------------------ header (shared SurfaceHeader)
        SurfaceHeader {
            id: header
            Layout.fillWidth: true
            icon: "settings"
            title: Translation.tr("Settings")
            movesWindow: true // drag to move, double-click to maximize
            onDoubleClicked: root.toggleMaximize()
            HeaderIconButton { // window controls: minimize, maximize, close (34 px slots, 8 px gap, as termbar / CSD)
                icon: "remove"
                tooltip: Translation.tr("Minimize")
                onClicked: root.minimize()
            }
            HeaderIconButton {
                icon: root.maximized ? "close_fullscreen" : "open_in_full"
                tooltip: root.maximized ? Translation.tr("Restore") : Translation.tr("Maximize")
                onClicked: root.toggleMaximize()
            }
            HeaderIconButton {
                icon: "close"
                tooltip: Translation.tr("Close")
                danger: true
                onClicked: root.closeRequested()
            }
        }

        RowLayout { // Sidebar + content pane
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: root.contentPadding

            ColumnLayout { // Sidebar
                id: sidebar
                Layout.fillHeight: true
                Layout.preferredWidth: 248
                Layout.minimumWidth: 248
                Layout.maximumWidth: 248
                spacing: Appearance.spacing.s

                // Profile: avatar (cookie-shaped, like the clock), name, host. Avatar click = choose a picture.
                Rectangle {
                    id: pc
                    Layout.fillWidth: true
                    readonly property string user: Quickshell.env("USER") ?? ""
                    property string realName: ""
                    property string host: ""
                    property string icon: ""
                    property int rev: 0
                    property bool picking: false
                    implicitHeight: 72
                    radius: Appearance.rounding.small
                    color: pcMouse.containsMouse && !avatarMouse.containsMouse ? Appearance.colors.colLayer1Hover : "transparent"
                    Behavior on color {
                        CAnim { baseDuration: Appearance.animation.motion.fastEffects }
                    }

                    Runner { id: pcRunner }
                    function refresh() {
                        pcRunner.run(["bash", "-c", [
                            'getent passwd "$USER" | cut -d: -f5 | cut -d, -f1',
                            'cat /etc/hostname 2>/dev/null || hostname',
                            'if [ -s "$HOME/.face" ]; then echo "$HOME/.face"; elif [ -s "/var/lib/AccountsService/icons/$USER" ]; then echo "/var/lib/AccountsService/icons/$USER"; else echo; fi'].join("; ")],
                            (code, out) => {
                                const l = out.split("\n");
                                pc.realName = (l[0] ?? "").trim();
                                pc.host = (l[1] ?? "").trim();
                                pc.icon = (l[2] ?? "").trim();
                                pc.rev++;
                            });
                    }
                    function pick() {
                        if (pc.picking) return;
                        pc.picking = true;
                        pcRunner.run(["bash", "-c", 'p=$("$HOME/.local/bin/nexus-pick-image" "Choose a profile picture" "$HOME/Pictures") || exit 1; [ -f "$p" ] || exit 1; '
                            + 'cp -f "$p" "$HOME/.face.tmp" && mv -f "$HOME/.face.tmp" "$HOME/.face" && '
                            + 'busctl call org.freedesktop.Accounts "/org/freedesktop/Accounts/User$(id -u)" org.freedesktop.Accounts.User SetIconFile s "$HOME/.face" >/dev/null 2>&1; exit 0'],
                            () => {
                                pc.picking = false;
                                pc.refresh();
                            });
                    }
                    Component.onCompleted: pc.refresh()
                    // the card kept the old name, picture and device name after changing them in Users or
                    // Sharing; it re-reads them whenever you move to another page
                    Connections {
                        target: root
                        function onCurrentPageChanged() { pc.refresh(); }
                    }

                    MouseArea {
                        id: pcMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.showPage("Users")
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: Appearance.spacing.s
                        anchors.rightMargin: Appearance.spacing.s
                        spacing: Appearance.spacing.m

                        Item {
                            id: avatar
                            implicitWidth: 54
                            implicitHeight: 54
                            readonly property bool hasImage: avatarImg.status === Image.Ready
                            readonly property int sides: Config.options?.background?.widgets?.clock?.cookie?.sides ?? 12

                            MaterialCookie { // fallback: initial on a cookie
                                anchors.fill: parent
                                implicitSize: 54
                                sides: avatar.sides
                                visible: !avatar.hasImage
                                color: Appearance.colors.colPrimaryContainer
                                StyledText {
                                    anchors.centerIn: parent
                                    text: (Array.from(pc.realName || pc.user || "?")[0] ?? "?").toUpperCase() // code point, not half an emoji
                                    font.family: Appearance.font.family.title
                                    font.pixelSize: Appearance.font.pixelSize.hugeass
                                    color: Appearance.colors.colOnPrimaryContainer
                                }
                            }
                            Image {
                                id: avatarImg
                                anchors.fill: parent
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                cache: false
                                sourceSize.width: 108
                                sourceSize.height: 108
                                source: pc.icon ? `file://${pc.icon}?${pc.rev}` : ""
                                visible: avatar.hasImage
                                layer.enabled: true
                                layer.effect: MultiEffect {
                                    maskEnabled: true
                                    maskSource: cookieMask
                                    maskThresholdMin: 0.5
                                    maskSpreadAtMin: 1.0
                                }
                            }
                            MaterialCookie {
                                id: cookieMask
                                anchors.fill: parent
                                implicitSize: 54
                                sides: avatar.sides
                                color: Appearance.m3colors.m3shadow // mask only (opaque = shown)
                                visible: false
                                layer.enabled: true
                            }
                            Rectangle { // edit badge on hover
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                anchors.margins: -2
                                width: 22
                                height: 22
                                radius: height / 2
                                color: Appearance.colors.colPrimary
                                border.width: 2
                                border.color: Appearance.m3colors.m3background
                                opacity: avatarMouse.containsMouse || pc.picking ? 1 : 0
                                scale: avatarMouse.containsMouse || pc.picking ? 1 : 0.6
                                Behavior on opacity {
                                    Anim { type: Anim.DefaultEffects }
                                }
                                Behavior on scale {
                                    Anim { type: Anim.StandardSmall }
                                }
                                MaterialSymbol {
                                    anchors.centerIn: parent
                                    text: pc.picking ? "hourglass_empty" : "edit"
                                    iconSize: 13
                                    fill: 1
                                    color: Appearance.colors.colOnPrimary
                                }
                            }
                            MouseArea {
                                id: avatarMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: pc.pick()
                            }
                            StyledToolTip {
                                text: Translation.tr("Change picture")
                                extraVisibleCondition: avatarMouse.containsMouse
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 1
                            StyledText {
                                Layout.fillWidth: true
                                text: pc.realName || pc.user
                                elide: Text.ElideRight
                                font.family: Appearance.font.family.title
                                font.pixelSize: Appearance.font.pixelSize.normal
                                font.weight: Font.Medium
                                color: Appearance.colors.colOnLayer0
                            }
                            StyledText {
                                Layout.fillWidth: true
                                text: pc.host ? `${pc.host} · NexusOS` : "NexusOS"
                                elide: Text.ElideRight
                                font.pixelSize: Appearance.font.pixelSize.smallie
                                color: Appearance.colors.colSubtext
                            }
                        }
                    }
                }

                SearchField { // shared search field (common/widgets/SearchField.qml)
                    id: navSearch
                    Layout.fillWidth: true
                    placeholderText: Translation.tr("Search settings")
                    Keys.onDownPressed: {
                        navFlick.forceActiveFocus();
                        if (root.searching) {
                            root.searchCursor = 0;
                            root.activateEntry(root.navEntries[0]);
                        }
                    }
                    onTextChanged: root.searchCursor = 0
                    onAccepted: {
                        const r = root.searchResults[0];
                        if (r && r.row) root.jumpTo(r.index, r.row);
                        else if (r) root.currentPage = r.index;
                    }
                }

                Flickable {
                    id: navFlick
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    contentHeight: navColumn.implicitHeight
                    boundsBehavior: Flickable.StopAtBounds
                    activeFocusOnTab: true
                    ScrollBar.vertical: StyledScrollBar {}

                    // edge fades when more items are above / below (the nav was cut with no cue).
                    // parent: navFlick keeps them still while the content scrolls.
                    Rectangle {
                        parent: navFlick
                        anchors { left: parent.left; right: parent.right; top: parent.top }
                        height: 24
                        visible: navFlick.contentY > 1
                        gradient: Gradient {
                            GradientStop { position: 0; color: Appearance.m3colors.m3background }
                            GradientStop { position: 1; color: Qt.alpha(Appearance.m3colors.m3background, 0) }
                        }
                    }
                    Rectangle {
                        parent: navFlick
                        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                        height: 24
                        visible: navFlick.contentY + navFlick.height < navFlick.contentHeight - 1
                        gradient: Gradient {
                            GradientStop { position: 0; color: Qt.alpha(Appearance.m3colors.m3background, 0) }
                            GradientStop { position: 1; color: Appearance.m3colors.m3background }
                        }
                    }

                    function step(d) {
                        if (root.searching) {
                            const n = root.navEntries.length;
                            if (!n) return;
                            if (d < 0 && root.searchCursor === 0) { navSearch.forceActiveFocus(); return; } // back up into the field
                            root.searchCursor = Math.max(0, Math.min(n - 1, root.searchCursor + d));
                            root.activateEntry(root.navEntries[root.searchCursor]);
                            return;
                        }
                        // every page, like Ctrl+PgDown: pages in a collapsed section were unreachable from the
                        // keyboard (landing on one expands its section: revealCurrent)
                        const order = root.pageOrder;
                        if (!order.length) return;
                        const at = order.indexOf(root.currentPage);
                        const next = at < 0 ? 0 : Math.max(0, Math.min(order.length - 1, at + d));
                        root.currentPage = order[next];
                    }
                    Keys.onUpPressed: step(-1)
                    Keys.onDownPressed: step(1)
                    // Home / End / Page Up / Page Down in the sidebar (GTK list keys)
                    Keys.onPressed: event => {
                        const big = 1000;
                        if (event.key === Qt.Key_Home) step(root.searching ? -root.searchCursor : -big);
                        else if (event.key === Qt.Key_End) step(big);
                        else if (event.key === Qt.Key_PageUp) step(-8);
                        else if (event.key === Qt.Key_PageDown) step(8);
                        else return;
                        event.accepted = true;
                    }
                    // the arrows moved the selection off the bottom of the sidebar with no scroll; keep it in view
                    function reveal(item) {
                        if (!item) return;
                        const y = item.mapToItem(navColumn, 0, 0).y;
                        const h = item.fullHeight ?? item.height;
                        const maxY = Math.max(0, navFlick.contentHeight - navFlick.height);
                        let c = navFlick.contentY;
                        if (y < c + 24) c = y - 24;
                        else if (y + h > c + navFlick.height - 24) c = y + h - navFlick.height + 24;
                        navFlick.contentY = Math.max(0, Math.min(maxY, c));
                    }
                    Keys.onLeftPressed: {
                        const sec = root.sectionOf(root.currentPage);
                        if (sec) root.setExpanded(sec, false);
                    }
                    Keys.onRightPressed: root.revealCurrent()
                    Keys.onReturnPressed: if (root.searching) root.activateEntry(root.navEntries[root.searchCursor])
                    Keys.onEnterPressed: if (root.searching) root.activateEntry(root.navEntries[root.searchCursor])

                    Column {
                        id: navColumn
                        width: navFlick.width
                        spacing: 0
                        // one flat list (headers + pages); collapsing animates each row's height, no model reset
                        Repeater {
                            model: root.navEntries
                            delegate: Item {
                                id: se
                                required property var modelData
                                required property int index
                                readonly property var entry: se.modelData
                                readonly property bool isSection: se.entry.kind === "section"
                                readonly property bool open: se.isSection ? root.isExpanded(se.entry.section.id)
                                    : (!se.entry.sectionId || root.isExpanded(se.entry.sectionId))
                                readonly property bool holdsCurrent: se.isSection && se.entry.holds.includes(root.currentPage)
                                readonly property bool isRow: !se.isSection && (se.entry.row ?? "") !== ""
                                readonly property bool selected: root.searching && navFlick.activeFocus ? se.index === root.searchCursor
                                    : !se.isSection && !se.isRow && se.entry.index === root.currentPage
                                readonly property real fullHeight: se.isSection ? 42 : 40
                                onSelectedChanged: if (se.selected) revealTimer.restart()
                                Timer { id: revealTimer; interval: 260; onTriggered: navFlick.reveal(se) } // after a section expands
                                height: se.isSection || se.open ? se.fullHeight : 0
                                opacity: se.isSection || se.open ? 1 : 0
                                visible: height > 0.5
                                clip: true
                                Behavior on height {
                                    Anim { type: Anim.StandardSmall }
                                }
                                Behavior on opacity {
                                    Anim { type: Anim.DefaultEffects }
                                }

                                Rectangle {
                                    x: se.isSection ? 0 : (se.entry.depth > 0 ? 14 : 0)
                                    y: 1
                                    width: parent.width - x
                                    height: se.fullHeight - 2
                                    radius: Appearance.rounding.verysmall
                                    color: se.selected ? Appearance.colors.colSecondaryContainer
                                        : seMouse.pressed ? Appearance.colors.colLayer1Active
                                        : seMouse.containsMouse ? Appearance.colors.colLayer1Hover : "transparent"
                                    border.width: navFlick.activeFocus && se.selected ? 2 : 0
                                    border.color: Appearance.colors.colPrimary
                                    Behavior on color {
                                        CAnim { baseDuration: Appearance.animation.motion.fastEffects }
                                    }

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: Appearance.spacing.m
                                        anchors.rightMargin: se.isSection ? 10 : 12
                                        spacing: Appearance.spacing.m
                                        MaterialSymbol {
                                            text: se.isSection ? (se.entry.section.icon ?? "") : (se.entry.page.icon ?? "")
                                            rotation: se.isSection ? 0 : (se.entry.page.iconRotation ?? 0)
                                            iconSize: !se.isSection && se.entry.depth > 0 ? 18 : 20
                                            fill: se.selected ? 1 : 0
                                            color: se.selected ? Appearance.colors.colOnSecondaryContainer
                                                : se.holdsCurrent && !se.open ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer1
                                        }
                                        StyledText {
                                            Layout.fillWidth: true
                                            // a single setting: "Page › Row"
                                            text: se.isSection ? Translation.tr(se.entry.section.name ?? "")
                                                : se.isRow ? `${Translation.tr(se.entry.page.name ?? "")} › ${se.entry.row}` : Translation.tr(se.entry.page.name ?? "")
                                            elide: Text.ElideRight
                                            font.pixelSize: Appearance.font.pixelSize.small
                                            font.weight: se.selected || se.isSection ? Font.Medium : Font.Normal
                                            color: se.selected ? Appearance.colors.colOnSecondaryContainer
                                                : se.holdsCurrent && !se.open ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer1
                                        }
                                        MaterialSymbol {
                                            visible: se.isSection
                                            text: "expand_more"
                                            iconSize: 20
                                            color: Appearance.colors.colSubtext
                                            rotation: se.open ? 180 : 0
                                            Behavior on rotation {
                                                Anim { type: Anim.StandardSmall }
                                            }
                                        }
                                    }

                                    MouseArea {
                                        id: seMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (se.isSection) root.setExpanded(se.entry.section.id, !se.open);
                                            else if (se.isRow) root.activateEntry(se.entry);
                                            else root.currentPage = se.entry.index;
                                        }
                                    }
                                }
                                width: navColumn.width
                            }
                        }
                    }
                }

                StyledText {
                    Layout.fillWidth: true
                    Layout.leftMargin: Appearance.spacing.m
                    visible: root.searching && root.searchResults.length === 0
                    text: Translation.tr("No results")
                    font.pixelSize: Appearance.font.pixelSize.smallie
                    color: Appearance.colors.colSubtext
                }
            }

            Rectangle { // Content container
                Layout.fillWidth: true
                Layout.fillHeight: true
                color: Appearance.m3colors.m3surfaceContainerLow
                radius: Appearance.rounding.windowRounding - root.contentPadding
                clip: true

                // Two slots: the next page is built while the old one fades out, not after it. Then they swap.
                Item {
                    id: pages
                    anchors.fill: parent
                    readonly property Loader spare: root.pageLoader === slotA ? slotB : slotA
                    property bool faded: false // the old page is gone, the new one may come in
                    function urlOf(i) { return Qt.resolvedUrl(root.pages[i]?.component ?? ""); }
                    function change() {
                        const want = pages.urlOf(root.currentPage);
                        switchIn.stop();
                        pages.faded = false;
                        if (root.pageLoader.source == want) { // back to the page that was just leaving
                            switchOut.stop();
                            pages.spare.source = "";
                            switchIn.restart();
                            return;
                        }
                        switchOut.restart();
                        pages.spare.source = want;
                    }
                    function swap() {
                        const next = pages.spare;
                        if (!pages.faded || next.status === Loader.Loading || next.source != pages.urlOf(root.currentPage)) return;
                        const old = root.pageLoader;
                        next.anchors.topMargin = 8;
                        root.pageLoader = next;
                        old.opacity = 0;
                        old.source = "";
                        switchIn.restart();
                    }
                    Connections {
                        target: root
                        function onCurrentPageChanged() { pages.change(); }
                    }

                    PageSlot { // the first page is built with the window, so it never opens empty
                        id: slotA
                        current: root.pageLoader === slotA
                        onFinished: pages.swap()
                        active: Config.ready
                        property bool first: true
                        asynchronous: !first
                        Component.onCompleted: source = pages.urlOf(root.currentPage)
                        onLoaded: if (first) { first = false; if (root.pageLoader === slotA) opacity = 1; }
                    }
                    // later pages are built in small steps so the shell stays responsive
                    PageSlot { id: slotB; current: root.pageLoader === slotB; onFinished: pages.swap(); active: Config.ready; asynchronous: true }

                    SequentialAnimation {
                        id: switchOut
                        // M3 fade-through (out 90 ms, in 210 ms) on the motion tokens: the fades are
                        // effects (Reduce motion keeps them short and linear), the 8 px rise is movement.
                        Anim {
                            target: root.pageLoader
                            properties: "opacity"
                            to: 0
                            type: Anim.FastEffects
                            baseDuration: 90
                        }
                        ScriptAction { script: { pages.faded = true; pages.swap(); } }
                    }

                    ParallelAnimation {
                        id: switchIn
                        Anim {
                            target: root.pageLoader
                            properties: "opacity"
                            to: 1
                            type: Anim.DefaultEffects
                            baseDuration: 210
                        }
                        Anim {
                            target: root.pageLoader
                            properties: "anchors.topMargin"
                            to: 0
                            type: Anim.EmphasizedDecel
                            baseDuration: 210
                        }
                    }
                }

                Rectangle { // top fade where the page scrolls under the content edge
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.rightMargin: Appearance.spacing.m // keep the scrollbar crisp
                    height: 28
                    radius: parent.radius
                    opacity: (root.pageLoader?.item?.contentY ?? 0) > 2 ? 1 : 0
                    visible: opacity > 0
                    Behavior on opacity {
                        Anim { type: Anim.DefaultEffects }
                    }
                    gradient: Gradient {
                        GradientStop { position: 0; color: Appearance.m3colors.m3surfaceContainerLow }
                        GradientStop { position: 1; color: Qt.alpha(Appearance.m3colors.m3surfaceContainerLow, 0) }
                    }
                }
            }
        }
    }

}
