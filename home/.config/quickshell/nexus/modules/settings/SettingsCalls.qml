import Quickshell.Io
import qs.services

// What `qs ipc call settings ...` can ask, for Settings in the shell (SettingsWindow.qml) and as a program of its own (settings.qml).
// Only functions belong here: everything in a handler can be called from outside. What they need is in SettingsHost.qml.
IpcHandler {
    target: "settings"

    // Scriptable access to the settings backends (values are JSON). Hyprland keys ("input.follow_mouse") go to
    // HyprSettings; every other key is a shell option in config.json ("notifications.schedule.enable") and is set
    // on Config.options, the same object the Settings rows write.
    function setOption(key: string, value: string): string {
        const p = SettingsHost.ipcJson(value);
        if (!p.ok) return "bad JSON";
        if (HyprSettings.isHyprKey(key)) {
            HyprSettings.set(key, p.v);
            return "ok (hyprland)";
        }
        return SettingsHost.setConfig(key, p.v);
    }
    function getOption(key: string): string {
        if (HyprSettings.isHyprKey(key)) return JSON.stringify(HyprSettings.value(key, null));
        const r = SettingsHost.configParent(key);
        return r ? JSON.stringify(r.obj[r.leaf]) : "unknown key";
    }
    function setTouchpad(key: string, value: string): void {
        const p = SettingsHost.ipcJson(value); if (p.ok) HyprSettings.setTouchpad(key, p.v);
    }
    function setGestures(value: string): void {
        const p = SettingsHost.ipcJson(value); if (p.ok) HyprSettings.setGestures(p.v);
    }
    function setShortcuts(value: string): void {
        const p = SettingsHost.ipcJson(value); if (!p.ok) return;
        const v = p.v;
        HyprSettings.setBindOverrides(Array.isArray(v) ? v : (v === null ? [] : (v.list ?? [v])));
    }
    function changeShortcut(query: string): void {
        SettingsHost.pageAsked("Shortcuts");
        HyprSettings.requestShortcutChange(query);
    }
    function state(): string {
        return JSON.stringify(HyprSettings.state);
    }
    // Calls a function of the current page with a JSON argument (used for automated tests)
    function pageCall(fn: string, arg: string): string {
        const item = SettingsHost.app?.pageItem;
        if (!item || typeof item[fn] !== "function") return "no such function";
        const p = arg.length ? SettingsHost.ipcJson(arg) : { ok: true, v: undefined };
        if (!p.ok) return "bad JSON";
        const r = item[fn](p.v);
        return JSON.stringify(r ?? null);
    }
    function backendCall(fn: string, args: string): string {
        if (typeof HyprSettings[fn] !== "function") return "no such function";
        const p = SettingsHost.ipcJson(args); if (!p.ok) return "bad JSON";
        const a = p.v;
        return JSON.stringify(HyprSettings[fn](...(Array.isArray(a) ? a : (a.list ?? [a]))) ?? null);
    }
    function scroll(y: int): void {
        const item = SettingsHost.app?.pageItem;
        if (item && item.contentY !== undefined)
            item.contentY = Math.max(0, Math.min(y, item.contentHeight - item.height));
    }
}
