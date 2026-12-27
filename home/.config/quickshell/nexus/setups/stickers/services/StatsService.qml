pragma Singleton
import QtQuick
import Quickshell.Io
import qs.services as Nexus
import "../theme"

Item {
    id: root
    readonly property bool known: Nexus.ResourceUsage.cpuReady
    readonly property real cpu: root.known ? Nexus.ResourceUsage.cpuUsage * 100 : 0
    readonly property string cpuText: Nexus.ResourceUsage.cpuText
    readonly property bool memoryKnown: Nexus.ResourceUsage.ready
    readonly property real memoryFraction: root.memoryKnown ? Nexus.ResourceUsage.memoryUsedPercentage : 0
    readonly property string memoryText: Nexus.ResourceUsage.memoryText
    readonly property string memoryUsed: root.memoryKnown ? Nexus.ResourceUsage.kbToGbString(Nexus.ResourceUsage.memoryUsed) : "--"
    readonly property string memoryTotal: root.memoryKnown ? Nexus.ResourceUsage.kbToGbString(Nexus.ResourceUsage.memoryTotal) : "--"
    readonly property var cpuHistory: Array.from(Nexus.ResourceUsage.cpuUsageHistory)
    readonly property var memoryHistory: Array.from(Nexus.ResourceUsage.memoryUsageHistory)
    readonly property string uptime: Nexus.DateTime.uptime

    // load and heat are read when the shared readings change, so they add no timer of their own
    property int refCount: 0
    property real load: 0
    property int cores: 0
    property real celsius: 0 // 0 = this computer has no such sensor
    property string sensor: ""
    property int zone: 0
    onRefCountChanged: if (root.refCount === 1) root.read()
    Connections {
        target: Nexus.ResourceUsage
        enabled: root.refCount > 0
        function onMemoryUsageHistoryChanged() { root.read() }
    }
    function read(): void {
        loadFile.reload()
        if (root.sensor !== "") heat.reload()
    }
    FileView {
        id: loadFile
        path: "/proc/loadavg"
        printErrors: false
        onLoaded: root.load = parseFloat(text()) || 0
    }
    FileView {
        path: "/proc/cpuinfo"
        printErrors: false
        onLoaded: root.cores = (text().match(/^processor/gm) ?? []).length
    }
    FileView { // the zone that is the processor itself
        id: kind
        path: `/sys/class/thermal/thermal_zone${root.zone}/type`
        printErrors: false
        onLoaded: {
            if (/x86_pkg_temp|cpu|k10temp|soc/i.test(text())) root.sensor = `/sys/class/thermal/thermal_zone${root.zone}/temp`
            else if (root.zone < 15) Qt.callLater(() => root.zone++) // a new path inside its own handler is dropped
        }
    }
    FileView {
        id: heat
        path: root.sensor
        printErrors: false
        onLoaded: root.celsius = (parseInt(text()) || 0) / 1000
    }
}
