// From iNiR by snowarch (https://github.com/snowarch/inir, GPL-3.0-only), services/CalendarSync.qml, and impasto
// (https://github.com/andreumassanet/impasto, GPL-3.0), services/AgendaService.qml: sources, saved copy and events by day.
pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common
import qs.modules.common.act
import qs.services.dashboard.notes

/**
 * The events of the user's calendars (Settings > Calendars): a link in iCal format or a file, only read, never changed.
 * scripts/calendar/calendars.py fetches them and writes what takes place into ~/.cache/nexus/calendars/events.json.
 * The links are secret: they are in the keyring ("calendars": { id: link }) and go to the script on its stdin.
 *
 * An event: { cal, key, title, place, link, allday, start, end } with times in ms; end is the moment it is over.
 * A reminder in upcoming() has the same fields and `reminder` (its entry in Notes.reminders).
 */
Singleton {
    id: root

    readonly property var sources: Config.ready ? Array.from(Config.options.calendar.sources ?? []) : [] // [{ id, name, color, enabled, file }]
    readonly property var shown: root.sources.filter(s => s.enabled !== false)
    readonly property bool any: root.shown.length > 0
    readonly property int every: 30 * 60000
    readonly property int again: 5 * 60000 // after no answer

    function load(): void {} // referenced from shell.qml: reminders come without anything showing the calendar

    // ---------------------------------------------------------------- the events
    property var saved: ({})         // id -> { name, events, more, fetched }
    property string savedDay: ""
    property int savedOffset: 0      // minutes from UTC the whole days were worked out with
    property var events: []          // of the calendars that are on, by start
    property var singles: ({})       // "2026-0-31" -> events of that day alone
    property var longs: []           // events over several days
    property bool ready: false

    function dayKey(d: var): string { return `${d.getFullYear()}-${d.getMonth()}-${d.getDate()}`; }
    // where the clocks go forward at midnight (Egypt, Chile) the day begins at 1:00, and 0:00 would be 23:00 of the day before
    function midnight(y: int, m: int, d: int): real { const at = new Date(y, m, d); return (at.getHours() === 0 ? at : new Date(y, m, d, 1)).getTime(); }
    function dayStart(ms: real): real { const d = new Date(ms); return root.midnight(d.getFullYear(), d.getMonth(), d.getDate()); }
    function rebuild(): void {
        const all = [], singles = {}, longs = [];
        const day = s => { const p = s.split("-"); return root.midnight(+p[0], p[1] - 1, +p[2]); };
        for (const s of root.shown) {
            for (const e of root.saved[s.id]?.events ?? []) {
                if (!e) continue;
                const start = e.allday ? day(e.start) : e.start, end = e.allday ? day(e.end) : e.end;
                if (!(start > 0) || !(end >= start)) continue;
                all.push({ cal: s.id, key: Qt.md5(`${s.id} ${e.uid || e.title} ${e.start}`), title: e.title || Translation.tr("No title"), place: e.place ?? "", link: e.link ?? "", allday: !!e.allday, start: start, end: end });
            }
        }
        all.sort(root.order);
        for (const e of all) {
            const k = root.dayKey(new Date(e.start));
            if (e.end <= e.start || k === root.dayKey(new Date(e.end - 1))) (singles[k] = singles[k] ?? []).push(e);
            else longs.push(e);
        }
        root.longs = longs;
        root.singles = singles;
        root.events = all;
    }
    function order(a: var, b: var): real { return a.start - b.start || b.allday - a.allday || a.end - b.end; }
    onShownChanged: root.rebuild()

    // what takes place on that day: whole days first, then by time
    function on(date: var): var {
        const from = root.dayStart(date.getTime());
        const until = root.midnight(date.getFullYear(), date.getMonth(), date.getDate() + 1);
        const own = root.singles[root.dayKey(date)] ?? [], several = root.longs.filter(e => e.start < until && e.end > from);
        const whole = e => e.allday || e.start <= from && e.end >= until;
        return several.concat(own).sort((a, b) => whole(b) - whole(a) || a.start - b.start);
    }
    // the colours of that day's calendars, at most three: the dots under a date
    function dots(date: var): var {
        const seen = [];
        for (const e of root.on(date)) if (!seen.includes(e.cal)) { seen.push(e.cal); if (seen.length === 3) break; }
        return seen.map(root.colorOf);
    }
    readonly property real minute: Math.floor(DateTime.now.getTime() / 60000) * 60000
    // what is on now or comes within `days` days; with the reminders of the Board when asked for (whoever shows them calls Notes.refresh())
    function upcoming(days: int, reminders: bool): var {
        const now = root.minute, d = new Date(now), until = root.midnight(d.getFullYear(), d.getMonth(), d.getDate() + days);
        const out = [];
        for (const e of root.events) {
            if (e.start >= until) break;
            if (e.end > now || e.start >= now) out.push(e);
        }
        if (!reminders) return out;
        const notes = Notes.reminders.filter(r => r.at * 1000 >= now && r.at * 1000 < until)
            .map(r => ({ cal: "", key: r.id, title: r.text, place: "", link: "", allday: false, start: r.at * 1000, end: r.at * 1000, reminder: r }));
        return notes.length === 0 ? out : out.concat(notes).sort(root.order);
    }

    // ---------------------------------------------------------------- in words
    function clock(ms: real): string { return Qt.locale().toString(new Date(ms), Config.options.time.format); }
    // the time of an event as seen on that day
    function timeText(e: var, date: var): string {
        const from = root.dayStart(date ? date.getTime() : e.start);
        const until = root.dayStart(from + 36 * 3600000);
        const before = e.start <= from, after = e.end >= until; // to the minute: 00:00 to 24:00 is a whole day
        if (e.allday || before && after) return Translation.tr("All day");
        if (e.start < from) return Translation.tr("Until %1").arg(root.clock(e.end));
        if (e.end > until) return Translation.tr("From %1").arg(root.clock(e.start));
        return e.end > e.start ? `${root.clock(e.start)} – ${root.clock(e.end)}` : root.clock(e.start);
    }
    // the day of the list an event is under: what began earlier counts for today
    function dayOf(e: var): var { return new Date(Math.max(e.start, root.dayStart(root.minute))); }
    function dayText(date: var): string {
        const today = new Date(root.minute), k = root.dayKey(date);
        if (k === root.dayKey(today)) return Translation.tr("Today");
        if (k === root.dayKey(new Date(today.getFullYear(), today.getMonth(), today.getDate() + 1, 12))) return Translation.tr("Tomorrow");
        return Qt.locale().toString(date, date.getFullYear() === today.getFullYear() ? "ddd d MMM" : "ddd d MMM yyyy");
    }
    // "Now", "09:30", "Tomorrow, 09:30", "Fri 3 Jan": one short line without its day beside it
    function soonText(e: var): string {
        const d = root.dayOf(e), today = root.dayKey(d) === root.dayKey(new Date(root.minute));
        const time = root.timeText(e, d);
        return today ? time : `${root.dayText(d)}, ${time}`;
    }

    // ---------------------------------------------------------------- colours
    readonly property var tints: [
        { id: "accent", name: Translation.tr("Theme colour"), hue: -1 }, { id: "blue", name: Translation.tr("Blue"), hue: 0.59 },
        { id: "green", name: Translation.tr("Green"), hue: 0.37 }, { id: "orange", name: Translation.tr("Orange"), hue: 0.07 },
        { id: "purple", name: Translation.tr("Purple"), hue: 0.75 }, { id: "red", name: Translation.tr("Red"), hue: 0.99 },
        { id: "teal", name: Translation.tr("Teal"), hue: 0.49 }, { id: "yellow", name: Translation.tr("Yellow"), hue: 0.13 },
        { id: "pink", name: Translation.tr("Pink"), hue: 0.9 }
    ]
    function tint(id: string): color {
        const hue = root.tints.find(t => t.id === id)?.hue ?? -1, dark = Appearance.m3colors.darkmode;
        return hue < 0 ? Appearance.colors.colPrimary : Qt.hsla(hue, dark ? 0.72 : 0.68, dark ? 0.7 : hue > 0.1 && hue < 0.55 ? 0.33 : 0.46, 1);
    }
    function colorOf(cal: string): color { return root.tint(root.sources.find(s => s.id === cal)?.color ?? "accent"); }

    // ---------------------------------------------------------------- video calls
    readonly property var callHosts: /^https:\/\/(meet\.google\.com|([\w-]+\.)*(zoom\.us|zoom\.com|zoomgov\.com)|teams\.(microsoft|live)\.com|teams\.cloud\.microsoft|meet\.jit\.si|8x8\.vc)(:443)?\/[^\s"'<>\\]+$/i
    function canJoin(e: var): bool { return root.callHosts.test(e?.link ?? ""); }
    function join(e: var): void { if (root.canJoin(e)) Act.launch(["xdg-open", e.link], Translation.tr("Couldn't open the video call")); }
    function joinKey(key: string): void { root.join(root.events.find(e => e.key === key)); } // from a notification

    // ---------------------------------------------------------------- the saved file
    readonly property string home: Quickshell.env("HOME")
    readonly property string cache: `${Quickshell.env("XDG_CACHE_HOME") || root.home + "/.cache"}/nexus/calendars/events.json`
    FileView {
        id: file
        path: root.sources.length > 0 ? root.cache : ""
        printErrors: false
        onLoaded: {
            try {
                const d = JSON.parse(text());
                root.savedDay = d.day ?? "";
                root.savedOffset = d.offset ?? 0;
                root.saved = d.calendars ?? {};
            } catch (e) {}
            root.rebuild();
            root.ready = true;
            root.look();
        }
        onLoadFailed: { root.ready = true; root.look(); }
    }

    // ---------------------------------------------------------------- fetching
    property var tried: ({})         // id -> { at, error } since the shell started
    property var jobs: []            // [{ fetch, calendars, done }]
    property var job: null
    readonly property bool busy: root.job !== null
    readonly property bool online: !Network.known || Network.ethernet || Network.wifiStatus === "connected" || Network.wifiStatus === "limited"
    readonly property var links: KeyringStorage.loaded ? KeyringStorage.keyringData?.calendars ?? {} : {}
    onOnlineChanged: if (root.online) settle.restart()
    Connections {
        target: HyprlandData
        function onScreensOnChanged() { if (HyprlandData.screensOn) settle.restart(); }
    }
    Connections {
        target: KeyringStorage
        function onLoadedChanged() { if (KeyringStorage.loaded) Qt.callLater(root.opened); }
    }
    Timer { id: settle; interval: 4000; onTriggered: root.look() } // the network needs a moment after waking up
    onMinuteChanged: { root.look(); root.remind(); }

    function due(s: var): bool {
        const t = root.tried[s.id];
        const wait = t?.error === "network" || t?.error === "slow" || t?.error === "server" ? root.again : root.every;
        const now = Date.now(), last = Math.max(...[t?.at ?? 0, root.saved[s.id]?.fetched ?? 0].map(at => at > now ? 0 : at)); // the clock may have been set back
        return now - last >= wait - 5000;
    }
    // the one place that decides whether something is to be done: every minute, and when network, screen or keyring come back
    function look(): void {
        if (!root.ready || root.sources.length === 0) return;
        const now = new Date();
        if (!root.reread && (root.savedDay !== Qt.formatDate(now, "yyyy-MM-dd") || root.savedOffset !== -now.getTimezoneOffset())) {
            root.reread = true;
            root.start({ fetch: false, calendars: root.sources.map(s => ({ id: s.id })), done: () => { rereadPause.restart(); } });
        }
        if (HyprlandData.screensOn) root.fetch(root.shown.filter(root.due), false);
    }
    property bool reread: false
    Timer { id: rereadPause; interval: root.again; onTriggered: root.reread = false }

    property bool keyringAsked: false
    function askKeyring(byUser: bool): void {
        if (KeyringStorage.loaded || unlocked.running && !byUser) return;
        // the first time as everybody does; later only when it is open, so that no password window comes up by itself
        if (byUser || !root.keyringAsked) KeyringStorage.fetchKeyringData();
        else if (Math.abs(Date.now() - root.keyringLooked) > root.again) { root.keyringLooked = Date.now(); unlocked.running = true; }
        root.keyringAsked = true;
    }
    property real keyringLooked: 0
    Process {
        id: unlocked
        command: ["bash", Quickshell.shellPath("scripts/keyring/is_unlocked.sh")]
        stderr: StdioCollector {}
        onExited: code => { if (code === 0) KeyringStorage.fetchKeyringData(); }
    }

    property var asked: []           // ids the user wants updated as soon as the keyring gives their links
    function opened(): void {
        const ids = root.asked;
        root.asked = [];
        root.fetch(root.sources.filter(s => ids.includes(s.id)), true);
        root.look();
        root.addWaiting();
    }
    function fetch(list: var, byUser: bool): void {
        const closed = KeyringStorage.loaded ? [] : list.filter(s => !s.file);
        if (closed.length > 0) {
            if (byUser) root.asked = closed.map(s => s.id);
            root.askKeyring(byUser);
        }
        const cals = [];
        for (const s of list) {
            if (root.jobs.concat(root.job ? [root.job] : []).some(j => j.fetch && j.calendars.some(c => c.id === s.id))) continue;
            if (s.file) cals.push({ id: s.id, path: s.file });
            else if (root.links[s.id] && (root.online || byUser)) cals.push({ id: s.id, url: root.links[s.id] });
        }
        if (cals.length > 0) root.start({ fetch: true, calendars: cals });
    }
    function refresh(id: string): void { root.fetch(id === "" ? root.shown : root.sources.filter(s => s.id === id), true); } // "" = all that are on

    function start(job: var): void { root.jobs = root.jobs.concat([job]); root.step(); }
    function step(): void {
        if (root.job || root.jobs.length === 0) return;
        root.job = root.jobs[0];
        root.jobs = root.jobs.slice(1);
        worker.stdinEnabled = true;
        worker.running = true;
    }
    function finished(text: string): void {
        const job = root.job;
        if (!job) return;
        let answer = {};
        try { answer = JSON.parse(text).calendars ?? {}; } catch (e) {}
        if (job.fetch) {
            const t = Object.assign({}, root.tried);
            for (const c of job.calendars) {
                const error = answer[c.id] ? answer[c.id].error : "unknown";
                if (!c.fresh || !error) t[c.id] = { at: Date.now(), error: error }; // a new link that does not work is not taken: the calendar keeps its old one
            }
            root.tried = t;
        }
        root.job = null;
        file.reload();
        job.done?.(answer);
        Qt.callLater(root.step);
    }
    Process {
        id: worker
        command: ["nice", "-n", "10", "python3", Quickshell.shellPath("scripts/calendar/calendars.py")]
        onStarted: {
            const ids = root.sources.map(s => s.id).concat(root.job.calendars.filter(c => c.fresh).map(c => c.id));
            write(JSON.stringify({ fetch: root.job.fetch, keep: ids, calendars: root.job.calendars }));
            stdinEnabled = false;
        }
        stdout: StdioCollector { id: said }
        onExited: root.finished(said.text)
    }
    Timer { // a name server that never answers cannot be stopped from inside
        running: root.busy
        interval: 5 * 60000
        onTriggered: { if (worker.running) worker.running = false; else root.finished(""); }
    }

    // ---------------------------------------------------------------- state in words
    function errorOf(s: var): string {
        if (!s.file && !KeyringStorage.loaded) return root.keyringAsked ? "locked" : "";
        if (!s.file && !root.links[s.id]) return "missing";
        return root.tried[s.id]?.error ?? "";
    }
    function errorText(code: string): string {
        switch (code) {
        case "": return "";
        case "network": return root.online ? Translation.tr("The calendar's server could not be reached. Check the link and your network.") : Translation.tr("There is no network connection.");
        case "slow": return Translation.tr("The calendar's server took too long to answer.");
        case "server": return Translation.tr("The calendar's server has a problem. It is tried again in a few minutes.");
        case "certificate": return Translation.tr("The connection to the server is not safe, so nothing was loaded.");
        case "https": return Translation.tr("Only safe links work: they begin with https:// or webcal://.");
        case "link": return Translation.tr("This link is not valid. Copy it again from the settings of your calendar.");
        case "login": return Translation.tr("The server asks for a password. Use the secret or public address of the calendar.");
        case "notcalendar": return Translation.tr("This is not a calendar. The right link often ends in .ics.");
        case "big": return Translation.tr("This calendar is too big (more than 20 MB).");
        case "file": return Translation.tr("The file can't be read. It may have been moved or deleted.");
        case "missing": return Translation.tr("The link is missing. Enter it again.");
        case "locked": return Translation.tr("The keyring is locked, so the link can't be read.");
        case "twice": return Translation.tr("This calendar is there already.");
        default: return Translation.tr("The calendar could not be read.");
        }
    }

    // ---------------------------------------------------------------- adding and removing (Settings)
    property var waiting: null       // an answer the keyring has to give first: { go, no }
    function addWaiting(): void { const w = root.waiting; root.waiting = null; waitEnd.stop(); w?.go(); }
    Timer { id: waitEnd; interval: 60000; onTriggered: { const w = root.waiting; root.waiting = null; w?.no(); } }
    function withKeyring(go: var, no: var): void {
        if (KeyringStorage.loaded) { go(); return; }
        const before = root.waiting;
        root.waiting = { go: go, no: no };
        waitEnd.restart();
        before?.no(); // there is room for one: the page of the one before must not wait for ever
        root.askKeyring(true);
    }
    function freeTint(): string { return root.tints.find(t => !root.sources.some(s => s.color === t.id))?.id ?? "accent"; }
    // the same address can be written as https://, webcal:// and webcals://
    function hasLink(link: string, except: string): bool {
        const plain = l => l.trim().replace(/^(webcals?|https):\/\//i, "https://");
        return root.sources.some(s => s.id !== except && !s.file && root.links[s.id] && plain(root.links[s.id]) === plain(link));
    }
    // `where`: { link } or { file }; done(error code, "" = added)
    function add(name: string, where: var, color: string, done: var): void {
        const link = (where.link ?? "").trim();
        if (where.file && root.sources.some(s => s.file === where.file)) { done("twice"); return; }
        const id = "c" + Date.now().toString(36) + Math.floor(Math.random() * 46656).toString(36);
        const go = () => root.start({ fetch: true, calendars: [where.file ? { id: id, path: where.file, fresh: true } : { id: id, url: link, fresh: true }], done: answer => {
            const a = answer[id] ?? { error: "unknown" };
            if (a.error) { done(a.error); return; }
            if (!where.file) KeyringStorage.setNestedField(["calendars", id], link);
            const entry = { id: id, name: name.trim() || a.name || Translation.tr("Calendar"), color: color, enabled: true };
            if (where.file) entry.file = where.file;
            Config.options.calendar.sources = root.sources.concat([entry]);
            done("");
        } });
        if (where.file) go(); else root.withKeyring(() => { if (root.hasLink(link, "")) done("twice"); else go(); }, () => done("locked")); // the links are known once the keyring is open
    }
    function relink(id: string, link: string, done: var): void {
        root.withKeyring(() => root.hasLink(link, id) ? done("twice") : root.start({ fetch: true, calendars: [{ id: id, url: link.trim(), fresh: true }], done: answer => {
            const error = answer[id] ? answer[id].error : "unknown";
            if (!error) KeyringStorage.setNestedField(["calendars", id], link.trim());
            done(error);
        } }), () => done("locked"));
    }
    function change(id: string, what: var): void { Config.options.calendar.sources = root.sources.map(s => s.id === id ? Object.assign({}, s, what) : s); root.look(); }
    function remove(id: string): void {
        const link = !root.sources.find(s => s.id === id)?.file;
        Config.options.calendar.sources = root.sources.filter(s => s.id !== id);
        if (link) KeyringStorage.setNestedField(["calendars", id], undefined);
        root.start({ fetch: false, calendars: [] });
    }

    // ---------------------------------------------------------------- a notification before an event
    readonly property int lead: Config.options.calendar.remindBefore
    property var told: null          // key -> start; null until it is read
    FileView {
        id: toldFile
        path: root.any && root.lead > 0 ? `${root.home}/.local/state/nexus/calendar-told.json` : ""
        printErrors: false
        onLoaded: { let t = {}; try { t = JSON.parse(text()) ?? {}; } catch (e) {} root.told = root.told ?? t; root.remind(); }
        onLoadFailed: { root.told = root.told ?? {}; root.remind(); }
    }
    onEventsChanged: root.remind()
    onLeadChanged: root.remind()
    function remind(): void {
        if (root.lead <= 0 || root.told === null || root.events.length === 0) return;
        const now = Date.now(), news = [];
        for (const e of root.events) {
            if (e.start > now + root.lead * 60000 + 1000) break;
            if (!e.allday && e.start > now - 2 * 60000 && !root.told[e.key]) news.push(e); // just begun: the computer slept until now
        }
        if (news.length === 0) return;
        const t = {};
        for (const k in root.told) if (root.told[k] > now - 86400000) t[k] = root.told[k];
        for (const e of news) t[e.key] = e.start;
        root.told = t;
        toldFile.setText(JSON.stringify(t));
        for (const e of news.slice(0, 5)) root.tell(e, now);
        const rest = news.slice(5).map(e => `${root.clock(e.start)} ${e.title}`.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;"));
        if (rest.length > 0) Quickshell.execDetached(["notify-send", "-a", Translation.tr("Calendar"), "-i", "x-office-calendar", "--", Translation.tr("More events: %1").arg(rest.length), rest.join("\n")]);
    }
    function tell(e: var, now: real): void {
        const min = Math.round((e.start - now) / 60000);
        const when = min <= 0 ? Translation.tr("Starts now") : min === 1 ? Translation.tr("In 1 minute") : Translation.tr("In %1 minutes").arg(min);
        const body = [when, root.clock(e.start), e.place].filter(x => x !== "").join(" · ").replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
        // a title is plain text everywhere, but a Text item that guesses must not find a tag in it
        Quickshell.execDetached(["notify-send", "-a", Translation.tr("Calendar"), "-i", "x-office-calendar"].concat(root.canJoin(e) ? ["-h", `string:x-nexus-event:${e.key}`] : [], ["--", e.title.replace(/</g, "‹"), body]));
    }

    IpcHandler {
        target: "calendars"
        function status(): string {
            return JSON.stringify({ busy: root.busy, online: root.online, calendars: root.sources.map(s => ({ name: s.name, on: s.enabled !== false, events: root.saved[s.id]?.events?.length ?? 0,
                updated: root.saved[s.id]?.fetched ? new Date(root.saved[s.id].fetched).toISOString() : "", error: root.errorOf(s) })) });
        }
        function refresh(): string {
            if (!root.any) return "no calendar is on";
            root.refresh("");
            return "ok";
        }
    }
}
