pragma Singleton
import QtQuick
import Quickshell

// Human names for outputs, shared by Settings > Displays and every other page that lists screens, so no
// surface shows a connector name like "eDP-1" (GNOME uses the display's product name).
// `m` is a hyprctl monitors -j entry (name, make, model, description).
Singleton {
    function isInternal(name) { return /^(eDP|LVDS|DSI)/.test(name ?? ""); }
    function isVirtual(name) { return /^RDP-\d+$/.test(name ?? ""); }
    function name(m) {
        if (!m) return "";
        if (isInternal(m.name)) return "Built-in display";
        if (isVirtual(m.name)) return "Virtual (Remote Desktop)";
        const s = `${m.make ?? ""} ${m.model ?? ""}`.trim();
        return s.length > 0 && s !== "Unknown" ? s : (m.description || m.name);
    }
}
