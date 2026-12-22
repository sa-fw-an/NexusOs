//@ pragma UseQApplication
//@ pragma Env QS_NO_RELOAD_POPUP=1
//@ pragma Env QT_QUICK_CONTROLS_STYLE=Basic
//@ pragma Env QT_QUICK_FLICKABLE_WHEEL_DECELERATION=10000

// Adjust this to make the app smaller or larger
//@ pragma Env QT_SCALE_FACTOR=1

import QtQuick
import QtQuick.Controls
import QtQuick.Window
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.settings

// Standalone fallback: `qs -p settings.qml` (NEXUS_SETTINGS_PAGE=<page> to pick the first page).
// Normally Settings runs inside the nexus shell (modules/settings/SettingsWindow.qml) via scripts/settings/open.sh.
ApplicationWindow {
    id: root
    visible: true
    onClosing: Qt.quit()
    title: "Settings"
    minimumWidth: 750
    minimumHeight: 500
    // clamp the default size to the work area (logical pixels)
    width: Math.round(Math.min(1100, Screen.desktopAvailableWidth * 0.8))
    height: Math.round(Math.min(750, Screen.desktopAvailableHeight * 0.85))
    color: Appearance.m3colors.m3background

    Component.onCompleted: {
        MaterialThemeLoader.reapplyTheme()
        Config.readWriteDelay = 0 // Settings app always only sets one var at a time so delay isn't needed
    }

    SettingsApp {
        id: app
        anchors.fill: parent
        initialPage: Quickshell.env("NEXUS_SETTINGS_PAGE") ?? ""
        onCloseRequested: root.close()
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
    // `qs -p ~/.config/quickshell/nexus/settings.qml ipc call settings page Keyboard`
    IpcHandler {
        target: "settings"
        function page(name: string): string {
            return app.showPage(name) ? "ok" : "unknown page";
        }
        function close(): void {
            root.close();
        }
        // Scriptable access to the settings backends (values are JSON): Hyprland keys go to HyprSettings, every
        // other existing key is a shell option in config.json (same as SettingsWindow.qml)
        function setOption(key: string, value: string): string {
            const p = root.ipcJson(value);
            if (!p.ok) return "bad JSON";
            if (HyprSettings.isHyprKey(key)) {
                HyprSettings.set(key, p.v);
                return "ok (hyprland)";
            }
            const ks = key.split(".");
            let o = Config.options;
            for (let i = 0; i < ks.length - 1; i++) {
                o = o?.[ks[i]];
                if (o === undefined || o === null || typeof o !== "object") return "unknown key";
            }
            const leaf = ks[ks.length - 1];
            if (!o || o[leaf] === undefined || (typeof o[leaf] === "object" && !Array.isArray(o[leaf]))) return "unknown key";
            o[leaf] = p.v;
            return "ok (config)";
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
        // Opens the key-capture dialog for the first shortcut matching `query` (Shortcuts page)
        function changeShortcut(query: string): void {
            app.showPage("Shortcuts");
            HyprSettings.requestShortcutChange(query);
        }
        function state(): string {
            return JSON.stringify(HyprSettings.state);
        }
        // Calls a function of the current page with a JSON argument (used for automated tests)
        function pageCall(fn: string, arg: string): string {
            const item = app.pageItem;
            if (!item || typeof item[fn] !== "function") return "no such function";
            const p = arg.length ? root.ipcJson(arg) : { ok: true, v: undefined };
            if (!p.ok) return "bad JSON";
            const r = item[fn](p.v);
            return JSON.stringify(r ?? null);
        }
        // Calls a backend function with a JSON array of arguments (used for automated tests)
        function backendCall(fn: string, args: string): string {
            if (typeof HyprSettings[fn] !== "function") return "no such function";
            const p = root.ipcJson(args); if (!p.ok) return "bad JSON";
            const a = p.v;
            return JSON.stringify(HyprSettings[fn](...(Array.isArray(a) ? a : (a.list ?? [a]))) ?? null);
        }
        function scroll(y: int): void {
            if (app.pageItem && app.pageItem.contentY !== undefined)
                app.pageItem.contentY = Math.max(0, Math.min(y, app.pageItem.contentHeight - app.pageItem.height));
        }
    }

}
