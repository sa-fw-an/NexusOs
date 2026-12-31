pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import qs.services.core
import qs.services.server
import Quickshell.Hyprland

/**
 * Shared data for the "Server status" and "Network" desktop widgets.
 * One instance for all screens. Polls only while at least one widget is
 * actually on screen (widgets register via serverUsers / netUsers).
 *  - server: services/server/ServerState.qml (shared, in-process; units + disk every 60 s)
 *  - net speeds: /proc/net/dev read in-process (no fork), every 2 s
 *  - net info: scripts/desktop-widgets/poll.sh net, every 10 s; internet check (curl) every 60 s
 * CPU / RAM come from ResourceUsage, battery and Wi-Fi from Battery / Network services.
 */
Singleton {
    id: root

    readonly property string script: Quickshell.shellPath("scripts/desktop-widgets/poll.sh")

    // Registration (ref counts) from widgets that are visible on some screen
    property int serverUsers: 0
    property int netUsers: 0
    readonly property bool serverActive: serverUsers > 0
    readonly property bool netActive: netUsers > 0
    function addUser(kind, delta) {
        if (kind === "server") serverUsers = Math.max(0, serverUsers + delta);
        else if (kind === "net") netUsers = Math.max(0, netUsers + delta);
        else if (kind === "resources") ResourceUsage.refCount = Math.max(0, ResourceUsage.refCount + delta);
    }

    // Placed (non-preview) widget instances, live or paused.
    property int widgetCount: 0
    // DPMS from Quickshell's native monitor objects (lastIpcObject.dpmsStatus), which HyprlandData
    // refreshes every 15 s over Hyprland's socket (no process). `awakeGen` bumps whenever a monitor's state changes,
    // widgets re-check on it.
    property int awakeGen: 0
    readonly property var awakeKey: Hyprland.monitors.values.map(m => `${m?.name}:${m?.lastIpcObject?.dpmsStatus !== false && !m?.lastIpcObject?.disabled}`).join(",")
    onAwakeKeyChanged: root.awakeGen++
    function outputAwake(name) {
        if (!name) return true;
        const m = Hyprland.monitors.values.find(mon => mon?.name === name);
        const o = m?.lastIpcObject;
        return o ? (o.dpmsStatus !== false && !o.disabled) : true;
    }

    // ---- server
    property bool serverReady: false
    property int serverTick: 0       // increments on every successful refresh (widgets animate on it)
    property int netTick: 0
    property real uptime: 0          // seconds
    property real load1: -1
    property real load5: -1
    property real load15: -1
    property real cpuTemp: 0         // °C
    property real diskUsed: 0        // bytes
    property real diskTotal: 0
    property string sshd: "unknown"
    property string cloudflared: "unknown"
    property string rdp: "unknown"
    property int rdpClients: 0
    property int sshClients: 0

    // ---- network
    property bool netReady: false
    property string hostname: ""
    property string iface: ""
    property string ip: ""
    property int httpCode: -1        // -1 = not checked yet, 0 = failed
    property real lastCheck: 0
    readonly property bool online: iface.length > 0 && httpCode > 0
    property real rxRate: 0          // bytes/s
    property real txRate: 0
    // false until two samples exist; views show "–" then instead of a confident "0 B/s"
    property bool rateReady: false
    readonly property int historyLength: 60
    property list<real> rxHistory: []
    property list<real> txHistory: []
    property var _prevNet: null

    // ---- server facts: one shared source (services/server/ServerState.qml, in-process reads,
    // units + disk once a minute) instead of `poll.sh server` (5 forks) every 10 s
    ServiceRef { service: ServerState; active: root.serverActive }
    Connections {
        target: ServerState
        function onTickChanged() {
            if (!root.serverActive) return;
            root.uptime = ServerState.uptime;
            root.load1 = ServerState.load1; root.load5 = ServerState.load5; root.load15 = ServerState.load15;
            root.cpuTemp = ServerState.cpuTemp;
            root.diskUsed = ServerState.diskUsed;
            root.diskTotal = ServerState.diskTotal;
            root.sshd = ServerState.sshd;
            root.cloudflared = ServerState.cloudflared;
            root.rdp = ServerState.rdp;
            root.rdpClients = ServerState.rdpClients;
            root.sshClients = ServerState.sshClients;
            root.serverReady = true;
            root.serverTick++;
        }
    }

    // ---- network info (every 10 s, internet check every 6th run = 60 s)
    Timer {
        interval: 10000
        repeat: true
        running: root.netActive
        triggeredOnStart: true
        onTriggered: {
            if (netProc.running) return;
            const check = Math.abs(Date.now() - root.lastCheck) >= 59000; // or the clock was set back
            netProc.command = check ? ["bash", root.script, "net", "check"] : ["bash", root.script, "net"];
            netProc.running = true;
        }
    }
    Process {
        id: netProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(text);
                    root.hostname = d.host;
                    if (d.iface !== root.iface) {
                        root._prevNet = null; root.rateReady = false;
                        root.httpCode = -1; root.lastCheck = 0; // the answer belongs to the connection before: ask again
                    }
                    root.iface = d.iface;
                    root.ip = d.ip;
                    root.cloudflared = d.cloudflared;
                    if (d.http >= 0) {
                        root.httpCode = d.http;
                        root.lastCheck = Date.now();
                    }
                    if (!d.iface) root.httpCode = 0;
                    root.netReady = true;
                    root.netTick++;
                } catch (e) {
                    console.warn("[HomeServerData] net parse failed:", e);
                }
            }
        }
    }

    // ---- network speeds (in-process, no fork)
    FileView { id: netDev; path: "/proc/net/dev"; blockAllReads: true } // else text() is the reading before reload()
    Timer {
        interval: root.rateReady ? 5000 : 1000
        repeat: true
        running: root.netActive
        triggeredOnStart: true
        // a short pause (the Dashboard or a window over the widgets) keeps the last sample: the next one gives the average since then
        onRunningChanged: if (running && !(Date.now() - (root._prevNet?.t ?? 0) < 60000)) { root._prevNet = null; root.rateReady = false; }
        onTriggered: {
            if (!root.iface) return;
            netDev.reload();
            const lines = netDev.text().split("\n");
            for (let i = 0; i < lines.length; i++) {
                const parts = lines[i].trim().split(/[:\s]+/);
                if (parts[0] !== root.iface) continue;
                const rx = Number(parts[1]), tx = Number(parts[9]), t = Date.now();
                const p = root._prevNet;
                if (p) {
                    const dt = (t - p.t) / 1000;
                    if (dt >= 0 && dt < 0.5) return; // too short to say anything
                    if (dt > 0) {
                        root.rxRate = Math.max(0, (rx - p.rx) / dt);
                        root.txRate = Math.max(0, (tx - p.tx) / dt);
                        root.rateReady = true;
                        root.rxHistory = [...root.rxHistory, root.rxRate].slice(-root.historyLength);
                        root.txHistory = [...root.txHistory, root.txRate].slice(-root.historyLength);
                    }
                }
                root._prevNet = { rx: rx, tx: tx, t: t };
                return;
            }
        }
    }

    // ---- helpers
    function formatBytes(b) {
        const u = ["B", "KB", "MB", "GB", "TB"];
        let i = 0;
        while (b >= 1000 && i < u.length - 1) { b /= 1000; i++; }
        return (i === 0 || b >= 100 ? b.toFixed(0) : b.toFixed(1)) + " " + u[i];
    }
    function formatRate(bps) {
        return formatBytes(bps) + "/s";
    }
    // compact rate for tight spots (Dashboard network card): "14.7K/s", "980/s", "1.2M/s"
    // compact rate for tight spots (Dashboard network card). GNOME System Monitor: keep the "B" so a
    // zero reads as a value, not a glitch: "0 B/s", "980 B/s", "14.7 KB/s", "1.2 MB/s"
    function formatRateShort(bps) {
        const u = ["B", "KB", "MB", "GB"];
        let i = 0;
        while (bps >= 1000 && i < u.length - 1) { bps /= 1000; i++; }
        return (i === 0 || bps >= 100 ? bps.toFixed(0) : bps.toFixed(1)) + " " + u[i] + "/s";
    }
    function formatUptime(s) { return DateTime.formatDuration(s, false); } // the shared formatter
}
