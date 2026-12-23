pragma Singleton
pragma ComponentBehavior: Bound

import qs.modules.common
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower

/**
 * Simple polled resource usage service with RAM, Swap, and CPU usage.
 *
 * NexusOS: reference-counted (Caelestia ServiceRef / DMS refCount pattern, see CREDITS.md). It polls
 * only while a visible consumer holds a reference (`ServiceRef { service: ResourceUsage; active: ... }`)
 * and some screen is on; the bar's Resources group, the desktop Vitals/Server widgets (DeskWidget
 * polls "resources"), the dashboard and the overlay hold one. Interval doubles in power-saver.
 */
Singleton {
    id: root
    property int refCount: 0
    readonly property bool active: root.refCount > 0 && HyprlandData.screensOn
    // No reading yet, or the last one is old (screen off, a read that never came back): `ready` / `cpuReady` are false
    // and every view shows "--" and an empty gauge, never the start values (DankMaterialShell DgopService: "--").
    property bool ready: false
    property bool cpuReady: false
    property int staleAfter: 10000
    property double lastRead: 0
    readonly property string memoryText: root.percentText(root.memoryUsedPercentage, root.ready)
    readonly property string swapText: root.percentText(root.swapUsedPercentage, root.ready)
    readonly property string cpuText: root.percentText(root.cpuUsage, root.cpuReady)
    function percentText(value: real, known: bool): string { return known ? `${Math.round(value * 100)}%` : "--"; }
    // the files read (the test in ~/.local/share/nexus-tests/resources points these at its own)
    property string memoryPath: "/proc/meminfo"
    property string cpuPath: "/proc/stat"

	property real memoryTotal: 1
	property real memoryFree: 1
	property real memoryUsed: memoryTotal - memoryFree
    property real memoryUsedPercentage: memoryUsed / memoryTotal
    property real swapTotal: 1
	property real swapFree: 1
	property real swapUsed: swapTotal - swapFree
    property real swapUsedPercentage: swapTotal > 0 ? (swapUsed / swapTotal) : 0
    property real cpuUsage: 0
    property var previousCpuStats

    property string maxAvailableMemoryString: kbToGbString(ResourceUsage.memoryTotal)
    property string maxAvailableSwapString: kbToGbString(ResourceUsage.swapTotal)
    property string maxAvailableCpuString: "--"

    readonly property int historyLength: Config?.options.resources.historyLength ?? 60
    property list<real> cpuUsageHistory: []
    property list<real> memoryUsageHistory: []
    property list<real> swapUsageHistory: []

    function kbToGbString(kb) {
        return (kb / (1024 * 1024)).toFixed(1) + " GB";
    }

    function updateMemoryUsageHistory() {
        memoryUsageHistory = [...memoryUsageHistory, memoryUsedPercentage]
        if (memoryUsageHistory.length > historyLength) {
            memoryUsageHistory.shift()
        }
    }
    function updateSwapUsageHistory() {
        swapUsageHistory = [...swapUsageHistory, swapUsedPercentage]
        if (swapUsageHistory.length > historyLength) {
            swapUsageHistory.shift()
        }
    }
    function updateCpuUsageHistory() {
        cpuUsageHistory = [...cpuUsageHistory, cpuUsage]
        if (cpuUsageHistory.length > historyLength) {
            cpuUsageHistory.shift()
        }
    }
    function updateHistories() {
        updateMemoryUsageHistory()
        updateSwapUsageHistory()
        updateCpuUsageHistory()
    }

    function sample() {
        if ((root.ready || root.cpuReady) && Date.now() - root.lastRead > root.staleAfter) root.forget();
        fileMeminfo.reload()
        fileStat.reload()
    }
    function forget() {
        root.ready = false;
        root.cpuReady = false;
        root.previousCpuStats = null;
    }
    function parseMemory(text) {
        const kb = name => { const m = text.match(new RegExp(`^${name}: *(\\d+)`, "m")); return m ? Number(m[1]) : NaN; };
        const total = kb("MemTotal"), available = kb("MemAvailable");
        if (!(total > 0) || isNaN(available)) return;
        memoryTotal = total;
        memoryFree = available;
        swapTotal = kb("SwapTotal") || 0;
        swapFree = kb("SwapFree") || 0;
        root.lastRead = Date.now();
        root.ready = true;
    }
    property int primeTries: 0
    function parseCpu(text) {
        const cpuLine = text.match(/^cpu\s+(\d+)\s+(\d+)\s+(\d+)\s+(\d+)\s+(\d+)\s+(\d+)\s+(\d+)/)
        if (!cpuLine) return;
        const stats = cpuLine.slice(1).map(Number)
        const total = stats.reduce((a, b) => a + b, 0)
        const idle = stats[3]
        const now = Date.now();

        // a CPU delta across a pause would average the whole pause: re-prime after one
        const before = previousCpuStats;
        const fresh = before && now - before.t < pollTimer.interval * 2 + 1000 && total > before.total;
        if (fresh) {
            cpuUsage = 1 - (idle - before.idle) / (total - before.total);
            root.cpuReady = true;
            root.primeTries = 0;
            root.updateHistories();
        } else if (root.primeTries < 5) { // the first read only primes the counters: the real one follows shortly
            root.primeTries++;
            primeTimer.restart();
        }
        previousCpuStats = { total, idle, t: now }
    }
    onActiveChanged: {
        if (root.active) { staleTimer.stop(); root.primeTries = 0; }
        else staleTimer.restart(); // a wake this shell has not seen yet must not show last night's numbers
    }
    Timer { id: staleTimer; interval: root.staleAfter; onTriggered: if (!root.active) root.forget() }

	Timer {
        id: pollTimer
        readonly property int baseInterval: Config.options?.resources?.updateInterval ?? 3000
		interval: PowerProfiles.profile === PowerProfile.PowerSaver ? baseInterval * 2 : baseInterval
        running: root.active
        repeat: true
        triggeredOnStart: true
		onTriggered: root.sample()
	}
    Timer {
        id: primeTimer
        interval: 300
        onTriggered: if (root.active) root.sample()
    }

    // reload() is asynchronous: parse when the text is there, not right after asking for it
	FileView { id: fileMeminfo; path: root.memoryPath; printErrors: false; onLoaded: if (root.active) root.parseMemory(text()) }
    FileView { id: fileStat; path: root.cpuPath; printErrors: false; onLoaded: if (root.active) root.parseCpu(text()) }

    // the max clock straight from sysfs (kHz), in-process; was bash + lscpu + grep + awk on every
    // shell start / reload for one label. Missing / unreadable file = "--" (as r3-edge's lscpu guard)
    FileView {
        path: "/sys/devices/system/cpu/cpu0/cpufreq/cpuinfo_max_freq"
        printErrors: false
        onLoaded: {
            const khz = parseFloat(text());
            root.maxAvailableCpuString = isNaN(khz) || khz <= 0 ? "--" : (khz / 1000000).toFixed(0) + " GHz";
        }
    }
}
