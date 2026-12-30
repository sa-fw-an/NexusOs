pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

/**
 * NexusOS server facts, ONE source for the desktop widgets (HomeServerData), the lock / power menu
 * badge (RemoteSessions), Night server and the Dynamic Island.
 * Ref-counted like DankMaterialShell's DgopService (`refCount`, MIT) and caelestia's ServiceRef
 * (GPL-3.0): consumers hold `ServiceRef { service: ServerState; active: <visible> }`, nothing runs at 0.
 * In-process reads (FileView, no fork), as caelestia's C++ services read /proc:
 *   - SSH / Remote Desktop clients: /proc/net/tcp + tcp6, state 01 (ESTABLISHED), local port 22 / 3389
 *     (same as `ss state established sport :22/:3389`; tunnel logins arrive on 127.0.0.1:22)
 *   - uptime, load: /proc/uptime, /proc/loadavg; CPU package temperature: the hwmon/thermal file found once
 * Forked at most once a minute while referenced: `systemctl is-active` for sshd / cloudflared / nexus-rdp
 * plus `df /` (one bash), and at once on `refreshUnits()` (the island calls it on journal events).
 * Recent logins for Night server: `recordEvent()` from the island's journal followers, seeded once
 * from the journal on first use. SSH toast dedupe: an in-memory map kept across reloads.
 */
Singleton {
    id: root
    property int refCount: 0
    readonly property bool active: root.refCount > 0

    // ---- facts
    property int sshClients: 0
    property int rdpClients: 0
    property real uptime: 0
    property real load1: -1
    property real load5: -1
    property real load15: -1
    property real cpuTemp: 0      // °C
    property real diskUsed: 0
    property real diskTotal: 0
    readonly property string unitsScript: Quickshell.shellPath("scripts/server/units.sh")
    property string sshd: "unknown" // or systemd's word, or "off" (not installed / switched off)
    property string cloudflared: "unknown"
    property string rdp: "unknown"
    property bool ready: false
    property int tick: 0          // +1 per fast refresh (widgets animate on it)
    property string host: ""

    // ---- fast facts: every 5 s while referenced (in-process)
    Timer {
        interval: 5000
        repeat: true
        running: root.active
        triggeredOnStart: true
        onTriggered: root.readFast()
    }
    // blockAllReads: without it text() right after reload() is still the previous reading
    FileView { id: tcp4; path: "/proc/net/tcp"; printErrors: false; blockAllReads: true }
    FileView { id: tcp6; path: "/proc/net/tcp6"; printErrors: false; blockAllReads: true }
    FileView { id: upFile; path: "/proc/uptime"; printErrors: false; blockAllReads: true }
    FileView { id: loadFile; path: "/proc/loadavg"; printErrors: false; blockAllReads: true }
    FileView { id: hostFile; path: "/proc/sys/kernel/hostname"; printErrors: false; onLoaded: root.host = text().trim() }
    FileView { id: tempFile; printErrors: false; blockAllReads: true }
    function countClients(txt, ports) {
        const out = {};
        for (const p of ports) out[p] = 0;
        const lines = (txt ?? "").split("\n");
        for (let i = 1; i < lines.length; i++) {
            const f = lines[i].trim().split(/\s+/);
            if (f.length < 4 || f[3] !== "01") continue; // ESTABLISHED
            const port = parseInt(f[1].split(":")[1] ?? "", 16);
            if (port in out) out[port]++;
        }
        return out;
    }
    function readFast() {
        tcp4.reload(); tcp6.reload(); upFile.reload(); loadFile.reload();
        if (tempFile.path) tempFile.reload();
        const a = root.countClients(tcp4.text(), [22, 3389]);
        const b = root.countClients(tcp6.text(), [22, 3389]);
        root.sshClients = a[22] + b[22];
        root.rdpClients = a[3389] + b[3389];
        root.uptime = parseFloat((upFile.text() ?? "").split(" ")[0]) || 0;
        const l = (loadFile.text() ?? "").split(" ");
        root.load1 = parseFloat(l[0]); root.load5 = parseFloat(l[1]); root.load15 = parseFloat(l[2]);
        const t = parseInt((tempFile.text() ?? "").trim());
        if (t > 0) root.cpuTemp = t / 1000;
        else if (tempFile.path) { root.cpuTemp = 0; tempFile.path = ""; } // the sensor has another number now: looked for again with the units
        if (!root.slowDone && !slowProc.running) slowProc.running = true;
        root.ready = true;
        root.tick++;
    }

    // ---- slow facts: units + disk (+ the temperature file, found once) every 60 s while referenced
    property bool slowDone: false
    property double slowAt: 0
    function refreshUnits() { if (root.active) Qt.callLater(root.readUnits); }
    function readUnits() { slowProc.running = true; } // while it runs: once more afterwards
    Timer {
        interval: 60000
        repeat: true
        running: root.active
        onTriggered: root.refreshUnits()
    }
    Process {
        id: slowProc
        command: ["bash", "-c", 'echo "U $("$2")"; '
            + 'df -B1 --output=used,size / 2>/dev/null | tail -n1 | sed "s/^ */D /"; '
            + 'if [ -z "$1" ]; then for h in /sys/class/hwmon/hwmon*; do case "$(cat $h/name 2>/dev/null)" in k10temp|zenpower) echo "T $h/temp1_input"; exit 0;; coretemp) ;; *) continue;; esac; '
            + 'for l in $h/temp*_label; do [ "$(cat $l 2>/dev/null)" = "Package id 0" ] && { echo "T ${l%_label}_input"; exit 0; }; done; done; '
            + 'for z in /sys/class/thermal/thermal_zone*; do [ "$(cat $z/type 2>/dev/null)" = x86_pkg_temp ] && { echo "T $z/temp"; exit 0; }; done; fi',
            "serverstate", tempFile.path, root.unitsScript]
        stdout: StdioCollector {
            onStreamFinished: {
                for (const line of text.split("\n")) {
                    const p = line.trim().split(/\s+/);
                    if (p[0] === "U") { root.sshd = p[1] || "unknown"; root.cloudflared = p[2] || "unknown"; root.rdp = p[3] || "unknown"; }
                    else if (p[0] === "D") { root.diskUsed = parseFloat(p[1]) || 0; root.diskTotal = parseFloat(p[2]) || 0; }
                    else if (p[0] === "T" && p[1] && !tempFile.path) { tempFile.path = p[1]; tempFile.reload(); }
                }
                root.slowDone = true;
                root.slowAt = Date.now();
                // publish at once; the desktop Server widget showed disk "…" and no CPU temperature
                // until the next fast tick after every start / reload
                if (root.ready) root.tick++;
            }
        }
    }

    // ---- recent logins / Remote Desktop connects (Night server list), newest first: [{ t, kind, text, count }]
    PersistentProperties {
        id: kept
        reloadableId: "nexusServerState"
        // as text: a list or a map does not survive the change of engine
        property string eventList: "[]"
        property string sshTold: "{}" // "user@addr" -> ms of the last toast
        property bool seeded: false
    }
    readonly property var events: JSON.parse(kept.eventList)
    function recordEvent(kind, text, tSec) {
        const t = tSec ?? Math.floor(Date.now() / 1000);
        const ev = root.events.slice();
        const first = ev[0];
        if (first && first.kind === kind && first.text === text) { ev[0] = Object.assign({}, first, { t: t, count: first.count + 1 }); }
        else ev.unshift({ t: t, kind: kind, text: text, count: 1 });
        kept.eventList = JSON.stringify(ev.slice(0, 3));
    }
    // the island's SSH toast: once per user@address per 30 min (replaces a journal scan per login)
    function sshToastWanted(user, addr) {
        const k = `${user}@${addr}`, now = Date.now();
        const seen = JSON.parse(kept.sshTold);
        for (const x in seen) if (now - seen[x] > 1800000) delete seen[x];
        const want = !(k in seen);
        seen[k] = now;
        kept.sshTold = JSON.stringify(seen);
        return want;
    }
    function seedEvents() {
        if (kept.seeded || seedProc.running) return;
        seedProc.running = true;
    }
    onActiveChanged: if (active) {
        hostFile.reload();
        root.seedEvents();
        if (root.slowDone && Date.now() - root.slowAt > 60000) root.refreshUnits(); // nobody looked for a while
    }
    Process {
        id: seedProc
        command: ["bash", "-c", "{ journalctl -q -u sshd -u ssh -o short-unix --no-pager -n 300 2>/dev/null | grep -F 'Accepted ' | tail -3 "
            + "| sed -E 's/^([0-9]+)\\.[0-9]+ .*Accepted [^ ]+ for ([^ ]+) from ([^ ]+).*/E \\1 ssh \\2 · \\3/'; "
            + "journalctl -q --user -u nexus-rdp -o short-unix --no-pager -n 400 2>/dev/null | grep -E 'client [^ ]+ (connected|disconnected|activated)' | tail -3 "
            + "| sed -E 's/^([0-9]+)\\.[0-9]+ .*client ([^ ]+) (connected|disconnected|activated).*/E \\1 rdp \\3 · \\2/'; } | grep '^E ' | sort -k2,2n | tail -3"]
        stdout: StdioCollector {
            onStreamFinished: {
                kept.seeded = true;
                const ev = [];
                for (const l of text.split("\n")) {
                    const m = /^E (\d+) (ssh|rdp) (.*)$/.exec(l.trim());
                    if (!m) continue;
                    const last = ev[ev.length - 1];
                    if (last && last.kind === m[2] && last.text === m[3]) { last.count += 1; last.t = parseInt(m[1]); continue; }
                    ev.push({ t: parseInt(m[1]), kind: m[2], text: m[3], count: 1 });
                }
                // keep live events recorded meanwhile, newest first; the journal has those too
                const live = root.events, old = ev.filter(e => !live.some(l => l.kind === e.kind && l.text === e.text && Math.abs(l.t - e.t) <= 5));
                kept.eventList = JSON.stringify(live.concat(old.reverse()).sort((a, b) => b.t - a.t).slice(0, 3));
            }
        }
    }

    IpcHandler {
        target: "serverState"
        function state(): string {
            return JSON.stringify({ refCount: root.refCount, ssh: root.sshClients, rdp: root.rdpClients, sshd: root.sshd,
                cloudflared: root.cloudflared, nexusRdp: root.rdp, temp: root.cpuTemp, uptime: root.uptime, disk: [root.diskUsed, root.diskTotal], events: root.events.length });
        }
    }
}
