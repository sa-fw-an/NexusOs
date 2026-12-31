pragma Singleton
pragma ComponentBehavior: Bound

import qs
import qs.services
import qs.services.media
import qs.services.lockkeys
import qs.services.server
import qs.services.dashboard
import qs.modules.common
import qs.modules.common.functions
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import qs.modules.common.act

/**
 * NexusOS Dynamic Island: one shape in the bar. Its resting state is the media pill (MediaIsland);
 * events morph it for a moment (modules/ii/bar/IslandToast.qml):
 *   volume / brightness (live slider, replaces the OSD on the active screen), charging plug/unplug,
 *   pomodoro phase changes, downloads (Downloads folder *.crdownload / *.part), SSH logins, Remote Desktop
 *   connect / disconnect, cloudflared tunnel down / up, fingerprint unlock, notifications.
 *
 * Priority queue: a higher-priority event replaces a lower one (which is re-queued if it still has
 * time left); user-initiated sliders (volume / brightness) always show at once; equal kinds update
 * in place. Hovering a toast keeps it.
 *
 * Event: { kind, icon, title, subtitle, value (0..1, -1 = none, -2 = busy), accent
 *          ("primary" | "secondary" | "tertiary" | "error"), shape, priority, duration (ms),
 *          source (who it is from, beside the title),
 *          action: { label, cmd: [..] } (optional), wide (bool) }
 *
 * IPC: qs -c nexus ipc call island test <kind> | post <title> <subtitle> <icon> | clear
 */
Singleton {
    id: root

    property var current: null
    property var queue: []
    property bool mapped: false      // toast window exists (also during its exit animation)
    property bool hold: false        // pointer is on the toast
    property double shownAt: 0
    readonly property bool suppressed: GlobalStates.screenLocked || MediaIsland.mapped || !GlobalStates.barOpen
    // a vertical bar has no island: the OSD shows the event as text, messages come as popups
    readonly property bool besideBar: Config.options.bar.vertical
    property bool covered: false // a setup's island has a page open: no room for the capsule
    Binding { target: Notifications; property: "capsuleTaken"; value: MediaIsland.mapped || root.covered }
    signal plain(var ev)
    property string plainBusy: "" // the running download that was said there
    // the island owns the volume / brightness OSD while the bar is up on the user's screen
    // the open Overview shows volume, brightness and the notifications itself: nothing drops over it
    readonly property bool overviewShows: Dashboard.open && Dashboard.tab === "overview" && Dashboard.screenName === ActiveScreen.name
    readonly property bool ownsOsd: !GlobalStates.screenLocked && GlobalStates.barOpen && !Config.options.bar.vertical

    // ---- queue -------------------------------------------------------------------------------
    function post(ev) {
        ev = Object.assign({ icon: "info", title: "", subtitle: "", value: -1, accent: "primary", shape: 0,
            priority: 50, duration: 3500, action: null, wide: false }, ev);
        ev.id = Date.now() + Math.random();
        if (root.besideBar) {
            if (ev.value === -2) { // said once: each tick would take the place of the volume and stay up all the time
                if (ev.title === root.plainBusy) return;
                root.plainBusy = ev.title;
            }
            if (ev.kind !== "notification" && !GlobalStates.screenLocked) root.plain(ev);
            return;
        }
        if (root.suppressed && ev.priority < 85) return; // not worth replaying later
        const cur = root.current;
        // the ticks of a running download leave "Downloaded · Open" of another one its time
        if (ev.value === -2 && [cur, ...root.queue].some(e => e && e.kind === ev.kind && e.value !== -2)) return;
        if (cur && cur.kind === ev.kind) { // same kind: update in place
            if (ev.kind === "notification") ev.more = (cur.more ?? 0) + (cur.from !== ev.from && Date.now() - root.shownAt < 1500 ? 1 : 0); // the ones nobody could read; they are in the list
            root.current = ev;
            root.restartTimer();
            return;
        }
        if (!cur || ev.priority >= 100 || ev.priority > cur.priority) {
            if (cur && cur.priority < 100) {
                const left = Math.min(cur.duration, cur.duration - (Date.now() - root.shownAt)); // the clock may have been set back
                if (left > 1200) root.enqueue(Object.assign({}, cur, { duration: left }));
            }
            if (ev.kind !== "notification") root.queue = root.queue.filter(q => q.kind !== ev.kind); // older news of the same thing ("Tunnel back up" after "Tunnel down")
            root.show(ev);
        } else {
            const same = root.queue.find(q => q.kind === ev.kind);
            if (same && ev.kind === "notification") ev.more = (same.more ?? 0) + (same.from !== ev.from ? 1 : 0);
            root.queue = root.queue.filter(q => q.kind !== ev.kind);
            root.enqueue(ev);
        }
    }
    function enqueue(ev) {
        const q = root.queue.slice();
        q.push(ev);
        q.sort((a, b) => b.priority - a.priority);
        root.queue = q.slice(0, 8);
    }
    function show(ev) {
        root.current = ev;
        root.mapped = true;
        root.shownAt = Date.now();
        root.restartTimer();
    }
    function restartTimer() {
        root.shownAt = Date.now();
        lifeTimer.interval = Math.max(800, root.current?.duration ?? 3000);
        lifeTimer.restart();
    }
    function next() {
        if (root.queue.length > 0 && !root.suppressed) {
            const q = root.queue.slice();
            const ev = q.shift();
            root.queue = q;
            root.show(ev);
        } else {
            root.queue = []; // held back now, stale later
            root.current = null;
            root.unmapUnseen();
        }
    }
    // without its bar the toast's window is gone and nobody calls closed()
    function unmapUnseen() { if ((root.suppressed || root.besideBar) && !root.current) root.mapped = false; }
    function dismiss() { lifeTimer.stop(); root.next(); }
    function clear() { root.queue = []; root.current = null; root.unmapUnseen(); }
    function closed() { if (!root.current) root.mapped = false; }
    function runAction() {
        const a = root.current?.action;
        if (!a && root.current?.kind === "notification") Dashboard.showNotifications("");
        if (a?.cmd) Act.launch(a.cmd, Translation.tr("Couldn't open it"));
        root.dismiss();
    }

    Timer {
        id: lifeTimer
        onTriggered: {
            if (root.hold) { lifeTimer.interval = 600; lifeTimer.restart(); return; }
            root.next();
        }
    }
    onBesideBarChanged: if (besideBar) root.clear()
    onSuppressedChanged: {
        if (suppressed && current && current.priority < 85) root.clear();
        root.unmapUnseen();
    }

    // a quiet start: no toasts for state the services report while (re)loading
    property bool armed: false
    Timer { running: true; interval: 3000; onTriggered: root.armed = true }

    // ---- volume / brightness -------------------------------------------------------------------
    function volumeEvent() {
        if (!root.armed || !Audio.ready || !root.ownsOsd || root.overviewShows) return;
        const a = Audio.sink?.audio;
        if (!a) return;
        root.post({ kind: "volume", priority: 100, duration: 1600, accent: "primary",
            icon: a.muted ? "volume_off" : a.volume < 0.34 ? "volume_mute" : a.volume < 0.67 ? "volume_down" : "volume_up",
            title: Translation.tr("Volume"), subtitle: a.muted ? Translation.tr("Muted") : `${Math.round(a.volume * 100)}%`,
            value: a.muted ? 0 : Math.min(1, a.volume), slider: true });
    }
    Connections {
        target: Audio.sink?.audio ?? null
        function onVolumeChanged() { root.volumeEvent(); }
        function onMutedChanged() { root.volumeEvent(); }
    }
    Connections {
        target: Brightness
        function onBrightnessChanged() {
            if (!root.armed || !root.ownsOsd || root.overviewShows) return;
            const m = Brightness.getMonitorForScreen(ActiveScreen.screen);
            const mon = m?.available ? m : Brightness.monitors.find(x => x.internal);
            const v = mon?.brightness ?? 0.5;
            root.post({ kind: "brightness", priority: 100, duration: 1600, accent: "secondary",
                icon: Hyprsunset.temperatureActive ? "routine" : "brightness_medium",
                title: Translation.tr("Brightness"), subtitle: `${Math.round(v * 100)}%`, value: v, slider: true });
        }
    }

    // ---- microphone mute, Caps / Num Lock, keyboard layout --------------------------------
    // caelestia modules/osd (microphone OSD) and noctalia Modules/OSD (InputVolume + LockKey types):
    // the keys that had no transient feedback get a short capsule like volume / brightness.
    Connections {
        target: Audio.mic
        function onMutedChanged() {
            if (!root.armed || !root.ownsOsd) return;
            const m = Audio.mic?.muted ?? false;
            root.post({ kind: "mic", priority: 100, duration: 1600, accent: m ? "error" : "primary",
                icon: m ? "mic_off" : "mic", title: Translation.tr("Microphone"),
                subtitle: m ? Translation.tr("Muted") : Translation.tr("On") });
        }
    }
    Connections {
        target: LockKeys
        function onLockKeyChanged(kind, on) {
            if (!root.armed || !root.ownsOsd) return;
            const caps = kind === "capslock";
            root.post({ kind: "lockkey", priority: 95, duration: 1400, accent: on ? "primary" : "secondary",
                icon: caps ? "keyboard_capslock" : "dialpad",
                title: caps ? Translation.tr("Caps Lock") : Translation.tr("Num Lock"),
                subtitle: on ? Translation.tr("On") : Translation.tr("Off") });
        }
    }
    Connections {
        target: HyprlandXkb
        function onCurrentLayoutNameChanged() {
            if (!root.armed || !root.ownsOsd || HyprlandXkb.layoutCodes.length <= 1 || !HyprlandXkb.currentLayoutName) return;
            root.post({ kind: "layout", priority: 95, duration: 1600, accent: "tertiary", icon: "keyboard",
                title: Translation.tr("Keyboard layout"), subtitle: HyprlandXkb.currentLayoutName });
        }
    }

    // ---- charging ----------------------------------------------------------------------------
    // follow the AC line (Battery.onAc), not the charge state: charging -> fully charged flipped
    // isPluggedIn and showed "On battery" with the charger still in
    property bool lastPlugged: Battery.onAc
    Timer {
        id: plugDebounce
        interval: 1200
        onTriggered: {
            if (Battery.onAc === root.lastPlugged) return;
            root.lastPlugged = Battery.onAc;
            if (!root.armed || !Battery.available) return;
            const pct = Battery.percentage;
            root.post(Battery.onAc
                ? { kind: "power", priority: 70, duration: 3500, accent: "primary", icon: "bolt", shape: 1,
                    // the battery may still say "discharging" at this moment: only what is sure is named
                    title: Battery.chargeState === UPowerDeviceState.FullyCharged ? Translation.tr("Fully charged")
                        : Battery.chargeState === UPowerDeviceState.PendingCharge ? Translation.tr("Plugged in, not charging") : Translation.tr("Charging"),
                    subtitle: `${Math.round(pct * 100)}%`, value: pct, fill: true }
                : { kind: "power", priority: 70, duration: 3000, accent: "secondary", icon: "battery_android_full", shape: 1,
                    title: Translation.tr("On battery"), subtitle: `${Math.round(pct * 100)}%`, value: pct, fill: true });
        }
    }
    Connections {
        target: Battery
        function onOnAcChanged() { plugDebounce.restart(); }
    }

    // ---- pomodoro ----------------------------------------------------------------------------
    function pomodoroEvent(started, turned) {
        if (!root.armed) return;
        // the pill already shows the live countdown ("Focus · 24:50"): a capsule would only repeat it, except at a turn
        if (started !== false && !turned && MediaIsland.timerPill) return;
        if (started === false && (GlobalStates.focusMode ?? false)) return;
        const mins = Math.round(TimerService.pomodoroLapDuration / 60);
        const brk = TimerService.pomodoroBreak;
        root.post({ kind: "timer", priority: 60, duration: 4000, accent: brk ? "tertiary" : "primary", shape: 2,
            icon: started === false ? "timer_off" : brk ? "coffee" : "timer",
            title: started === false ? Translation.tr("Timer stopped") : brk ? (TimerService.pomodoroLongBreak ? Translation.tr("Long break") : Translation.tr("Break")) : Translation.tr("Focus"),
            subtitle: started === false ? "" : Translation.tr("%1 min").arg(mins), value: started === false ? -1 : 1, ring: started !== false,
            live: started === false ? "" : "timer" }); // the capsule shows the live countdown / ring, not this snapshot
    }
    Connections {
        target: TimerService
        // deferred a tick, so Focus mode's own state change (it starts / stops the pomodoro) has landed
        function onPomodoroRunningChanged() { Qt.callLater(() => root.pomodoroEvent(TimerService.pomodoroRunning)); }
        function onPomodoroBreakChanged() { if (TimerService.pomodoroRunning) Qt.callLater(() => root.pomodoroEvent(true, true)); }
    }

    // ---- fingerprint unlock (LockContext stamps GlobalStates.lastFingerprintUnlock) ------------
    Connections {
        target: GlobalStates
        function onScreenLockedChanged() {
            if (GlobalStates.screenLocked) return;
            if (Date.now() - (GlobalStates.lastFingerprintUnlock ?? 0) < 8000) fingerTimer.restart();
        }
    }
    Timer { // after the lock surface has gone and the bar is back
        id: fingerTimer
        interval: 700
        onTriggered: root.post({ kind: "auth", priority: 90, duration: 2200, accent: "primary", shape: 3,
            icon: "fingerprint", title: Translation.tr("Unlocked"), subtitle: Translation.tr("Fingerprint recognised") })
    }

    // ---- notifications -----------------------------------------------------------------------
    // What came before the island could show anything (its quiet first seconds, a start behind the lock screen: a notice
    // from login, "The desktop has restarted") is shown once it can, unless it was read or taken back meanwhile.
    property bool starting: true
    property var early: [] // notification ids
    Timer {
        interval: 800 // after an unlock the bar has to be back first
        running: root.starting && root.armed && !Notifications.away
        onTriggered: {
            root.starting = false;
            const ids = root.early;
            root.early = [];
            for (const id of ids) {
                const n = Notifications.list.find(x => x?.notificationId === id);
                if (n && (n.time ?? 0) > Notifications.lastReadAt) root.notice(n); // several: the last one, "and N more"
            }
        }
    }
    // the vertical bar has no island: a card says it there, with the same button
    // `answers` a click: shown under Do Not Disturb too, as an urgent one like nexus-do's. Those stay until somebody closes
    // them, so this one is taken away again: its button must not outlive what it is for.
    property string cardShown: ""
    Timer { id: cardOver; interval: 8000; onTriggered: root.cardAway() }
    function cardAway() {
        cardOver.stop();
        const title = root.cardShown;
        root.cardShown = "";
        if (title !== "") Notifications.list.filter(n => n && n.appName === "NexusOS" && n.summary === title).forEach(n => Notifications.discardNotification(n.notificationId));
    }
    function card(title, subtitle, icon, action, answers) {
        root.cardAway();
        const urgent = answers === true && Notifications.silent;
        if (urgent) { root.cardShown = title; cardOver.restart(); }
        Quickshell.execDetached(["sh", "-c", 't=$1 s=$2 i=$3 l=$4 u=$5; shift 5\n'
            + 'if [ -z "$l" ]; then exec notify-send -a NexusOS -u "$u" -i "$i" -h int:transient:1 -- "$t" "$s"; fi\n'
            + 'a=$(timeout 60 notify-send -a NexusOS -u "$u" -i "$i" -h int:transient:1 -A "go=$l" -- "$t" "$s"); [ "$a" = go ] && exec "$@"',
            "sh", title, subtitle, icon, action?.label ?? "", urgent ? "critical" : "normal", ...(action?.cmd ?? [])]);
    }
    function missedLine(title) {
        if (Config.options.bar.vertical) {
            root.card(title, Translation.tr("They are in the Dashboard"), "mail-unread-symbolic", { label: Translation.tr("Show"), cmd: ["qs", "-c", "nexus", "ipc", "call", "dashboard", "notifications"] });
            return;
        }
        root.post({ kind: "dnd-summary", priority: 60, duration: Math.max(6000, Config.options.notifications.timeout ?? 7000), accent: "secondary", icon: "notifications", shape: 4,
            title: title, subtitle: Translation.tr("They are in the Dashboard"), wide: true,
            action: { label: Translation.tr("Show"), cmd: ["qs", "-c", "nexus", "ipc", "call", "dashboard", "notifications"] } });
    }
    function notice(n) {
        if (!Notifications.glance(n)) return; // full popups (actions, image, urgent, progress) get no capsule
        if ((n?.appName ?? "") === "Pomodoro" || ((n?.appName ?? "") === "Shell" && (n?.summary ?? "") === "Pomodoro")) return; // shown as a timer event
        const body = Notifications.plainBody(n);
        // the capsule is the only banner a plain notification gets, so it follows Settings > Notifications >
        // "Show pop-ups for"
        root.post({ kind: "notification", priority: (n?.urgency ?? 1) >= 2 ? 75 : 40,
            duration: Math.max(3600, n?.notification?.expireTimeout > 0 ? n.notification.expireTimeout : (Config.options.notifications.timeout ?? 7000)),
            accent: (n?.urgency ?? 1) >= 2 ? "error" : "secondary", icon: "notifications", shape: 4,
            title: n?.summary || n?.appName || Translation.tr("Notification"),
            source: n?.summary && n?.appName !== n?.summary ? (n?.appName ?? "") : "", // who sent it, beside the title
            subtitle: body, wide: true, from: n?.notificationId });
    }
    Connections {
        target: Notifications
        function onWithdrawn(id) { // a call that has ended, a message read on the phone
            root.queue = root.queue.filter(e => e.kind !== "notification" || e.from !== id);
            if (root.current?.kind === "notification" && root.current.from === id) root.dismiss();
        }
        function onNotify(n) {
            if (n?.held) return; // onAwaySummary
            if (root.starting) { if (n && !n.isTransient) root.early = [...root.early, n.notificationId]; }
            else root.notice(n);
        }
        function onQuietSummary(missed) { // KDE 6.5 "missed N" after Do Not Disturb
            if (root.overviewShows) return; // they are in the list right there
            root.missedLine(missed === 1 ? Translation.tr("1 notification while Do not disturb was on")
                                         : Translation.tr("%1 notifications while Do not disturb was on").arg(missed));
        }
        function onAwayNowChanged() { // a message in the capsule would be in the shared picture
            if (Notifications.awayNow !== "shared") return;
            root.queue = root.queue.filter(e => e.kind !== "notification");
            if (root.current?.kind === "notification") root.dismiss();
        }
        function onAwaySummary(missed, reason) { // came while the screen was locked or off
            if (root.overviewShows) return;
            const n = missed.length;
            if (reason === "shared") { root.missedLine(n === 1 ? Translation.tr("1 message while you were sharing") : Translation.tr("%1 messages while you were sharing").arg(n)); return; }
            if (n === 1 && !Notifications.isOver(missed[0])) root.notice(missed[0]); // a single one says it itself
            else if (reason === "locked") root.missedLine(n === 1 ? Translation.tr("1 message while the screen was locked") : Translation.tr("%1 messages while the screen was locked").arg(n));
            else root.missedLine(n === 1 ? Translation.tr("1 message while the screen was off") : Translation.tr("%1 messages while the screen was off").arg(n));
        }
    }

    // ---- downloads ---------------------------------------------------------------------------
    readonly property string downloadsDir: FileUtils.trimFileProtocol(Directories.downloads)
    property var activeDownloads: ({}) // temp name -> true
    property string lastTemp: ""
    property double lastTempGone: 0
    function isTemp(f) { return /\.(crdownload|part)$/.test(f) || /^\.com\.google\.Chrome\./.test(f); }
    function prettyName(f) { return f.replace(/\.(crdownload|part)$/, "").replace(/^(Unconfirmed \d+|\.com\.google\.Chrome\..*)$/, Translation.tr("file")); }
    Process {
        id: dlWatch
        property bool left: false // the folder was deleted or renamed: not made again at once, a link may take its place
        running: true
        // setpriv: the watcher ends with the shell, also when the shell is killed or crashes
        command: ["bash", "-c", '[ -n "$2" ] || mkdir -p "$1"; exec setpriv --pdeathsig TERM inotifywait -m -q -e create -e moved_to -e moved_from -e delete -e delete_self -e move_self --format "%e|%f" "$1"', "dl", root.downloadsDir, dlWatch.left ? "left" : ""]
        stdout: SplitParser {
            onRead: line => {
                const i = line.indexOf("|");
                if (i < 0) return;
                const ev = line.slice(0, i), f = line.slice(i + 1);
                if (/^(DELETE|MOVE)_SELF/.test(ev)) { dlWatch.left = true; dlWatch.running = false; return; } // it would go on watching the old one
                const d = Object.assign({}, root.activeDownloads);
                if (root.isTemp(f)) {
                    if (ev.startsWith("CREATE") || ev.startsWith("MOVED_TO")) d[f] = true;
                    else { delete d[f]; root.lastTemp = f; root.lastTempGone = Date.now(); }
                    root.activeDownloads = d;
                    dlSize.grewAt = Date.now();
                    if (dlSize.running) dlSize.restart();
                } else if (ev.startsWith("MOVED_TO") && Date.now() - root.lastTempGone < 3000) {
                    const path = `${root.downloadsDir}/${f}`;
                    root.post({ kind: "download", priority: 60, duration: 6000, accent: "tertiary", shape: 5,
                        icon: "download_done", title: Translation.tr("Downloaded"), subtitle: f, value: 1,
                        action: { label: Translation.tr("Open"), cmd: ["xdg-open", path] }, wide: true });
                }
            }
        }
        onExited: code => { dlRestart.interval = code === 127 ? 600000 : 10000; dlRestart.start(); } // 127: inotify-tools is not installed
    }
    Timer { id: dlRestart; interval: 10000; onTriggered: dlWatch.running = true }
    readonly property var downloadNames: Object.keys(root.activeDownloads)
    onDownloadNamesChanged: if (root.downloadNames.length === 0) root.plainBusy = ""
    Timer { // size ticker while something downloads
        id: dlSize
        property double bytes: 0
        property double grewAt: 0
        property bool stalled: false // paused, or left behind by a browser that crashed: only looked at now and then, and not shown
        interval: stalled ? 30000 : 1000
        repeat: true
        running: root.downloadNames.length > 0 && HyprlandData.screensOn && !GlobalStates.screenLocked
        triggeredOnStart: true
        onTriggered: if (!dlStat.running) { dlStat.asked = root.downloadNames.slice(); dlStat.running = true; }
    }
    Process {
        id: dlStat
        property var asked: [] // the names this run checks (a download that starts meanwhile is not pruned)
        // one "<size>\t<name>" line per temp file that still exists. A temp file removed while inotifywait was
        // down (its 10 s restart) never sent DELETE and kept the island "downloading" with a stat every second.
        command: ["bash", "-c", 'cd "$1" 2>/dev/null || exit 0; for f in "${@:2}"; do [ -e "$f" ] && printf "%s\t%s\n" "$(stat -c %s -- "$f" 2>/dev/null || echo 0)" "$f"; done; true', "dl", root.downloadsDir].concat(root.downloadNames)
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n").filter(l => l.includes("\t"));
                const present = lines.map(l => l.slice(l.indexOf("\t") + 1));
                const gone = dlStat.asked.filter(f => !present.includes(f) && f in root.activeDownloads);
                if (gone.length > 0) {
                    const d = Object.assign({}, root.activeDownloads);
                    for (const f of gone) delete d[f];
                    root.activeDownloads = d;
                }
                if (root.downloadNames.length === 0 || !root.armed) return;
                const bytes = lines.reduce((sum, l) => sum + (parseInt(l) || 0), 0);
                if (bytes !== dlSize.bytes) { dlSize.bytes = bytes; dlSize.grewAt = Date.now(); }
                dlSize.stalled = Date.now() - dlSize.grewAt > 60000;
                if (dlSize.stalled) return;
                const n = root.downloadNames.length;
                root.post({ kind: "download", priority: 30, duration: 2500, accent: "tertiary", shape: 5,
                    icon: "downloading", value: -2,
                    title: n > 1 ? Translation.tr("%1 downloads").arg(n) : root.prettyName(root.downloadNames[0]),
                    subtitle: root.formatBytes(bytes), wide: true });
            }
        }
    }
    function formatBytes(b) {
        if (b < 1024) return `${b} B`;
        if (b < 1048576) return `${(b / 1024).toFixed(0)} KB`;
        if (b < 1073741824) return `${(b / 1048576).toFixed(1)} MB`;
        return `${(b / 1073741824).toFixed(2)} GB`;
    }

    // ---- server events: SSH logins, cloudflared, Remote Desktop --------------------------------
    property string tunnelState: ""
    Process {
        id: sysJournal
        running: true
        // ONE follower for sshd + cloudflared (system) and nexus-rdp (user unit)
        command: ["setpriv", "--pdeathsig", "TERM", "journalctl", "-f", "-n0", "-o", "json", "--output-fields=MESSAGE,_SYSTEMD_UNIT,UNIT,_SYSTEMD_USER_UNIT", "-u", "sshd", "-u", "ssh", "-u", "cloudflared", "--user-unit", "nexus-rdp"]
        stdout: SplitParser {
            onRead: line => {
                let j;
                try { j = JSON.parse(line); } catch (e) { return; }
                const msg = typeof j.MESSAGE === "string" ? j.MESSAGE : "";
                const unit = j._SYSTEMD_UNIT || j.UNIT || "";
                if ((j._SYSTEMD_USER_UNIT || "").startsWith("nexus-rdp")) { root.rdpLine(msg); return; }
                const m = msg.match(/^Accepted (\S+) for (\S+) from (\S+)/);
                if (m) {
                    // shared login list (Night server) + one toast per user@address per 30 min from an
                    // in-memory map kept across reloads
                    ServerState.recordEvent("ssh", `${m[2]} · ${m[3]}`);
                    ServerState.refreshUnits();
                    if (root.armed && ServerState.sshToastWanted(m[2], m[3]))
                        root.post({ kind: "ssh", priority: 80, duration: 4000, accent: "tertiary", shape: 6,
                            icon: "terminal", title: Translation.tr("SSH login"), subtitle: `${m[2]} · ${m[3]}` });
                } else if (unit.startsWith("cloudflared")) {
                    tunnelCheck.restart();
                    ServerState.refreshUnits();
                }
            }
        }
        onExited: sysJournalRestart.start()
    }
    Timer { id: sysJournalRestart; interval: 15000; onTriggered: sysJournal.running = true }
    Timer { id: tunnelCheck; interval: 1500; onTriggered: if (!tunnelProc.running) tunnelProc.running = true }
    // unit changes arrive as journal events above (cloudflared lines restart tunnelCheck); this poll is only
    // a safety net, so every 10 min instead of every 2 min (5 forks per run: systemctl x4 + bash)
    Timer { interval: 600000; running: true; repeat: true; triggeredOnStart: true; onTriggered: tunnelCheck.restart() }
    // ---- server heartbeat: sshd / cloudflared / Remote Desktop health for the bar cookie ----
    property var health: ({ ssh: "", tunnel: "", rdp: "" })
    readonly property var healthWords: [root.health.ssh, root.health.tunnel, root.health.rdp]
    readonly property bool serves: root.healthWords.some(w => w !== "" && w !== "off") // this computer offers remote access at all
    readonly property bool healthy: root.healthWords.every(w => w === "active" || w === "off")
    signal beat() // a server event happened (login, connect, tunnel change): the bar cookie pulses once
    Process {
        id: healthProc
        command: [ServerState.unitsScript]
        stdout: StdioCollector {
            onStreamFinished: {
                const p = text.trim().split(" ");
                root.health = { ssh: p[0] ?? "", tunnel: p[1] ?? "", rdp: p[2] ?? "" };
            }
        }
    }
    // ServerState already reads the same three units (one bash) while a server view holds it; then use
    // its answer instead of a second bash + 3 systemctl (both ran on every start and every server event)
    function refreshHealth() {
        if (ServerState.active) { root.healthFromState(); ServerState.refreshUnits(); }
        else if (!healthProc.running) healthProc.running = true;
    }
    Connections {
        target: ServerState
        enabled: ServerState.active
        function onSshdChanged() { root.healthFromState(); }
        function onCloudflaredChanged() { root.healthFromState(); }
        function onRdpChanged() { root.healthFromState(); }
    }
    function healthFromState() {
        if (ServerState.sshd === "unknown" && ServerState.cloudflared === "unknown") return;
        root.health = { ssh: ServerState.sshd, tunnel: ServerState.cloudflared, rdp: ServerState.rdp };
    }
    onCurrentChanged: if (current && ["ssh", "rdp", "tunnel"].includes(current.kind)) { root.beat(); root.refreshHealth(); }
    Process {
        id: tunnelProc
        command: ["systemctl", "is-active", "cloudflared"]
        onStarted: root.refreshHealth()
        stdout: StdioCollector {
            onStreamFinished: {
                const st = text.trim();
                const was = root.tunnelState;
                root.tunnelState = st;
                if (!was || was === st || !root.armed) return;
                if (st === "active") root.post({ kind: "tunnel", priority: 80, duration: 4000, accent: "primary", shape: 6,
                    icon: "cloud_done", title: Translation.tr("Tunnel back up"), subtitle: "cloudflared" });
                else if (was === "active") root.post({ kind: "tunnel", priority: 85, duration: 6000, accent: "error", shape: 6,
                    icon: "cloud_off", title: Translation.tr("Tunnel down"), subtitle: `cloudflared · ${st}` });
            }
        }
    }
    function rdpLine(line) {
        const a = line.match(/client (\S+) activated/);
        const d = line.match(/client (\S+) disconnected/);
        if (a || d) { ServerState.recordEvent("rdp", `${a ? "activated" : "disconnected"} · ${(a ?? d)[1]}`); ServerState.refreshUnits(); }
        if (!root.armed || (!a && !d)) return;
        root.post({ kind: "rdp", priority: 80, duration: 4000, accent: a ? "primary" : "secondary", shape: 6,
            icon: a ? "connected_tv" : "tv_off", title: a ? Translation.tr("Remote Desktop connected") : Translation.tr("Remote Desktop ended"),
            subtitle: (a ?? d)[1] });
    }

    // ---- IPC (tests / scripts) ---------------------------------------------------------------
    IpcHandler {
        target: "island"
        function post(title: string, subtitle: string, icon: string): void {
            root.post({ kind: "custom", priority: 50, title: title, subtitle: subtitle, icon: icon || "info", wide: true });
        }
        function clear(): void { root.clear(); }
        function status(): string {
            return JSON.stringify({ current: root.current ? { kind: root.current.kind, title: root.current.title } : null,
                queue: root.queue.map(q => q.kind), mapped: root.mapped, ownsOsd: root.ownsOsd, tunnel: root.tunnelState,
                downloads: root.downloadNames });
        }
        function test(kind: string): void {
            root.armed = true;
            const ev = {
                volume: { kind: "volume", priority: 100, duration: 2500, icon: "volume_up", title: "Volume", subtitle: "64%", value: 0.64, slider: true },
                brightness: { kind: "brightness", priority: 100, duration: 2500, accent: "secondary", icon: "brightness_medium", title: "Brightness", subtitle: "80%", value: 0.8, slider: true },
                charging: { kind: "power", priority: 70, duration: 4000, icon: "bolt", shape: 1, title: "Charging", subtitle: "87%", value: 0.87, fill: true },
                timer: { kind: "timer", priority: 60, duration: 4000, icon: "timer", shape: 2, title: "Focus", subtitle: "25 min", value: 0.7, ring: true, live: TimerService.pomodoroRunning ? "timer" : "" },
                download: { kind: "download", priority: 60, duration: 5000, accent: "tertiary", shape: 5, icon: "download_done", title: "Downloaded", subtitle: "nexusos-wallpapers.zip", value: 1, action: { label: "Open", cmd: ["true"] }, wide: true },
                downloading: { kind: "download", priority: 30, duration: 4000, accent: "tertiary", shape: 5, icon: "downloading", title: "nexusos-wallpapers.zip", subtitle: "48.2 MB", value: -2, wide: true },
                ssh: { kind: "ssh", priority: 80, duration: 4000, accent: "tertiary", shape: 6, icon: "terminal", title: "SSH login", subtitle: "user · 192.0.2.10" },
                rdp: { kind: "rdp", priority: 80, duration: 4000, shape: 6, icon: "connected_tv", title: "Remote Desktop connected", subtitle: "127.0.0.1" },
                tunnel: { kind: "tunnel", priority: 85, duration: 4000, accent: "error", shape: 6, icon: "cloud_off", title: "Tunnel down", subtitle: "cloudflared · inactive" },
                fingerprint: { kind: "auth", priority: 90, duration: 3000, shape: 3, icon: "fingerprint", title: "Unlocked", subtitle: "Fingerprint recognised" },
                notification: { kind: "notification", priority: 40, duration: 4000, accent: "secondary", shape: 4, icon: "notifications", title: "Brave", subtitle: "Your download is ready — 3 files", wide: true },
            }[kind];
            if (ev) root.post(ev);
        }
    }
}
