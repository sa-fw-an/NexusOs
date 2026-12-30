.pragma library
// What the network facts mean, in one place and without side effects: services/Network.qml collects the facts,
// everything on screen uses the answer. Order of the questions after GNOME Shell (js/ui/status/network.js), the
// "limited must hold for a moment" rule after Omarchy (shell/plugins/panels/network/Model.js, MIT).
//
// facts: { known, managed, wifiEnabled, wifiDevice, wifi: "connected" | "connecting" | "disconnected" | "unknown",
//          wired: "connected" | "connecting" | "disconnected" | "unknown", hotspot, wifiName, wiredName,
//          strength (0..100, -1 = unknown), wifiFirst (the default route uses Wi-Fi), internet: "full" | "portal" | "limited" | "unknown" }

function signalIcon(strength) {
    return strength < 0 ? "wifi" // connected, strength not known yet
        : strength > 80 ? "signal_wifi_4_bar" : strength > 67 ? "network_wifi" : strength > 50 ? "network_wifi_3_bar"
        : strength > 33 ? "network_wifi_2_bar" : strength > 17 ? "network_wifi_1_bar" : "signal_wifi_0_bar";
}

function decide(f) {
    const offline = f.internet === "portal" || f.internet === "limited";
    const wired = f.known && f.wired === "connected" && !(f.wifi === "connected" && f.wifiFirst);
    const wifi = !f.known ? "unknown"
        : f.wifi === "connected" ? (f.hotspot ? "hotspot" : offline && !wired ? f.internet : "connected")
        : f.wifi === "connecting" ? "connecting"
        : !f.wifiDevice || (f.managed && !f.wifiEnabled) ? "disabled"
        : f.managed && f.wifi === "disconnected" ? "disconnected" : "unknown";
    const icon = !f.known ? "signal_wifi_statusbar_null"
        : wired ? (offline ? "public_off" : "lan")
        : wifi === "connecting" || f.wired === "connecting" ? "signal_wifi_statusbar_not_connected"
        : ({ hotspot: "wifi_tethering", connected: signalIcon(f.strength), portal: "signal_wifi_bad", limited: "signal_wifi_bad",
             disconnected: "wifi_find", disabled: f.wifiDevice ? "signal_wifi_off" : "public_off" })[wifi] ?? "signal_wifi_statusbar_null";
    return { ethernet: wired, wifiStatus: wifi, icon: icon, name: !f.known ? "" : wired ? f.wiredName : f.wifi === "connected" ? f.wifiName : "" };
}

// A tunnel is not what carries the connection
function isTunnel(name) { return /^(lo|tun|tap|wg|tailscale|zt|nordlynx|proton|veth)/.test(name); }
// /proc/net/route: the interface of the IPv4 default route with the lowest metric, "" = none; dead(name): it has no link
function routeDevice(text, dead) {
    let best = "", metric = Infinity;
    for (const line of `${text ?? ""}`.split("\n").slice(1)) {
        const p = line.trim().split(/\s+/);
        if (p.length < 8 || p[1] !== "00000000" || p[7] !== "00000000" || !(parseInt(p[3], 16) & 1) || isTunnel(p[0])) continue;
        if (Number(p[6]) < metric && !(dead && dead(p[0]))) { metric = Number(p[6]); best = p[0]; }
    }
    return best;
}
// /proc/net/ipv6_route: the same for IPv6 (fields: destination, length, ..., metric, ref, use, flags, interface)
function routeDevice6(text, dead) {
    let best = "", metric = Infinity;
    for (const line of `${text ?? ""}`.split("\n")) {
        const p = line.trim().split(/\s+/);
        if (p.length < 10 || p[1] !== "00" || isTunnel(p[9]) || !/^0+$/.test(p[0]) || (parseInt(p[8], 16) & 0x0200)) continue; // RTF_REJECT
        const m = parseInt(p[5], 16);
        if (m < metric && !(dead && dead(p[9]))) { metric = m; best = p[9]; }
    }
    return best;
}
// /proc/net/wireless: strength 0..100 of one interface, -1 = unknown. dBm to percent as NetworkManager does it for the
// connected network (nm-wifi-utils-nl80211.c: -20 dBm = 100, -90 dBm = 30), so both sources say the same
function wirelessStrength(text, device) {
    for (const line of `${text ?? ""}`.split("\n")) {
        const m = line.match(/^\s*([^\s:]+):\s+\S+\s+(-?\d+)\.?\s+(-?\d+)/);
        if (!m || m[1] !== device) continue;
        const dbm = Number(m[3]);
        if (dbm >= 0) return -1;
        return 120 + Math.max(-90, Math.min(-20, dbm));
    }
    return -1;
}
// the interfaces listed there: Wi-Fi interfaces that are up
function wirelessDevices(text) {
    return `${text ?? ""}`.split("\n").map(l => (l.match(/^\s*([^\s:]+):/) ?? [])[1]).filter(d => !!d);
}

// the fields of one line of `nmcli -t` / `-g`: ":" and "\" inside a field have a "\" before them
function splitLine(l) { return l.replace(/\\(.)/g, (m, c) => c === ":" ? "\u0001" : c).split(":").map(x => x.replace(/\u0001/g, ":")); }

// One answer of `nmcli -t -f RUNNING,CONNECTIVITY,WIFI g; nmcli -t -f DEVICE,TYPE,STATE,CONNECTION d`, for a shell that
// started before NetworkManager. null = NetworkManager does not answer.
function parseNmcli(text) {
    const lines = `${text ?? ""}`.split("\n").filter(l => l !== "").map(splitLine);
    const g = lines.shift();
    if (!g || g[0] !== "running") return null;
    const state = s => /^connected/.test(s) ? "connected" : /^(connecting|deactivating)/.test(s) ? "connecting" : s === "disconnected" ? "disconnected" : "unknown";
    const rank = { connected: 0, connecting: 1, disconnected: 2, unknown: 3 };
    const best = type => lines.filter(l => l[1] === type).map(l => ({ device: l[0], state: state(l[2] ?? ""), name: l[3] ?? "" }))
        .sort((a, b) => rank[a.state] - rank[b.state])[0] ?? null;
    return { internet: ["full", "portal", "limited"].includes(g[1]) ? g[1] : g[1] === "none" ? "limited" : "unknown",
        wifiEnabled: g[2] === "enabled", wifi: best("wifi"), wired: best("ethernet") };
}
