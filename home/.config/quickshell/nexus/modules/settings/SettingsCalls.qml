import QtQuick
import Quickshell.Io
import qs.services
import qs.modules.common

// What `qs ipc call settings ...` can ask, for Settings in the shell (SettingsWindow.qml) and as a program of its own (settings.qml)
IpcHandler {
    id: calls
    target: "settings"
    property var app: null // the open SettingsApp
    property var showShortcuts: () => calls.app?.showPage("Shortcuts")

    // not in the handler itself: everything in it can be called from outside
    readonly property QtObject inner: QtObject {
        id: has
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
            const r = has.configParent(key);
            if (!r) {
                console.warn(`[Settings] IPC setOption: no shell option "${key}"`);
                return "unknown key";
            }
            r.obj[r.leaf] = v;
            return "ok (config)";
        }
        // as HyprlandData.ingest: a malformed IPC argument logs one warning instead of throwing out of the handler
        function ipcJson(text) {
            try {
                return { ok: true, v: JSON.parse(text) };
            } catch (e) {
                console.warn("[Settings] IPC: not valid JSON:", String(text).slice(0, 80));
                return { ok: false, v: undefined };
            }
        }
    }

    // Scriptable access to the settings backends (values are JSON). Hyprland keys ("input.follow_mouse") go to
    // HyprSettings; every other key is a shell option in config.json ("notifications.schedule.enable") and is set
    // on Config.options, the same object the Settings rows write.
    function setOption(key: string, value: string): string {
        const p = has.ipcJson(value);
        if (!p.ok) return "bad JSON";
        if (HyprSettings.isHyprKey(key)) {
            HyprSettings.set(key, p.v);
            return "ok (hyprland)";
        }
        return has.setConfig(key, p.v);
    }
    function getOption(key: string): string {
        if (HyprSettings.isHyprKey(key)) return JSON.stringify(HyprSettings.value(key, null));
        const r = has.configParent(key);
        return r ? JSON.stringify(r.obj[r.leaf]) : "unknown key";
    }
    function setTouchpad(key: string, value: string): void {
        const p = has.ipcJson(value); if (p.ok) HyprSettings.setTouchpad(key, p.v);
    }
    function setGestures(value: string): void {
        const p = has.ipcJson(value); if (p.ok) HyprSettings.setGestures(p.v);
    }
    function setShortcuts(value: string): void {
        const p = has.ipcJson(value); if (!p.ok) return;
        const v = p.v;
        HyprSettings.setBindOverrides(Array.isArray(v) ? v : (v === null ? [] : (v.list ?? [v])));
    }
    function changeShortcut(query: string): void {
        calls.showShortcuts();
        HyprSettings.requestShortcutChange(query);
    }
    function state(): string {
        return JSON.stringify(HyprSettings.state);
    }
    // Calls a function of the current page with a JSON argument (used for automated tests)
    function pageCall(fn: string, arg: string): string {
        const item = calls.app?.pageItem;
        if (!item || typeof item[fn] !== "function") return "no such function";
        const p = arg.length ? has.ipcJson(arg) : { ok: true, v: undefined };
        if (!p.ok) return "bad JSON";
        const r = item[fn](p.v);
        return JSON.stringify(r ?? null);
    }
    function backendCall(fn: string, args: string): string {
        if (typeof HyprSettings[fn] !== "function") return "no such function";
        const p = has.ipcJson(args); if (!p.ok) return "bad JSON";
        const a = p.v;
        return JSON.stringify(HyprSettings[fn](...(Array.isArray(a) ? a : (a.list ?? [a]))) ?? null);
    }
    function scroll(y: int): void {
        const item = calls.app?.pageItem;
        if (item && item.contentY !== undefined)
            item.contentY = Math.max(0, Math.min(y, item.contentHeight - item.height));
    }
}
