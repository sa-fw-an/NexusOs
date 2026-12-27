pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Wayland
import qs
import qs.services
import qs.modules.common
import "screenTime/usage.js" as Usage
import "../modules/common/store/store.js" as Store

/**
 * Screen time: how long each app was in front, by hour. Off until it is turned on in Settings > Screen time.
 * Nothing polls: the compositor says which window is in front, whether the user is idle and which screens are on, and a timer
 * runs once a minute while something counts. Only app ids and seconds are kept, one file per day in
 * ~/.local/state/nexusos/screentime (folder 0700, files 0600). The arithmetic is in screenTime/usage.js.
 * Ideas from impasto services/ScreenTimeService.qml and iNiR services/ScreenTime.qml (both GPL-3.0).
 */
Singleton {
    id: root

    readonly property var options: Config.options.screenTime
    readonly property bool enabled: Config.ready && root.options.enable
    readonly property var excluded: Array.from(root.options.excluded ?? [])
    readonly property var limits: Array.from(root.options.limits ?? []).filter(l => l?.app && l.minutes > 0)
    // Settings can also run as a program of its own (settings.qml); only the shell counts and writes
    property bool keeper: false
    property bool awakeKnown: false // Idle is there: a binding that creates it would run into itself
    property int revision: 0 // goes up with every change: whoever shows something reads it again
    readonly property string today: Usage.key(DateTime.now)
    readonly property int weekStart: DateTime.calendarLocale.firstDayOfWeek % 7
    readonly property string folder: `${Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state"}/nexusos/screentime`
    // the oldest day that can be shown, "" = none
    readonly property string first: {
        const oldest = Usage.shift(root.today, -root.options.keepDays);
        const day = root.stored.find(d => d >= oldest && d <= root.today) ?? "";
        return day || (root.revision > 0 && root.total(root.today) > 0 ? root.today : "");
    }

    function load() { root.keeper = true; }
    onEnabledChanged: if (root.enabled) { Idle.inhibit; root.awakeKnown = true; }

    // ---------------------------------------------------------------- what is in front
    readonly property string front: {
        const w = root.enabled ? ToplevelManager.activeToplevel : null;
        return w?.activated ? w.appId ?? "" : "";
    }
    // An app that plays while it is in front is being watched, also where it does not tell the compositor (idle inhibit)
    readonly property bool frontPlays: root.front !== "" && Mpris.players.values.some(p => p.isPlaying && (p.desktopEntry ?? "").toLowerCase() === root.front.toLowerCase())
    readonly property bool idle: idleMonitor.isIdle && !root.frontPlays
    readonly property bool away: GlobalStates.screenLocked || root.idle || !HyprlandData.screensOn
    readonly property string wanted: root.keeper && root.enabled && !root.away && !root.excluded.includes(root.front) ? root.front : ""
    onWantedChanged: { root.step(); if (root.wanted === "") root.save(); }

    IdleMonitor {
        id: idleMonitor
        enabled: root.keeper && root.enabled
        timeout: 120
        respectInhibitors: !(root.awakeKnown && Idle.inhibit) // "Keep awake" is for the screen and says nothing about who sits there
    }

    // ---------------------------------------------------------------- counting
    property string counted: ""
    property double since: 0
    ElapsedTimer { id: steady } // stands still while the computer sleeps, unlike the time of day

    function step() {
        const seconds = Usage.used(steady.restart(), 90);
        if (root.counted !== "" && seconds > 0) {
            for (const part of Usage.split(root.since, seconds)) {
                Usage.add(root.dayOf(part.day), root.counted, part.hour, part.seconds);
                root.changed[part.day] = true;
            }
            root.revision++;
        }
        Date.timeZoneUpdated(); // else the engine keeps the time zone it started with
        root.since = Date.now();
        root.counted = root.wanted;
    }
    Timer {
        interval: 60000
        repeat: true
        running: root.counted !== ""
        onTriggered: { root.step(); root.checkLimits(); root.save(); }
    }

    // ---------------------------------------------------------------- the files
    property var days: ({})    // day name => day, as far as they were needed
    property var changed: ({}) // days that are not on the disk yet
    property var queue: []
    property var made: ({})    // files that exist with the right permissions; saving keeps them
    property var sent: ({})    // what was last written, by day: a FileView says nothing when it is given the same text again
    property var stored: []    // names of the days on the disk, oldest first
    property bool busy: false
    property bool clearing: false

    function dayOf(day) {
        if (!root.days[day]) root.read(day);
        return root.days[day];
    }
    // as a signal: a binding that asks for a day would otherwise depend on the reader, which the next day changes
    signal read(string day)
    onRead: day => {
        reader.path = `${root.folder}/${day}.json`;
        root.days[day] = Usage.parse(root.clearing ? "" : reader.text());
    }
    FileView { id: reader; preload: false; blockAllReads: true; printErrors: false }

    function save() {
        for (const day of Object.keys(root.changed)) if (!root.queue.includes(day)) root.queue.push(day);
        root.changed = {};
        root.next();
    }
    function next() {
        if (root.busy || !root.keeper) return;
        if (root.clearing) { if (!clear.running) clear.running = true; return; }
        if (root.queue.length === 0) return;
        root.busy = true;
        const day = root.queue[0];
        if (root.made[day]) root.write(day);
        else make.exec(["sh", "-c", 'umask 077; mkdir -p -- "$1" && chmod 700 -- "$1" && : >> "$1/$2" && chmod 600 -- "$1/$2"', "sh", root.folder, `${day}.json`]);
    }
    function write(day) {
        const text = Usage.text(root.dayOf(day));
        if (root.sent[day] === text) {
            if (!writer.blockWrites) Qt.callLater(root.written, true);
            return;
        }
        root.sent[day] = text;
        writer.path = `${root.folder}/${day}.json`;
        writer.setText(text);
    }
    Timer { interval: 10000; running: root.busy; onTriggered: root.written(false) } // an answer that never comes must not stop the rest
    function written(ok) {
        if (!root.busy) return;
        const day = root.queue.shift();
        root.busy = false;
        if (!ok) {
            console.warn("[ScreenTime] could not write", `${day}.json`);
            root.changed[day] = true; // with the next minute
            root.made = {};
            root.sent = {};
        } else if (!root.stored.includes(day)) root.stored = root.stored.concat([day]).sort();
        root.next();
    }
    Process {
        id: make
        onExited: code => {
            if (code !== 0) { root.written(false); return; }
            const day = root.queue[0];
            root.made[day] = true;
            root.write(day);
        }
    }
    FileView {
        id: writer
        preload: false
        printErrors: false
        onSaved: if (!writer.blockWrites) Qt.callLater(root.written, true)
        onSaveFailed: if (!writer.blockWrites) Qt.callLater(root.written, false)
    }
    // the shell reloads or the session ends
    readonly property var atEnd: () => {
        if (!root.keeper || root.clearing) return;
        root.step();
        writer.blockWrites = true;
        for (const day of new Set(root.queue.concat(Object.keys(root.changed)))) if (root.made[day]) root.write(day);
        writer.blockWrites = false;
    }
    Component.onCompleted: { Store.atEnd.push(root.atEnd); list.running = true; }
    Component.onDestruction: Store.atEnd.splice(Store.atEnd.indexOf(root.atEnd), 1)

    // what is there, and what is too old. Asked at the start and when a new day begins.
    Process {
        id: list
        command: ["sh", "-c", 'cd -- "$1" 2>/dev/null && ls', "sh", root.folder]
        stdout: StdioCollector {
            onStreamFinished: {
                root.stored = text.split("\n").filter(f => f.endsWith(".json")).map(f => f.slice(0, -5)).filter(Usage.isDay).sort();
                root.revision++;
            }
        }
    }
    onTodayChanged: if (root.keeper) list.running = true
    Timer { // not at once: right after the start the clock may still be wrong
        interval: 300000
        running: root.keeper && root.stored.some(d => d < Usage.shift(root.today, -root.options.keepDays))
        onTriggered: {
            const old = root.stored.filter(d => d < Usage.shift(root.today, -root.options.keepDays));
            Quickshell.execDetached(["rm", "-f", "--"].concat(old.map(d => `${root.folder}/${d}.json`)));
            for (const day of old) delete root.days[day];
            root.stored = root.stored.filter(d => !old.includes(d));
        }
    }

    // ---------------------------------------------------------------- what the user asks for
    function ask(...args) { Quickshell.execDetached(["qs", "-c", "nexus", "ipc", "call", "screenTime", ...args]); }

    function deleteAll() {
        if (!root.keeper) root.ask("deleteAll");
        root.step();
        root.clearing = true; // from here on the files count as gone
        root.days = {};
        root.changed = {};
        root.stored = [];
        if (!root.busy) { root.queue = []; root.next(); }
        root.revision++;
    }
    Process {
        id: clear
        command: ["rm", "-rf", "--", root.folder]
        onExited: { root.queue = []; root.made = {}; root.sent = {}; root.stored = []; root.clearing = false; root.save(); }
    }

    // from now on it is not counted, and what was counted goes
    function exclude(app) {
        if (!root.excluded.includes(app)) root.options.excluded = root.excluded.concat([app]);
        root.setLimit(app, 0);
        if (!root.keeper) { root.ask("forget", app); return; }
        root.forget(app);
    }
    function forget(app) {
        root.step();
        for (const day of new Set(root.stored.concat(Object.keys(root.days)))) {
            const d = root.dayOf(day);
            if (!Usage.has(d.apps, app)) continue;
            delete d.apps[app];
            d.told = d.told.filter(a => a !== app);
            root.changed[day] = true;
        }
        root.save();
        root.revision++;
    }
    function include(app) { root.options.excluded = root.excluded.filter(a => a !== app); }

    function limitOf(app) { return root.limits.find(l => l.app === app)?.minutes ?? 0; }
    function setLimit(app, minutes) {
        if (minutes === root.limitOf(app)) return;
        root.options.limits = root.limits.filter(l => l.app !== app).concat(minutes > 0 ? [{ app: app, minutes: minutes }] : []);
        if (!root.keeper) return;
        // a limit that has passed already is no news today
        const d = root.dayOf(Usage.key(new Date())), passed = minutes > 0 && Usage.appSeconds(d, app) >= minutes * 60;
        if (!passed && !d.told.includes(app)) return;
        d.told = d.told.filter(a => a !== app).concat(passed ? [app] : []);
        root.changed[Usage.key(new Date())] = true;
        root.save();
    }
    function checkLimits() {
        const today = Usage.key(new Date()), d = root.dayOf(today);
        for (const l of root.limits) {
            if (d.told.includes(l.app) || root.excluded.includes(l.app) || Usage.appSeconds(d, l.app) < l.minutes * 60) continue;
            d.told.push(l.app);
            root.changed[today] = true;
            Quickshell.execDetached(["notify-send", "-a", "NexusOS", "-i", root.iconOf(l.app) || "appointment-soon", "-h", "string:x-nexus-settings:Screen time", "--",
                Translation.tr("%1 in %2 today").arg(root.duration(l.minutes * 60)).arg(root.nameOf(l.app)), Translation.tr("You have reached the limit you set.")]);
        }
    }

    // ---------------------------------------------------------------- what others show
    function refresh() { if (root.counted !== "") root.step(); } // a view opens: up to the second, not up to the minute
    function report(mode, day, hour = -1) {
        root.revision; // a binding that calls this follows the count
        return Usage.report(root.dayOf, mode, day || root.today, new Date(), root.weekStart, root.first, root.excluded, hour);
    }
    function total(day) { return Usage.total(Usage.hoursOf(root.dayOf(day), root.excluded)); }
    function moved(mode, day, by) { return Usage.shift(day, mode === "week" ? 7 * by : by); }
    function ceiling(most, week) { return Usage.ceiling(most, week); }

    function nameOf(app) {
        if (app === "org.quickshell") return "NexusOS";
        DesktopEntries.applications.values.length; // the lookup alone does not tell a binding when the list is there
        const name = DesktopEntries.heuristicLookup(app)?.name;
        if (name) return name;
        const last = /^[\w-]+(\.[\w-]+)+$/.test(app) ? app.split(".").pop().replace(/([a-z])([A-Z])/g, "$1 $2") : app;
        return last.charAt(0).toUpperCase() + last.slice(1);
    }
    function iconOf(app) { // "" = there is none (the app is gone, or it is this shell)
        const icon = app === "org.quickshell" ? "" : AppSearch.guessIcon(app);
        return icon.startsWith("/") || AppSearch.iconExists(icon) ? icon : "";
    }

    function duration(seconds) { // "3 h 42 min"; a week stays in hours
        const minutes = Math.floor(seconds / 60), h = Math.floor(minutes / 60), m = minutes % 60;
        return h === 0 ? (m === 0 && seconds > 0 ? Translation.tr("under 1 min") : Translation.tr("%1 min").arg(m))
            : m === 0 ? Translation.tr("%1 h").arg(h) : Translation.tr("%1 h %2 min").arg(h).arg(m);
    }
    function compareText(r) {
        const what = Usage.compare(r.total, r.previous, r.mode === "week" ? 900 : 300), by = root.duration(Math.abs(r.total - r.previous));
        if (what === "") return "";
        if (r.mode === "week")
            return r.current ? (what === "same" ? Translation.tr("About the same as last week by now") : (what === "more" ? Translation.tr("%1 more than last week by now") : Translation.tr("%1 less than last week by now")).arg(by))
                : what === "same" ? Translation.tr("About the same as the week before") : (what === "more" ? Translation.tr("%1 more than the week before") : Translation.tr("%1 less than the week before")).arg(by);
        return r.current ? (what === "same" ? Translation.tr("About the same as yesterday by now") : (what === "more" ? Translation.tr("%1 more than yesterday by now") : Translation.tr("%1 less than yesterday by now")).arg(by))
            : what === "same" ? Translation.tr("About the same as the day before") : (what === "more" ? Translation.tr("%1 more than the day before") : Translation.tr("%1 less than the day before")).arg(by);
    }
    function periodText(r) {
        const locale = Qt.locale(), date = d => Usage.dateOf(d);
        if (r.mode === "week") {
            if (r.current) return Translation.tr("This week");
            if (r.days.includes(Usage.shift(root.today, -7))) return Translation.tr("Last week");
            return `${locale.toString(date(r.from), "d MMM")} – ${locale.toString(date(r.to), "d MMM")}`;
        }
        return r.current ? Translation.tr("Today") : r.from === Usage.shift(root.today, -1) ? Translation.tr("Yesterday") : locale.toString(date(r.from), "dddd, d MMMM");
    }
    function dayName(day, format) { return Qt.locale().toString(Usage.dateOf(day), format); }
    readonly property bool twelve: /ap/i.test(Config.options.time.format)
    function hourText(hour) { return Qt.locale().toString(new Date(2000, 0, 1, hour % 24), root.twelve ? "h AP" : "HH:mm"); }

    function summary(mode: string, date: string): string {
        const r = root.report(mode, date);
        return JSON.stringify({ from: r.from, to: r.to, total: Math.round(r.total), previous: Math.round(r.previous), bars: r.bars.map(Math.round),
            apps: r.apps.map(a => ({ app: a.app, name: root.nameOf(a.app), seconds: Math.round(a.seconds) })) });
    }
    IpcHandler {
        target: "screenTime"
        function status(): string {
            return JSON.stringify({ enabled: root.enabled, counting: root.counted, front: root.front, locked: GlobalStates.screenLocked, idle: root.idle,
                screensOn: HyprlandData.screensOn, today: Math.round(root.total(root.today)), days: root.stored.length, first: root.first });
        }
        function today(): string { root.refresh(); return root.summary("day", root.today); }
        function day(date: string): string { return Usage.isDay(date) ? root.summary("day", date) : "not a day: use 2026-01-31"; }
        function week(date: string): string { return Usage.isDay(date) ? root.summary("week", date) : "not a day: use 2026-01-31"; }
        function deleteAll(): void { root.deleteAll(); }
        function forget(app: string): void { root.forget(app); }
    }
}
