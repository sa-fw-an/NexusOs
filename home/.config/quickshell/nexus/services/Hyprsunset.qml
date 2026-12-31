pragma Singleton

import QtQuick
import qs.modules.common
import Quickshell
import Quickshell.Io
import "../modules/common/sun/SunTimes.js" as Sun
import qs.modules.common.act

/**
 * Simple hyprsunset service with automatic mode.
 * The schedule of hyprsunset's own config file and its control through hyprctl are not reliable, so this service starts and stops it.
 */
Singleton {
    id: root
    signal gammaChangeAttempt()

    readonly property real gammaLowerLimit: 25

    // schedule "sun" = sunset to sunrise (GNOME Night Light), times from SunTimes.js (NOAA)
    // at the time zone's reference city; "custom" = the from / to fields
    readonly property string schedule: Config.options?.light?.night?.schedule ?? "custom"
    property real sunLat: NaN
    property real sunLon: NaN
    property string sunFrom: "" // today's sunset, "HH:mm"
    property string sunTo: ""   // sunrise, "HH:mm"
    property string from: (root.schedule === "sun" && root.sunFrom !== "") ? root.sunFrom : (Config.options?.light?.night?.from ?? "19:00")
    property string to: (root.schedule === "sun" && root.sunTo !== "") ? root.sunTo : (Config.options?.light?.night?.to ?? "06:30")
    property bool sunAsked: false
    property int sunOffset: 0   // of the time zone the place was read for
    function updateSun() {
        if (root.schedule !== "sun" || isNaN(root.sunLat)) return;
        if (new Date().getTimezoneOffset() !== root.sunOffset) { // on a journey: another place, then again
            root.sunOffset = new Date().getTimezoneOffset(); // before the answer: UTC has no place, the last one stays
            sunTzProc.running = true;
        }
        const s = Sun.sunTimes(new Date(), root.sunLat, root.sunLon);
        root.sunFrom = s ? Sun.hhmm(s.sunset) : "";
        root.sunTo = s ? Sun.hhmm(s.sunrise) : "";
    }
    onScheduleChanged: {
        if (root.schedule === "sun" && isNaN(root.sunLat)) sunTzProc.running = true;
        root.updateSun();
    }
    onClockHourChanged: { // a new day moves sunset / sunrise by a minute or two
        if (root.schedule === "sun") sunTzProc.running = true; // a journey from Warsaw to Madrid does not change the offset
        root.updateSun();
        Qt.callLater(root.reEvaluate);
    }
    onFromChanged: Qt.callLater(root.reEvaluate)
    onToChanged: Qt.callLater(root.reEvaluate)
    Process {
        id: sunTzProc
        running: root.schedule === "sun"
        command: ["bash", "-c", Sun.tzCommand]
        stdout: StdioCollector {
            onStreamFinished: {
                const c = Sun.parseTz(this.text);
                root.sunAsked = true;
                if (!c) return;
                root.sunLat = c.lat;
                root.sunLon = c.lon;
                root.sunOffset = new Date().getTimezoneOffset();
                root.updateSun();
            }
        }
    }
    property bool automatic: Config.options?.light?.night?.automatic && (Config?.ready ?? true)
    property int colorTemperature: Config.options?.light?.night?.colorTemperature ?? 5000
    property int defaultColorTemperature: 6000
    property int gamma: 100
    property bool shouldBeOn
    property bool firstEvaluation: true
    property bool temperatureActive: false

    property int fromHour: Number(from.split(":")[0])
    property int fromMinute: Number(from.split(":")[1])
    property int toHour: Number(to.split(":")[0])
    property int toMinute: Number(to.split(":")[1])

    property int clockHour: DateTime.hours // reload-safe copy of the clock, see DateTime.now
    property int clockMinute: DateTime.minutes

    property var manualActive
    property double manualActiveAt: 0

    onClockMinuteChanged: Qt.callLater(root.reEvaluate) // hour and minute change one after the other: look when both are there
    onAutomaticChanged: {
        if (!root.started) return; // the settings are only being read
        root.byHand(undefined);
        root.firstEvaluation = true;
        reEvaluate();
    }
    // A restart of the shell is no new schedule: a choice by hand holds. It is judged by the real times, so those come first
    property bool started: false
    readonly property bool allRead: Config.ready && Persistent.ready && (root.schedule !== "sun" || root.sunAsked)
    onAllReadChanged: Qt.callLater(root.start)
    Component.onCompleted: Qt.callLater(root.start)
    function start() {
        if (root.started || !root.allRead) return;
        root.started = true;
        const hand = Persistent.states.nightLight;
        if (root.automatic && hand.at > 0) { root.manualActive = hand.on; root.manualActiveAt = hand.at; }
        root.firstEvaluation = true;
        root.reEvaluate();
    }
    function byHand(on) { // undefined: the schedule decides again
        root.manualActive = on;
        root.manualActiveAt = on === undefined ? 0 : Date.now();
        Persistent.states.nightLight.on = on === true;
        Persistent.states.nightLight.at = root.manualActiveAt;
    }

    function inBetween(t, from, to) { // `to` is the first minute without it, the same minute switchedSince() ends a choice by hand
        if (from < to) {
            return (t >= from && t < to);
        } else {
            // Wrapped around midnight
            return (t >= from || t < to);
        }
    }

    // did the clock pass one of these minutes of the day between that moment and now (t)?
    function switchedSince(ms, t, edges) {
        if (Date.now() - ms >= 86400000) return true;
        const d = new Date(ms), then = d.getHours() * 60 + d.getMinutes(), gone = (t - then + 1440) % 1440;
        return edges.some(e => { const after = (e - then + 1440) % 1440; return after > 0 && after <= gone; });
    }
    function reEvaluate() {
        if (!root.started) return;
        const t = clockHour * 60 + clockMinute;
        const from = fromHour * 60 + fromMinute;
        const to = toHour * 60 + toMinute;
        // a choice by hand holds until the next time the schedule switches, also when the computer slept through it
        const over = root.manualActive !== undefined && root.switchedSince(root.manualActiveAt, t, [from, to]);
        if (over) root.byHand(undefined);
        root.shouldBeOn = inBetween(t, from, to);
        if (firstEvaluation || over) {
            firstEvaluation = false;
            root.ensureState();
        }
    }

    onShouldBeOnChanged: ensureState()
    function ensureState() {
        if (!root.started || !root.automatic || root.manualActive !== undefined)
            return;
        if (root.shouldBeOn) {
            root.enableTemperature();
        } else {
            root.disableTemperature();
        }
    }

    function load() {
        root.run([]); // starts hyprsunset
        root.ensureState();
    }

    // Set, then read back in the same run: what is shown is what hyprsunset has, not what was asked for. It may still be
    // starting (its socket comes a moment later), so a failed set is tried again for up to 2 seconds.
    property var waiting: null // the newest values, while a run is busy
    function run(values) { // ["temperature 5000", "gamma 80"], [] = only start it
        if (applyProc.running) {
            const kinds = values.map(v => v.split(" ")[0]);
            root.waiting = (root.waiting ?? []).filter(v => !kinds.includes(v.split(" ")[0])).concat(values);
            return;
        }
        applyProc.command = ["bash", "-c", `pidof -q hyprsunset || setsid -f hyprsunset >/dev/null 2>&1
for ((i = 0; i < 20; i++)); do [[ $(hyprctl hyprsunset temperature 2>/dev/null) =~ ^[0-9] ]] && break; sleep 0.1; done
for v in "$@"; do hyprctl hyprsunset $v >/dev/null 2>&1; done
hyprctl hyprsunset temperature 2>/dev/null`, "nightlight"].concat(values);
        applyProc.running = true;
    }
    Process {
        id: applyProc
        stdout: StdioCollector { onStreamFinished: if (!root.waiting) root.readTemperature(text) }
        onRunningChanged: if (!running && root.waiting) { const v = root.waiting; root.waiting = null; Qt.callLater(root.run, v); }
    }
    property bool asked: false // by a click, not by the schedule: only then a failure is said
    function readTemperature(text) {
        const t = parseInt(text); // no number: hyprsunset is not there, so nothing is tinted
        root.temperatureActive = !isNaN(t) && t !== root.defaultColorTemperature;
        if (!root.asked) return;
        root.asked = false;
        if (isNaN(t)) // off and not there: that is what was asked for
            { if (root.manualActive) Act.say(Translation.tr("Night light did not turn on"), Translation.tr("Its program, hyprsunset, isn't installed or didn't start.")); }
        else if (t !== (root.manualActive ? root.colorTemperature : root.defaultColorTemperature))
            Act.say(root.manualActive ? Translation.tr("Night light did not turn on") : Translation.tr("Night light did not turn off"), Translation.tr("The screen kept its colour. Try once more."));
    }

    function enableTemperature() {
        root.temperatureActive = true;
        root.run([`temperature ${root.colorTemperature}`]);
    }

    function disableTemperature() {
        root.temperatureActive = false;
        root.run([`temperature ${root.defaultColorTemperature}`]);
    }

    function setGamma(gamma) {
        root.gamma = Math.max(root.gammaLowerLimit, Math.min(100, gamma));
        root.gammaChangeAttempt();
        root.run([`gamma ${root.gamma}`]);
    }

    function fetchState() {
        fetchProc.running = true;
    }

    Process {
        id: fetchProc
        running: true
        command: ["hyprctl", "hyprsunset", "temperature"]
        stdout: StdioCollector {
            onStreamFinished: if (!applyProc.running) root.readTemperature(text) // else the run reads it back itself
        }
    }

    // hyprsunset keeps running across a shell reload: a dimmed screen must stay adjustable
    Process {
        running: true
        command: ["hyprctl", "hyprsunset", "gamma"]
        stdout: StdioCollector {
            onStreamFinished: {
                const g = parseFloat(text);
                if (g > 0 && g <= 100) root.gamma = Math.round(g);
            }
        }
    }

    function toggleTemperature(active = undefined) {
        // from what the switch shows: after a failed "on" the next click tries "on" again
        root.byHand(active !== undefined ? active : !root.temperatureActive);
        root.asked = true;
        if (root.manualActive) {
            root.enableTemperature();
        } else {
            root.disableTemperature();
        }
    }

    // Change temp
    Connections {
        target: Config.options.light.night
        function onColorTemperatureChanged() {
            if (!root.temperatureActive) return;
            root.run([`temperature ${Config.options.light.night.colorTemperature}`]);
        }
    }
}