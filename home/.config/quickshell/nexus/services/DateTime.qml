pragma Singleton
pragma ComponentBehavior: Bound
import qs.modules.common
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Date and time as strings.
 */
Singleton {
    id: root
    property var clock: SystemClock {
        id: clock
        precision: {
            // seconds only when the user asked for them. The lock clock shows h:mm too, so it needs no per-second
            // wakeups either.
            if (Config.options.time.secondPrecision)
                return SystemClock.Seconds;
            return SystemClock.Minutes;
        }
    }
    // Reload-safe copy of the clock. On a hot reload Quickshell sets the OLD engine to
    // "interrupted" when its root is destroyed (generation.cpp:88-90) but deletes the old singletons only later
    // (queued, generation.cpp:95-114). A SystemClock tick that came due during the 2-3 s new-generation load lands in
    // that gap: every binding on clock.date / DateTime.clock.* in a still-alive old singleton re-ran in the
    // interrupted engine, returned undefined and logged "Unable to assign [undefined]" (DateTime, Hyprsunset,
    // Notifications, Weather). A signal handler cannot run in an interrupted engine, so `now` only changes while the
    // generation is alive, and singletons bind to now / hours / minutes instead of to the native clock.
    // Widgets in the shell tree may keep using DateTime.clock: they are destroyed before any event can be delivered.
    property date now: new Date()
    readonly property int hours: root.now.getHours()
    readonly property int minutes: root.now.getMinutes()
    Connections {
        target: clock
        function onDateChanged() {
            Date.timeZoneUpdated(); // else the engine keeps the time zone it started with
            root.now = clock.date;
        }
    }
    Component.onCompleted: root.now = clock.date
    // SystemClock waits for the next minute on a timer that stands still while the computer sleeps, so the time stayed
    // the old one for up to a minute after waking up. Off and on reads it again. Called on wake (LockScreen, "lockFocus").
    function refresh() { clock.enabled = false; clock.enabled = true; }
    readonly property var calendarLocale: {
        const l = Config.options?.calendar.locale ?? "auto";
        return l === "auto" || l === "" ? Qt.locale() : Qt.locale(l.replace("-", "_"));
    }
    property string time: Qt.locale().toString(root.now, Config.options?.time.format ?? "hh:mm") ?? ""
    // for a clock on the screen: `time`, with the seconds when Settings shows them. `time` itself stays without them: it is
    // also read aloud, saved and sent
    readonly property bool showSeconds: Config.options?.time.secondPrecision ?? false
    readonly property string clockFormat: { const f = Config.options?.time.format ?? "hh:mm"; return root.showSeconds ? f.replace("mm", "mm:ss") : f; }
    readonly property string clockTime: Qt.locale().toString(root.now, root.clockFormat)
    readonly property string seconds: String(root.now.getSeconds()).padStart(2, "0")
    property string shortDate: Qt.locale().toString(root.now, Config.options?.time.shortDateFormat ?? "dd/MM") ?? ""
    property string date: Qt.locale().toString(root.now, Config.options?.time.dateWithYearFormat ?? "dd/MM/yyyy") ?? ""
    property string longDate: Qt.locale().toString(root.now, Config.options?.time.dateFormat ?? "dddd, dd/MM") ?? ""
    property string collapsedCalendarFormat: Qt.locale().toString(root.now, "dddd, MMMM dd") ?? ""
    property string uptime: "0h 0m"
    property real uptimeSeconds: 0
    // one duration format for every surface (macOS / Win11 use one formatter): long "5 h 38 min",
    // short "5h 38m"; with days "2 d 5 h" / "2d 5h"
    // a moment ahead, in the OS time format: "14:30", "tomorrow, 08:00", "Friday, 08:00"; from a week on "Fri 22 Jan, 08:00"
    function untilText(ms) {
        root.now; // a text on show says the day anew after midnight
        const d = new Date(ms), day = new Date(); // local calendar days
        const time = Qt.locale().toString(d, Config.options?.time.format ?? "hh:mm");
        if (d.toDateString() === day.toDateString()) return time;
        const year = day.getFullYear();
        day.setDate(day.getDate() + 1);
        if (d.toDateString() === day.toDateString()) return `${Translation.tr("tomorrow")}, ${time}`;
        day.setDate(day.getDate() + 6);
        day.setHours(0, 0, 0, 0);
        return `${d < day ? Qt.locale().dayName(d.getDay(), Locale.LongFormat) : Qt.locale().toString(d, d.getFullYear() === year ? "ddd d MMM" : "ddd d MMM yyyy")}, ${time}`;
    }
    function lengthText(seconds) { // "2 h 5 min", to the nearest minute; nothing for 0 or unknown
        if (!seconds || seconds <= 0) return "";
        const tm = Math.max(1, Math.round(seconds / 60)), h = Math.floor(tm / 60), m = tm % 60; // 59.5 min read "1 h 60 min"
        return h > 0 ? (m > 0 ? `${h} h ${m} min` : `${h} h`) : `${m} min`;
    }
    function formatDuration(s, brief) {
        const d = Math.floor(s / 86400), h = Math.floor((s % 86400) / 3600), m = Math.floor((s % 3600) / 60);
        if (brief) return d > 0 ? `${d}d ${h}h` : h > 0 ? `${h}h ${m}m` : `${m}m`;
        return d > 0 ? `${d} d ${h} h` : h > 0 ? `${h} h ${m} min` : `${m} min`;
    }

    Timer {
        interval: 10
        running: true
        repeat: true
        onTriggered: {
            fileUptime.reload();
            const textUptime = fileUptime.text();
            const uptimeSeconds = Number(textUptime.split(" ")[0] ?? 0);

            root.uptimeSeconds = uptimeSeconds;
            const formatted = root.formatDuration(uptimeSeconds, true);
            uptime = formatted;
            interval = 60000; // minute resolution
        }
    }

    FileView {
        id: fileUptime

        path: "/proc/uptime"
        blockAllReads: true // text() right after reload() would be the reading before it
    }

    // the first letters of a weekday; its narrow name where those are the same for most days (Arabic: the article; Chinese, Hebrew, Vietnamese: the word for "day")
    function dayLetters(day: int, letters: int, locale: var): string {
        const l = locale ?? Qt.locale(), cut = d => l.dayName(d, Locale.ShortFormat).slice(0, letters);
        return [0, 1, 2, 3, 4, 5, 6].filter(d => cut(d) === cut(day)).length > 2 ? l.dayName(day, Locale.NarrowFormat) : cut(day);
    }
}
