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
import Quickshell.Wayland
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.widgets.surface
import qs.modules.common.functions as CF
import qs.modules.settings.components
import qs.modules.settings.components.pages
import "../common/search/Rank.js" as Rank
import qs.modules.common.store
import qs.modules.common.act


Item {
    id: root
    property real contentPadding: 8
    // Too narrow for list and page side by side: the list folds away behind the button in the header and opens over the
    // page (libadwaita AdwOverlaySplitView, as in GNOME's apps)
    readonly property real sideWidth: Appearance.room(248)
    readonly property bool narrow: root.width > 0 && root.width < root.sideWidth + 3 * root.contentPadding + 640 + 2 * Appearance.spacing.m
    property bool sideOpen: false
    onNarrowChanged: root.sideOpen = false
    // Sidebar entries and groups (SettingsPages.qml)
    property var pages: SettingsPages.list
    property var sections: SettingsPages.sections
    property int currentPage

    // ---------------------------------------------------------------- sidebar model
    // Expanded groups, remembered in <state>/user/settings-sidebar.json
    property var expanded: ({ personal: true })
    readonly property bool searching: navSearch.text.trim().length > 0
    function clearSearch() { navSearch.text = ""; } // a new window starts with the list of pages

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
    readonly property var rankPages: !root.searching ? [] : root.pages.map(p => {
        const sec = root.sections.find(s => s.id === p.section);
        return { name: p.name, title: Translation.tr(p.name), section: sec?.name ?? "", hidden: p.hidden ?? false, words: (p.keywords ?? "").split(" ") };
    })
    readonly property var rankRows: !root.searching ? [] : root.settingsIndex.map(e => ({ page: e.page, group: e.group ?? "", label: e.label, title: Translation.tr(e.label),
        about: e.description ? Translation.tr(e.description) : "", words: e.keywords ?? [] }))
    // what the list shows, by key: a result that stays while typing keeps its row
    readonly property var resultByKey: {
        const out = {};
        if (root.searching) for (const e of root.navEntries) {
            let k = `${e.index}|${e.group}|${e.row}`;
            while (out[k]) k += "+";
            out[k] = e;
        }
        return out;
    }
    readonly property var noEntry: ({ kind: "page", index: -1, page: {}, sectionId: "", depth: 0, row: "", group: "" }) // a row on its way out
    property int resultsDrawn: 14 // as many as fit; the ones below follow when the typing rests
    Timer { id: drawRest; interval: 150; onTriggered: root.resultsDrawn = 40 }
    readonly property var searchResults: {
        const q = navSearch.text.trim();
        if (!q) return [];
        return Rank.settings(q, root.rankPages, root.rankRows).slice(0, 40).map(h => {
            const i = root.pages.findIndex(p => p.name === h.page);
            return { index: i, page: root.pages[i], row: h.row ? h.title : "", group: h.group ? Translation.tr(h.group) : "" };
        });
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
    function findGroup(item, title, depth) {
        if (!item || depth > 40 || !title) return null;
        if (item.headerSuffix !== undefined && item.title === title && item.visible) return item;
        for (const k of Array.from(item.children)) {
            const r = root.findGroup(k, title, depth + 1);
            if (r) return r;
        }
        return null;
    }
    Timer { // the page builds asynchronously: retry until the row exists (about 2 s after it is shown)
        id: rowFinder
        interval: 120
        repeat: true
        property real tries: 0
        property bool moving: false
        property var lastFlashed: null
        onRunningChanged: if (running) { tries = 0; moving = false; }
        onTriggered: {
            const page = root.pageLoader?.item;
            const filling = page?.filling?.() ?? false;
            if (filling || rowFinder.moving) { rowFinder.moving = filling; return; } // once more after the last group: its place is known then
            const shown = page && root.pageLoader.status === Loader.Ready && root.pageLoader.opacity > 0.5;
            const row = shown ? (root.findRow(page, root.pendingRow, 0, root.pendingGroup) ?? (rowFinder.tries > 8 ? root.findRow(page, root.pendingRow, 0) : null)) : null;
            if (shown && !row && rowFinder.tries > 2) page.reveal?.(root.pendingGroup);
            // not a row (Light, Dark), or hidden by another setting of its group: the group is the place to look
            const group = shown && !row && rowFinder.tries > 9 ? root.findGroup(page.contentItem, root.pendingGroup, 0) : null;
            if (group) {
                page.contentY = Math.max(0, Math.min(Math.max(0, page.contentHeight - page.height), group.mapToItem(page.contentItem, 0, 0).y - 48));
                root.pendingRow = "";
                rowFinder.stop();
                return;
            }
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
            rowFinder.tries += shown ? 1 : 0.1; // a page that is slow to load is waited for
            if (rowFinder.tries > 16) { root.pendingRow = ""; rowFinder.stop(); }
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
    onCurrentPageChanged: {
        rowFinder.stop(); // another page: a jump still waiting for the last one is over (jumpTo starts it after this)
        if (!root.searching) root.sideOpen = false;
        root.revealCurrent();
    }

    SafeFile {
        id: navState
        label: "list of open groups in Settings"
        history: false
        path: `${CF.FileUtils.trimFileProtocol(Directories.state)}/user/settings-sidebar.json`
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
    // as the compositor has it: Super+D, the snap layouts and a second maximized window change it, too
    readonly property var ownWindow: ToplevelManager.toplevels.values.find(t => t.appId === "org.quickshell" && t.title === root.Window.window?.title) ?? null
    readonly property bool maximized: root.ownWindow?.maximized ?? false
    function toggleMaximize() {
        Hyprland.dispatch(`hl.dsp.window.fullscreen({ mode = "maximized", action = "${root.maximized ? "unset" : "set"}" })`);
    }
    // Minimize = the NexusOS minimize (SUPER+CTRL+H, custom/minimize.lua): the window flies into its Dock icon.
    // The header button is a click in this window, so it is the active window (like toggleMaximize).
    function minimize() {
        Hyprland.dispatch(`function() if NXMIN then NXMIN.minimize() else hl.dispatch(hl.dsp.window.move({ workspace = "special:minimized", follow = false })) end end`);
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
            // Esc ends what is temporary: the search, then a subpage (libadwaita NavigationView). It never closes the window,
            // as in GNOME Settings and macOS System Settings; Ctrl+W and the shell's close key do.
            if (navSearch.text.length > 0) navSearch.text = "";
            else if (root.narrow && root.sideOpen) root.sideOpen = false;
            else root.goBack();
        }
    }
    Shortcut {
        sequences: [StandardKey.Close]
        enabled: !HyprSettings.modalOpen
        onActivated: root.closeRequested()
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
        onActivated: { root.sideOpen = root.narrow; navSearch.forceActiveFocus(); }
    }
    // Ctrl+PgUp / Ctrl+PgDown walk the sidebar order (GNOME Settings / browser tabs), not the raw page list, which
    // has hidden pages.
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
    // keyboard cursor over the search results (pages and single settings). It walks rows, not page indexes: one page
    // can appear in several rows.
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
            showLeading: root.narrow
            movesWindow: true // drag to move, double-click to maximize
            leading: HeaderIconButton {
                visible: root.narrow
                icon: "menu"
                tooltip: root.sideOpen ? Translation.tr("Hide the list") : Translation.tr("Show the list")
                onClicked: { root.sideOpen = !root.sideOpen; if (root.sideOpen) navSearch.forceActiveFocus(); }
            }
            onDoubleClicked: root.toggleMaximize()
            HeaderIconButton { // window controls: minimize, maximize, close (34 px slots, 8 px gap, as termbar / CSD)
                tabStop: false
                icon: "remove"
                tooltip: WindowKeys.name("minimize")
                shortcut: root.Window.active ? WindowKeys.keys("minimize") : ""
                onHoveredChanged: if (hovered) WindowKeys.refresh()
                onClicked: root.minimize()
            }
            HeaderIconButton {
                tabStop: false
                icon: root.maximized ? "close_fullscreen" : "open_in_full"
                tooltip: WindowKeys.name(root.maximized ? "restore" : "maximize")
                shortcut: root.Window.active ? WindowKeys.keys(root.maximized ? "restore" : "maximize") : ""
                onHoveredChanged: if (hovered) WindowKeys.refresh()
                onClicked: root.toggleMaximize()
            }
            HeaderIconButton {
                tabStop: false
                icon: "close"
                tooltip: WindowKeys.name("close")
                shortcut: root.Window.active ? WindowKeys.keys("close") : ""
                onHoveredChanged: if (hovered) WindowKeys.refresh()
                danger: true
                onClicked: root.closeRequested()
            }
        }

        RowLayout { // Sidebar + content pane
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: root.narrow ? 0 : root.contentPadding

            Item { // the list's place: none while it lies over the page
                Layout.fillHeight: true
                Layout.preferredWidth: root.narrow ? 0 : root.sideWidth
                Layout.minimumWidth: Layout.preferredWidth
                Layout.maximumWidth: Layout.preferredWidth
                z: 2
            MouseArea { // a click beside the open list closes it
                visible: root.narrow && root.sideOpen
                x: 0
                width: root.width
                height: parent.height
                hoverEnabled: true
                onClicked: root.sideOpen = false
                onWheel: wheel => wheel.accepted = true
                Rectangle { anchors.fill: parent; radius: Appearance.rounding.windowRounding - root.contentPadding; color: Appearance.colors.colScrim }
            }
            Rectangle {
                visible: root.narrow && root.sideOpen
                anchors { fill: sidebar; rightMargin: -root.contentPadding }
                color: Appearance.m3colors.m3background
            }
            ColumnLayout { // Sidebar
                id: sidebar
                visible: !root.narrow || root.sideOpen
                width: root.sideWidth
                height: parent.height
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
                        pcRunner.act(["bash", "-c", 'p=$("$HOME/.local/bin/nexus-pick-image" "Choose a profile picture" "$HOME/Pictures") || { [ $? = 127 ] && exit 127; exit 126; }; [ -f "$p" ] || exit 126; '
                            // as in UsersConfig.qml: AccountsService takes 1 MB at most
                            + 't=$(mktemp "$HOME/.face.XXXXXX") || exit 1; trap \'rm -f "$t"\' EXIT; magick "-[0]" -auto-orient -thumbnail "500x500^" -gravity center -extent 500x500 -depth 8 "png:$t" < "$p" || cp -f -- "$p" "$t" || exit 1; chmod 644 "$t"; '
                            + 'busctl call org.freedesktop.Accounts "/org/freedesktop/Accounts/User$(id -u)" org.freedesktop.Accounts.User SetIconFile s "$t" >/dev/null 2>&1; mv -f "$t" "$HOME/.face"'],
                            code => { // 126: nothing was chosen
                                if (code !== 0 && code !== 126) Act.say(Translation.tr("The picture couldn't be changed."), "");
                                pc.picking = false;
                                pc.refresh();
                            });
                    }
                    Component.onCompleted: pc.refresh()
                    // name, picture and device name can change in Users or Sharing: re-read them on every page change
                    Connections {
                        target: root
                        function onCurrentPageChanged() { pc.refresh(); }
                    }

                    KeyMouseArea {
                        id: pcMouse
                        stop: false // the search box is the first stop; the page Users in the list does the same
                        label: Translation.tr("Users")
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
                                    font.pixelSize: Appearance.font.pixelSize.gigantic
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
                            KeyMouseArea {
                                id: avatarMouse
                                stop: false // the search box is the first stop; the page Users in the list does the same
                                label: Translation.tr("Change picture")
                                ringRadius: width / 2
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
                    onTextChanged: { root.searchCursor = 0; root.resultsDrawn = 14; drawRest.restart(); }
                    onAccepted: {
                        const r = root.searchResults[0];
                        root.activateEntry(r);
                        if (r) root.sideOpen = false;
                    }
                }

                StyledText {
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    Layout.leftMargin: Appearance.spacing.m
                    visible: root.searching && root.searchResults.length === 0
                    text: Translation.tr("Nothing found. Try another word.")
                    font.pixelSize: Appearance.font.pixelSize.smallie
                    color: Appearance.colors.colSubtext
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

                    // edge fades when more items are above / below.
                    // parent: navFlick keeps them still while the content scrolls.
                    Rectangle {
                        parent: navFlick
                        anchors { left: parent.left; right: parent.right; top: parent.top }
                        height: 24
                        visible: Appearance.edgeFades && navFlick.contentY > 1
                        gradient: Gradient {
                            GradientStop { position: 0; color: Appearance.m3colors.m3background }
                            GradientStop { position: 1; color: Qt.alpha(Appearance.m3colors.m3background, 0) }
                        }
                    }
                    Rectangle {
                        parent: navFlick
                        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                        height: 24
                        visible: Appearance.edgeFades && navFlick.contentY + navFlick.height < navFlick.contentHeight - 1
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
                        // every page, like Ctrl+PgDown: landing on a page in a collapsed section expands it
                        // (revealCurrent)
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
                    function fold() {
                        const sec = root.sectionOf(root.currentPage);
                        if (sec) root.setExpanded(sec, false);
                    }
                    Keys.onLeftPressed: Translation.rightToLeft ? root.revealCurrent() : fold()
                    Keys.onRightPressed: Translation.rightToLeft ? fold() : root.revealCurrent()
                    Keys.onReturnPressed: if (root.searching) root.activateEntry(root.navEntries[root.searchCursor])
                    Keys.onEnterPressed: if (root.searching) root.activateEntry(root.navEntries[root.searchCursor])

                    Column {
                        id: navColumn
                        width: navFlick.width
                        spacing: 0
                        Column {
                            width: parent.width
                            visible: !root.searching // kept while searching: nothing to build again afterwards
                            Repeater {
                                model: root.navGroups
                                delegate: Column {
                                    id: navGroup
                                    required property var modelData
                                    readonly property var section: navGroup.modelData.section
                                    readonly property bool open: !navGroup.section || root.isExpanded(navGroup.section.id)
                                    width: navColumn.width
                                    Repeater {
                                        model: navGroup.section ? [{ kind: "section", section: navGroup.section, holds: navGroup.modelData.pages.map(e => e.index) }] : []
                                        delegate: navRow
                                    }
                                    Item { // the pages keep their height, the box over them opens and closes
                                        width: parent.width
                                        height: navGroup.open ? groupPages.implicitHeight : 0
                                        visible: height > 0.5
                                        clip: true
                                        Behavior on height { Anim { type: Anim.Standard } }
                                        Column {
                                            id: groupPages
                                            width: parent.width
                                            Repeater {
                                                model: navGroup.modelData.pages.map(e => ({ kind: "page", index: e.index, page: e.page,
                                                    sectionId: navGroup.section ? navGroup.section.id : "", depth: navGroup.section ? 1 : 0 }))
                                                delegate: navRow
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        Repeater {
                            model: ScriptModel { values: Object.keys(root.resultByKey).slice(0, root.resultsDrawn) }
                            delegate: navRow
                        }
                        Component {
                            id: navRow
                            Item {
                                id: se
                                required property var modelData
                                required property int index
                                readonly property bool isResult: typeof se.modelData === "string"
                                readonly property var entry: se.isResult ? (root.resultByKey[se.modelData] ?? root.noEntry) : se.modelData
                                readonly property bool isSection: se.entry.kind === "section"
                                readonly property bool open: se.isSection ? root.isExpanded(se.entry.section.id)
                                    : (!se.entry.sectionId || root.isExpanded(se.entry.sectionId))
                                readonly property bool holdsCurrent: se.isSection && se.entry.holds.includes(root.currentPage)
                                readonly property bool isRow: !se.isSection && (se.entry.row ?? "") !== ""
                                readonly property bool selected: se.isResult && navFlick.activeFocus ? se.index === root.searchCursor
                                    : !se.isSection && !se.isRow && se.entry.index === root.currentPage
                                readonly property bool target: se.selected && root.searching && navFlick.activeFocus // Return opens it
                                readonly property color ink: se.target ? Appearance.colors.colOnSelected : se.selected ? Appearance.colors.colOnCurrent : Appearance.colors.colOnLayer1
                                readonly property real fullHeight: se.isSection ? 42 : se.isRow ? 50 : 40
                                onSelectedChanged: if (se.selected) revealTimer.restart()
                                Timer { id: revealTimer; interval: 280; onTriggered: navFlick.reveal(se) } // after a section expands
                                height: se.fullHeight

                                Rectangle {
                                    readonly property int indent: !se.isSection && se.entry.depth > 0 ? 14 : 0
                                    x: Translation.rightToLeft ? 0 : indent
                                    y: 1
                                    width: parent.width - indent
                                    height: se.fullHeight - 2
                                    Accessible.role: Accessible.ListItem
                                    Accessible.name: se.isSection ? Translation.tr(se.entry.section.name ?? "") : se.isRow ? se.entry.row : Translation.tr(se.entry.page.name ?? "")
                                    Accessible.selected: se.selected
                                    Accessible.onPressAction: seMouse.clicked(null)
                                    radius: Appearance.rounding.verysmall
                                    color: se.target ? Appearance.colors.colSelected : se.selected ? Appearance.colors.colCurrent
                                        : seMouse.pressed ? Appearance.colors.colLayer1Active
                                        : seMouse.containsMouse ? Appearance.colors.colLayer1Hover : "transparent"
                                    Behavior on color {
                                        CAnim { baseDuration: Appearance.animation.motion.fastEffects }
                                    }
                                    Rectangle { // keyboard focus, inside the selected fill
                                        anchors.fill: parent
                                        anchors.margins: 2
                                        visible: navFlick.activeFocus && se.selected
                                        radius: Math.max(0, parent.radius - 2)
                                        color: "transparent"
                                        border.width: 2
                                        border.color: se.target ? Appearance.colors.colOnSelected : Appearance.colors.colOnCurrent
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
                                            color: se.selected && !se.target ? Appearance.colors.colCurrentIcon
                                                : se.holdsCurrent && !se.open ? Appearance.colors.colPrimary : se.ink
                                        }
                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            spacing: 0
                                            StyledText {
                                                Layout.fillWidth: true
                                                text: se.isSection ? Translation.tr(se.entry.section.name ?? "")
                                                    : se.isRow ? se.entry.row : Translation.tr(se.entry.page.name ?? "")
                                                elide: Text.ElideRight
                                                font.pixelSize: Appearance.font.pixelSize.small
                                                font.weight: se.selected || se.isSection ? Font.Medium : Font.Normal
                                                color: se.holdsCurrent && !se.open ? Appearance.colors.colPrimary : se.ink
                                            }
                                            StyledText { // where a single setting is: two of them can have the same name
                                                Layout.fillWidth: true
                                                visible: se.isRow
                                                text: se.isRow ? (se.entry.group && se.entry.group !== se.entry.row ? `${Translation.tr(se.entry.page.name ?? "")} › ${se.entry.group}` : Translation.tr(se.entry.page.name ?? "")) : ""
                                                elide: Text.ElideRight
                                                font.pixelSize: Appearance.font.pixelSize.smaller
                                                color: se.selected ? se.ink : Appearance.colors.colSubtext
                                            }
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
                                            if (!se.isSection) root.sideOpen = false;
                                        }
                                    }
                                }
                                width: navColumn.width
                            }
                        }
                    }
                }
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
                    // Not built yet when the old page is gone (or the window opens): its title stands there already. A page
                    // built in small steps gets about 5 ms of each frame, half a second for a long one; so once the title is
                    // drawn, and nothing else moves here, the rest is built in one go.
                    readonly property Loader coming: pages.spare.status === Loader.Loading ? pages.spare : root.pageLoader
                    readonly property bool waiting: pages.faded && pages.coming.status === Loader.Loading
                    property bool titled: false // the title stands in until the page is there completely
                    property int ticks: 0
                    onWaitingChanged: if (pages.waiting) { pages.titled = !(root.pages[root.currentPage]?.hidden ?? false); pages.ticks = 0; }
                    FrameAnimation { running: pages.waiting; onTriggered: if (++pages.ticks === 2) pages.coming.now = true } // the first comes before that frame
                    function done(slot) {
                        if (slot !== root.pageLoader) pages.swap();
                        else if (pages.faded && slot.source == pages.urlOf(root.currentPage)) switchIn.restart();
                    }
                    ColumnLayout {
                        id: standIn
                        readonly property string backTo: root.pages[root.currentPage]?.backTo ?? ""
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: Appearance.spacing.xs
                        width: pages.width > 0 ? Math.min(640, pages.width - 2 * Appearance.spacing.m) : 640 // as SettingsPage places it
                        y: Appearance.spacing.l + Appearance.spacing.s
                        visible: pages.titled
                        RowLayout { // the back link, as in SettingsPage
                            visible: standIn.backTo.length > 0
                            Layout.leftMargin: -4
                            Layout.bottomMargin: Appearance.spacing.xs
                            spacing: Appearance.spacing.xxs
                            MaterialSymbol { text: Translation.rightToLeft ? "chevron_right" : "chevron_left"; iconSize: 20; color: Appearance.colors.colSubtext }
                            StyledText {
                                text: Translation.tr(standIn.backTo)
                                font.pixelSize: Appearance.font.pixelSize.smallie
                                color: Appearance.colors.colSubtext
                            }
                        }
                        StyledText {
                            Layout.fillWidth: true
                            text: Translation.tr(root.pages[root.currentPage]?.name ?? "")
                            font.family: Appearance.font.family.title
                            font.pixelSize: Appearance.font.pixelSize.title
                            font.variableAxes: Appearance.font.variableAxes.title
                            color: Appearance.colors.colOnLayer0
                        }
                    }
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
                        pages.spare.now = false;
                        pages.spare.source = want;
                    }
                    function swap() {
                        const next = pages.spare;
                        if (!pages.faded || next.status === Loader.Loading || next.source != pages.urlOf(root.currentPage)) return;
                        const old = root.pageLoader;
                        next.anchors.topMargin = pages.titled ? 0 : 8; // the title stands there already
                        root.pageLoader = next;
                        old.opacity = 0;
                        old.source = "";
                        switchIn.restart();
                    }
                    Connections {
                        target: root
                        function onCurrentPageChanged() { pages.change(); }
                    }

                    PageSlot { // the first page: the window comes with its sidebar and the title, the page right after
                        id: slotA
                        current: root.pageLoader === slotA
                        onFinished: pages.done(slotA)
                        active: Config.ready
                        Component.onCompleted: { pages.faded = true; source = pages.urlOf(root.currentPage); }
                    }
                    PageSlot { id: slotB; current: root.pageLoader === slotB; onFinished: pages.done(slotB); active: Config.ready }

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
                        onFinished: pages.titled = false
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
                    opacity: Appearance.edgeFades && (root.pageLoader?.item?.contentY ?? 0) > 2 ? 1 : 0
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
