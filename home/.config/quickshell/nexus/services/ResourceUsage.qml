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
	property real memoryTotal: 1
	property real memoryFree: 0
	property real memoryUsed: memoryTotal - memoryFree
    property real memoryUsedPercentage: memoryUsed / memoryTotal
    property real swapTotal: 1
	property real swapFree: 0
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
        // Reload files
        fileMeminfo.reload()
        fileStat.reload()

        // Parse memory and swap usage
        const textMeminfo = fileMeminfo.text()
        memoryTotal = Number(textMeminfo.match(/MemTotal: *(\d+)/)?.[1] ?? 1)
        memoryFree = Number(textMeminfo.match(/MemAvailable: *(\d+)/)?.[1] ?? 0)
        swapTotal = Number(textMeminfo.match(/SwapTotal: *(\d+)/)?.[1] ?? 1)
        swapFree = Number(textMeminfo.match(/SwapFree: *(\d+)/)?.[1] ?? 0)

        // Parse CPU usage
        const textStat = fileStat.text()
        const cpuLine = textStat.match(/^cpu\s+(\d+)\s+(\d+)\s+(\d+)\s+(\d+)\s+(\d+)\s+(\d+)\s+(\d+)/)
        if (cpuLine) {
            const stats = cpuLine.slice(1).map(Number)
            const total = stats.reduce((a, b) => a + b, 0)
            const idle = stats[3]

            // a CPU delta across a pause would average the whole pause: re-prime after one
            const fresh = previousCpuStats && (Date.now() - previousCpuStats.t) < pollTimer.interval * 2 + 1000
            if (fresh) {
                const totalDiff = total - previousCpuStats.total
                const idleDiff = idle - previousCpuStats.idle
                cpuUsage = totalDiff > 0 ? (1 - idleDiff / totalDiff) : 0
                root.updateHistories()
            }

            previousCpuStats = { total, idle, t: Date.now() }
            return !!fresh
        }
        return true
    }

	Timer {
        id: pollTimer
        readonly property int baseInterval: Config.options?.resources?.updateInterval ?? 3000
		interval: PowerProfiles.profile === PowerProfile.PowerSaver ? baseInterval * 2 : baseInterval
        running: root.active
        repeat: true
        triggeredOnStart: true
		onTriggered: {
            // the first sample only primes the CPU counters: take the real one shortly after
            if (!root.sample()) primeTimer.restart()
        }
	}
    Timer {
        id: primeTimer
        interval: 500
        onTriggered: if (root.active) root.sample()
    }

	FileView { id: fileMeminfo; path: "/proc/meminfo" }
    FileView { id: fileStat; path: "/proc/stat" }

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
