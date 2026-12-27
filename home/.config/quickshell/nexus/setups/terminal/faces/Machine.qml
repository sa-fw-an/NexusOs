import QtQuick
import Quickshell.Io
import qs.services

// What ResourceUsage does not tell: the processor's name, its cores and its heat. Read when ResourceUsage has read, never on its own clock.
Item {
    id: root
    property bool live: false
    property string model: ""
    property var cores: []
    property real heat: 0
    property string sensor: ""
    property var before: []
    FileView {
        path: "/proc/cpuinfo"
        printErrors: false
        onLoaded: root.model = String(text().match(/^model name[^:]*: *(.+)$/m)?.[1] ?? "").replace(/\((R|TM)\)/gi, "").replace(/\s*(CPU|Processor|with .*|\d+-Core|@.*)/g, "").replace(/\s+/g, " ").trim()
    }
    Repeater { // the sensor of the processor among the thermal zones
        model: 12
        Item {
            id: zone
            required property int index
            FileView { path: `/sys/class/thermal/thermal_zone${zone.index}/type`; printErrors: false; onLoaded: if (/x86_pkg_temp|cpu|k10temp|soc/i.test(text())) root.sensor = `/sys/class/thermal/thermal_zone${zone.index}/temp` }
        }
    }
    FileView { id: warm; path: root.sensor; printErrors: false; onLoaded: root.heat = Math.round(parseInt(text()) / 1000) || 0 }
    FileView {
        id: stat
        path: "/proc/stat"
        printErrors: false
        onLoaded: {
            const now = text().split("\n").filter(l => /^cpu\d/.test(l)).map(l => { const n = l.split(/\s+/).slice(1).map(Number); return { all: n.slice(0, 8).reduce((a, b) => a + b, 0), idle: n[3] + n[4] }; });
            if (root.before.length === now.length) root.cores = now.map((c, i) => { const all = c.all - root.before[i].all; return all > 0 ? Math.max(0, 1 - (c.idle - root.before[i].idle) / all) : 0; });
            root.before = now;
        }
    }
    Connections {
        target: ResourceUsage
        enabled: root.live
        function onCpuUsageHistoryChanged() { stat.reload(); if (root.sensor !== "") warm.reload(); }
    }
}
