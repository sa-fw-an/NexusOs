// NexusOS Settings hosted inside the nexus shell: no process start or QML recompile per launch.
// Closing hides the window; it is destroyed after `keepAliveMs` hidden (idle RAM goes back down). Reopening a
// hidden window is instant; recreating it costs a new window/GL surface but no QML compile (types stay cached).
//   qs -c nexus ipc call settings open <page>   ("" = keep the current page)
//   qs -c nexus ipc call settings toggle | close
// scripts/settings/open.sh wraps this and falls back to `qs -p settings.qml` when nexus isn't running.
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs
import qs.services
import qs.modules.common

Scope {
    id: root
    Component.onCompleted: SettingsPages.inShell = true // pages may use shell services directly

    readonly property bool isOpen: loader.item?.visible ?? false
    property int keepAliveMs: 60000
    readonly property var app: loader.item?.app ?? null
    property string startPage: ""
    // While the screen is off Hyprland never gives a shown window's buffers back. Showing the same hidden window
    // again and again uses them all up (about 6 times); the render thread then waits for one and the whole shell
    // freezes until the screen wakes. A show with almost no frames was probably not on a lit screen: after 2 of
    // those in a row the window is destroyed on close, so the next open starts with new buffers.
    // (The screen state from IPC is not used: it can be a minute old.)
    property int unseenShows: 0

    function open(page: string): void {
        unloadTimer.stop();
        GlobalStates.settingsShown();
        if (loader.item) {
            if (page) loader.item.app.showPage(page);
            if (loader.item.visible) root.focusWindow();
            else loader.item.visible = true;
            return;
        }
        root.startPage = page ?? "";
        loader.active = true;
    }
    function close(): void {
        if (!loader.item) return;
        if (loader.item.visible) root.unseenShows = loader.item.frames < 10 ? root.unseenShows + 1 : 0;
        loader.item.visible = false;
        unloadTimer.restart();
    }
    function toggle(): void {
        if (loader.item?.visible && loader.item.app.Window.active) root.close();
        else root.open("");
    }
    function focusWindow(): void {
        Hyprland.dispatch(`hl.dsp.focus({ window = "title:^(${root.windowTitle})$" })`);
        Hyprland.dispatch("hl.dsp.window.bring_to_top()"); // focused = on top (same as Dock / Mission)
    }
    readonly property string windowTitle: "Settings"

    Connections {
        target: GlobalStates
        function onSettingsRequested(page) {
            root.open(page);
        }
    }

    // Compile the Settings UI (and the pages) in the background some time after shell start, so even the first
    // open only instantiates. Components are kept so the compiled types stay in the engine's cache.
    // 0 = off, 1 = window + first page (~+2 MB idle, first open ~120 ms sooner), 2 = window + all pages (~+12 MB)
    property int warmUp: 1
    property list<Component> warmComponents
    Timer {
        running: root.warmUp > 0
        interval: 15000
        onTriggered: {
            const pages = SettingsPages.list.map(p => p.component);
            const files = ["SettingsApp.qml"].concat(root.warmUp > 1 ? pages : pages.slice(0, 1));
            root.warmComponents = files.map(f => Qt.createComponent(f, Component.Asynchronous));
        }
    }

    // while the window is open: compile the other pages one by one, so the first visit to each only builds it
    Timer {
        id: compileAhead
        property int next: 0
        running: root.isOpen && next < SettingsPages.list.length
        interval: 300
        repeat: true
        onTriggered: root.openComponents = root.openComponents.concat([Qt.createComponent(SettingsPages.list[next++].component, Component.Asynchronous)])
    }
    property var openComponents: []

    Timer {
        id: unloadTimer
        interval: root.unseenShows >= 2 ? 1 : root.keepAliveMs
        onTriggered: {
            loader.active = false;
            root.openComponents = [];
            compileAhead.next = 0;
            root.unseenShows = 0;
            Qt.callLater(() => gc());
        }
    }

    LazyLoader {
        id: loader
        active: false

        component: FloatingWindow {
            id: win
            // RTL languages mirror the layout (omarchy recoverykey/Panel.qml pattern)
            Binding { target: win.contentItem; property: "LayoutMirroring.enabled"; value: Translation.rightToLeft }
            Binding { target: win.contentItem; property: "LayoutMirroring.childrenInherit"; value: true }
            readonly property alias app: settingsApp
            title: root.windowTitle
            // GNOME Settings: default size clamped to the work area: at most 1100 x 750, and at most
            // 80 % x 85 % of the focused screen in logical pixels (1536 x 960 at scale 1.25 cut the nav off)
            readonly property var mon: Hyprland.focusedMonitor
            readonly property real logicalW: mon ? mon.width / (mon.scale || 1) : 1920
            readonly property real logicalH: mon ? mon.height / (mon.scale || 1) : 1080
            implicitWidth: Math.round(Math.min(1100, win.logicalW * 0.8))
            implicitHeight: Math.round(Math.min(750, win.logicalH * 0.85))
            minimumSize: Qt.size(Math.min(520, win.implicitWidth), Math.min(500, win.implicitHeight))
            color: Appearance.m3colors.m3background
            visible: true
            property int frames: 0 // drawn since the last show
            Connections {
                target: settingsApp.Window.window
                function onFrameSwapped() { win.frames++; }
            }
            // Closed from the title bar / compositor
            onVisibleChanged: if (visible) frames = 0; else { settingsApp.clearSearch(); root.close(); }

            SettingsApp {
                id: settingsApp
                anchors.fill: parent
                initialPage: root.startPage
                onCloseRequested: root.close()
            }
        }
    }

    Binding { target: SettingsHost; property: "app"; value: root.app }
    Connections { target: SettingsHost; function onPageAsked(name) { root.open(name); } }
    SettingsCalls {
        function open(page: string): void {
            root.open(page);
        }
        function toggle(): void {
            root.toggle();
        }
        function close(): void {
            root.close();
        }
        function isOpen(): bool {
            return root.isOpen;
        }
        // Same as the standalone app: switch page (opens Settings if needed)
        function page(name: string): string {
            root.open("");
            return root.app.showPage(name) ? "ok" : "unknown page";
        }
        // Opens a page at one setting, scrolls to it and marks it for a moment; names as in settings_search_index.json
        // (Spotlight's settings results). An empty group matches any.
        function row(page: string, group: string, label: string): string {
            root.open(page);
            return root.app.showRow(page, group, label);
        }
    }
}
