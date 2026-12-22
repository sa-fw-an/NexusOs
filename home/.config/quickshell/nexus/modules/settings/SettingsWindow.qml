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

    function open(page: string): void {
        unloadTimer.stop();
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

    Timer {
        id: unloadTimer
        interval: root.keepAliveMs
        onTriggered: {
            loader.active = false;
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
            // (GNOME Settings: default size clamped to the work area): at most 1100 x 750, and at most
            // 80 % x 85 % of the focused screen in logical pixels (1536 x 960 at scale 1.25 cut the nav off)
            readonly property var mon: Hyprland.focusedMonitor
            readonly property real logicalW: mon ? mon.width / (mon.scale || 1) : 1920
            readonly property real logicalH: mon ? mon.height / (mon.scale || 1) : 1080
            implicitWidth: Math.round(Math.min(1100, win.logicalW * 0.8))
            implicitHeight: Math.round(Math.min(750, win.logicalH * 0.85))
            minimumSize: Qt.size(Math.min(750, win.implicitWidth), Math.min(500, win.implicitHeight))
            color: Appearance.m3colors.m3background
            visible: true
            // Closed from the title bar / compositor
            onVisibleChanged: if (!visible) root.close()

            SettingsApp {
                id: settingsApp
                anchors.fill: parent
                initialPage: root.startPage
                onCloseRequested: root.close()
            }
        }
    }

    // Shell option at a dotted path of Config.options; only keys that already exist (no typos written to config.json)
    function configParent(key) {
        const ks = String(key ?? "").split(".");
        let o = Config.options;
        for (let i = 0; i < ks.length - 1; i++) {
            o = o?.[ks[i]];
            if (o === undefined || o === null || typeof o !== "object") return null;
        }
        const leaf = ks[ks.length - 1];
        return leaf && o && o[leaf] !== undefined && (typeof o[leaf] !== "object" || Array.isArray(o[leaf])) ? { obj: o, leaf: leaf } : null;
    }
    function setConfig(key, v) {
        const r = root.configParent(key);
        if (!r) {
            console.warn(`[Settings] IPC setOption: no shell option "${key}"`);
            return "unknown key";
        }
        r.obj[r.leaf] = v;
        return "ok (config)";
    }
    // C03 (as HyprlandData.ingest): a malformed IPC argument logs one warning instead of throwing out of the handler
    function ipcJson(text) {
        try {
            return { ok: true, v: JSON.parse(text) };
        } catch (e) {
            console.warn("[Settings] IPC: not valid JSON:", String(text).slice(0, 80));
            return { ok: false, v: undefined };
        }
    }
    IpcHandler {
        target: "settings"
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
        // Scriptable access to the settings backends (values are JSON). Hyprland keys ("input.follow_mouse") go to
        // HyprSettings; every other key is a shell option in config.json ("notifications.schedule.enable") and is set
        // on Config.options, the same object the Settings rows write (these were rejected and lost).
        function setOption(key: string, value: string): string {
            const p = root.ipcJson(value);
            if (!p.ok) return "bad JSON";
            if (HyprSettings.isHyprKey(key)) {
                HyprSettings.set(key, p.v);
                return "ok (hyprland)";
            }
            return root.setConfig(key, p.v);
        }
        function getOption(key: string): string {
            if (HyprSettings.isHyprKey(key)) return JSON.stringify(HyprSettings.value(key, null));
            const r = root.configParent(key);
            return r ? JSON.stringify(r.obj[r.leaf]) : "unknown key";
        }
        function setTouchpad(key: string, value: string): void {
            const p = root.ipcJson(value); if (p.ok) HyprSettings.setTouchpad(key, p.v);
        }
        function setGestures(value: string): void {
            const p = root.ipcJson(value); if (p.ok) HyprSettings.setGestures(p.v);
        }
        function setShortcuts(value: string): void {
            const p = root.ipcJson(value); if (!p.ok) return;
            const v = p.v;
            HyprSettings.setBindOverrides(Array.isArray(v) ? v : (v === null ? [] : (v.list ?? [v])));
        }
        function changeShortcut(query: string): void {
            root.open("Shortcuts");
            HyprSettings.requestShortcutChange(query);
        }
        function state(): string {
            return JSON.stringify(HyprSettings.state);
        }
        // Calls a function of the current page with a JSON argument (used for automated tests)
        function pageCall(fn: string, arg: string): string {
            const item = root.app?.pageItem;
            if (!item || typeof item[fn] !== "function") return "no such function";
            const p = arg.length ? root.ipcJson(arg) : { ok: true, v: undefined };
            if (!p.ok) return "bad JSON";
            const r = item[fn](p.v);
            return JSON.stringify(r ?? null);
        }
        function backendCall(fn: string, args: string): string {
            if (typeof HyprSettings[fn] !== "function") return "no such function";
            const p = root.ipcJson(args); if (!p.ok) return "bad JSON";
            const a = p.v;
            return JSON.stringify(HyprSettings[fn](...(Array.isArray(a) ? a : (a.list ?? [a]))) ?? null);
        }
        function scroll(y: int): void {
            const item = root.app?.pageItem;
            if (item && item.contentY !== undefined)
                item.contentY = Math.max(0, Math.min(y, item.contentHeight - item.height));
        }
    }
}
