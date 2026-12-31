pragma Singleton

import QtQuick
import Quickshell
import qs.modules.common

// The Settings that runs here, in the shell or as a program of its own, for SettingsCalls.qml
Singleton {
    id: root
    property var app: null            // the open SettingsApp
    signal pageAsked(string name)     // the window opens it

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
