// From iNiR by snowarch (https://github.com/snowarch/inir), GPL-3.0-only
// (families/ansi/modules/SystemPane.qml): the processor over time with each of its cores, then the other levels.
import QtQuick
import qs.services
import qs.services.core
import ".."

Pane {
    id: root
    ServiceRef { service: ResourceUsage; active: root.live }
    Machine { id: machine; live: root.live }
    readonly property bool wide: cols >= 44
    readonly property var levels: [
        { name: "cpu", value: ResourceUsage.cpuUsage, note: ResourceUsage.cpuText, hide: wide },
        { name: "mem", value: ResourceUsage.memoryUsedPercentage, note: ResourceUsage.ready ? ResourceUsage.kbToGbString(ResourceUsage.memoryUsed) + (wide ? "/" + ResourceUsage.maxAvailableMemoryString : "") : "--" },
        { name: "swap", value: ResourceUsage.swapUsedPercentage, note: ResourceUsage.ready ? ResourceUsage.kbToGbString(ResourceUsage.swapUsed) : "--", hide: ResourceUsage.swapTotal <= 1 },
        { name: "temp", value: machine.heat / 100, note: machine.heat + "\u00b0", hide: machine.heat <= 0 },
        { name: "bat", value: Battery.percentage, note: Math.round(Battery.percentage * 100) + "%", hide: !Battery.available, cool: true }
    ].filter(l => !l.hide).slice(0, rows)
    readonly property int notes: wide ? 15 : 8
    readonly property int coreCols: wide && machine.cores.length > 0 && rows >= 10 ? (machine.cores.length > 8 ? 25 : 12) : 0
    readonly property int room: rows - levels.length - (rows > 14 ? 1 : 0)
    title: Tui.say(Translation.tr("System"))
    status: wide ? `cpu ${ResourceUsage.cpuText}${machine.heat > 0 ? " " + machine.heat + "\u00b0" : ""}` : ""
    T { visible: root.wide && root.rows >= 14; text: machine.model; width: graph.width; color: Tui.dim }
    Graph {
        id: graph
        visible: root.room >= 2
        y: root.wide && root.rows >= 14 ? 2 * Tui.ch : 0
        width: (root.cols - (root.coreCols > 0 ? root.coreCols + 2 : 0)) * Tui.cw
        height: Math.max(0, root.room * Tui.ch - y)
        values: ResourceUsage.cpuUsageHistory
    }
    Grid {
        visible: root.coreCols > 0
        x: (root.cols - root.coreCols) * Tui.cw
        flow: Grid.TopToBottom
        rows: Math.min(root.room, machine.cores.length > 8 ? Math.ceil(machine.cores.length / 2) : 8)
        columnSpacing: Tui.cw
        Repeater {
            model: root.coreCols > 0 ? Math.min(machine.cores.length, 2 * root.room) : 0
            Row {
                id: core
                required property int index
                spacing: Tui.cw
                T { width: Tui.cw * 2; horizontalAlignment: Text.AlignRight; text: core.index; color: Tui.dim }
                Gauge { width: Tui.cw * 9; value: machine.cores[core.index] ?? 0; hot: true }
            }
        }
    }
    Column {
        anchors.bottom: parent.bottom
        width: parent.width
        Repeater {
            model: root.levels.length
            Item {
                id: level
                required property int index
                readonly property var entry: root.levels[index]
                width: parent.width; height: Tui.ch
                T { text: level.entry?.name ?? ""; color: Tui.soft }
                Gauge { x: Tui.cw * 5; width: Math.max(4, root.cols - 6 - root.notes) * Tui.cw; value: level.entry?.value ?? 0; hot: !level.entry?.cool; tone: Battery.isLowAndNotCharging ? Tui.red : Tui.green }
                T { anchors.right: parent.right; text: level.entry?.note ?? "" }
            }
        }
    }
}
