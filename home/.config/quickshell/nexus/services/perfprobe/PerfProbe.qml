pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs.services.perfcount

/**
 * NexusOS perf probe. Costs nothing until asked:
 *  - Frame counter ("count frames per window"): `qs -c nexus ipc call perfProbe start 30` counts the
 *    swapped frames of every window that carries a FrameTap (bar, dock, background, screen corners, desktop widgets).
 *    `... perfProbe result` → JSON [{window, frames, fps}] busiest first. Off by default: no connections, no timers.
 *  - Memory log: after every (re)load, one line "time label pss_kb rss_kb threads private_kb" in
 *    ~/.local/state/nexus-perf/shell-mem.tsv ("loaded" at start, "settled" 60 s later). Reload growth = settled(n) − settled(n−1).
 *  - Memory notice: every 10 min. Counted is what belongs to the shell alone (RssAnon + VmSwap), not libraries and
 *    window buffers shared with the compositor, and it is compared with the shell's own level in its first hour: without
 *    3D graphics everything drawn is kept in normal memory and the level is 200 MB higher, which is no leak.
 *    More than 300 MB above that level three times in a row (opening every panel once adds about 130) → one notification
 *    per 24 h suggesting a restart. Never restarts anything by itself.
 */
Scope {
    id: probe
    required property var shellRoot

    // ------------------------------------------------------------------ frame counter
    // Windows carry a FrameTap (services/perfcount); a QML object-tree walk could not see Scope children.
    property real t0: 0
    property real t1: 0
    function start(seconds) {
        FrameCounter.counts = ({});
        FrameCounter.times = ({});
        probe.t0 = Date.now(); probe.t1 = 0; FrameCounter.running = true;
        stopTimer.interval = Math.max(1, seconds) * 1000; stopTimer.restart();
        return `counting frames of tapped windows for ${seconds} s`;
    }
    function stop() { if (FrameCounter.running) { FrameCounter.running = false; probe.t1 = Date.now(); } }
    Timer { id: stopTimer; onTriggered: probe.stop() }
    function result() {
        const s = Math.max(0.001, ((probe.t1 || Date.now()) - probe.t0) / 1000);
        const c = FrameCounter.counts;
        return JSON.stringify({ running: FrameCounter.running, seconds: Math.round(s),
            windows: Object.keys(c).map(k => ({ window: k, frames: c[k], fps: Math.round(c[k] / s * 10) / 10 }))
                                   .sort((a, b) => b.frames - a.frames) });
    }

    // ------------------------------------------------------------------ memory log + notice
    // Read by a child `sh` from /proc/$PPID (= this shell): a FileView on /proc/self returned its first read again
    // on every reload() (the "settled" value always equalled "loaded"). One fork per sample: 2 per reload + 6/h.
    readonly property string memDir: `${Quickshell.env("HOME")}/.local/state/nexus-perf`
    property var lastMem: ({ pss: 0, rss: 0, threads: 0, private: 0 })
    property int period: 600000              // ms between two looks
    property int growthLimit: 300 * 1024     // kB
    property string pendingLabel: ""
    Process {
        id: memProc
        // prints "pss rss threads private"; appends a log line when a label is given
        command: ["sh", "-c", 'p=$PPID; pss=$(awk \'/^Pss:/{print $2}\' /proc/$p/smaps_rollup); rss=$(awk \'/^VmRSS:/{print $2}\' /proc/$p/status); '
            + 'th=$(awk \'/^Threads:/{print $2}\' /proc/$p/status); own=$(awk \'/^(RssAnon|VmSwap):/{s += $2} END{print s}\' /proc/$p/status); echo "$pss $rss $th $own"; '
            + '[ -n "$2" ] && mkdir -p "$1" && printf "%s\\t%s\\t%s\\t%s\\t%s\\t%s\\n" "$(date "+%F %T")" "$2" "$pss" "$rss" "$th" "$own" >> "$1/shell-mem.tsv" '
            + '&& [ "$(wc -l < "$1/shell-mem.tsv")" -gt 4000 ] && tail -n 2000 "$1/shell-mem.tsv" > "$1/shell-mem.tmp" && mv -f "$1/shell-mem.tmp" "$1/shell-mem.tsv"',
            "sh", probe.memDir, probe.pendingLabel]
        property bool regular: false // one of the regular looks, not a line for the log or an ipc call
        stdout: StdioCollector {
            onStreamFinished: {
                const f = text.trim().split(/\s+/).map(Number);
                probe.lastMem = { pss: f[0] || 0, rss: f[1] || 0, threads: f[2] || 0, private: f[3] || 0 };
                if (memProc.regular) probe.checkNotice();
            }
        }
    }
    function sample(label, regular) {
        if (memProc.running) return;
        memProc.regular = regular ?? false;
        probe.pendingLabel = label ?? "";
        memProc.running = true;
    }
    Component.onCompleted: probe.sample("loaded")
    Timer { running: true; interval: 60000; onTriggered: probe.sample("settled") }
    // kept over reloads: what a reload leaves behind counts as growth too. A new process starts anew.
    PersistentProperties {
        id: persist; reloadableId: "nexusPerfProbe"
        property real lastNotice: 0
        property int base: 0     // lowest private kB of the first hour
        property int looks: 0
        property int over: 0     // looks in a row above the limit
    }
    Timer { running: true; repeat: true; interval: probe.period; onTriggered: probe.sample("", true) }
    function checkNotice() {
        const m = probe.lastMem;
        if (m.private <= 0) return;
        if (persist.looks < 6) {
            persist.looks++;
            persist.base = persist.base > 0 ? Math.min(persist.base, m.private) : m.private;
        }
        persist.over = m.private > persist.base + probe.growthLimit ? persist.over + 1 : 0;
        if (persist.over < 3 || Date.now() - persist.lastNotice < 24 * 3600 * 1000) return;
        persist.lastNotice = Date.now();
        Quickshell.execDetached(["sh", "-c", 'printf "%s\\tnotice\\t%s\\t%s\\t%s\\t%s\\n" "$(date "+%F %T")" "$2" "$3" "$4" "$5" >> "$1/shell-mem.tsv"',
            "sh", probe.memDir, String(m.pss), String(m.rss), String(m.threads), String(m.private)]);
        Quickshell.execDetached(["notify-send", "-a", "NexusOS", "-i", "dialog-information",
            "Shell memory is high", `The shell uses ${Math.round(m.private / 1024)} MB, ${Math.round((m.private - persist.base) / 1024)} MB more than after its start. Restarting it (Ctrl+Super+R) frees it again.`]);
    }

    IpcHandler {
        target: "perfProbe"
        function start(seconds: int): string { return probe.start(seconds); }
        function stop(): void { probe.stop(); }
        function result(): string { return probe.result(); }
        // gaps in ms between the frames of the windows whose name starts with `name` ("-" = pause over 200 ms)
        function gaps(name: string): string {
            const k = Object.keys(FrameCounter.times).find(x => x.startsWith(name));
            const t = k ? FrameCounter.times[k] : [];
            return t.map((x, i) => i === 0 ? String(x) : x - t[i - 1] > 200 ? "- " + x : String(x - t[i - 1])).join(" ");
        }
        function memory(): string { probe.sample(""); return JSON.stringify(Object.assign({ base: persist.base }, probe.lastMem)); } // previous sample; refreshed now
    }
}
