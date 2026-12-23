import QtQuick
import qs
import qs.services
import qs.modules.common
import qs.modules.ii.background.widgets.kit
import qs.modules.ii.background.widgets.tile
import qs.modules.ii.background.widgets.desk.cookie

// System. S: three bars; M: three rings; L: rings + CPU and memory history.
// Data: ResourceUsage and HomeServerData (temperature, disk), only while on show.
DeskWidget {
    id: root
    type: "vitals"
    icon: "monitor_heart"
    title: Translation.tr("System")
    trailing: !root.small && d.cpuTemp > 0 ? `${Math.round(d.cpuTemp)} °C` : ""
    level: d.cpuTemp > 90 ? "bad" : ""
    polls: ["server", "resources"]

    readonly property var d: HomeServerData
    readonly property bool memReady: ResourceUsage.ready
    readonly property bool cpuReady: ResourceUsage.cpuReady
    readonly property bool diskReady: d.diskTotal > 0
    function gb(kb) { return (kb / 1048576).toFixed(1); }
    readonly property var stats: [
        { name: "CPU", ready: cpuReady, value: cpuReady ? ResourceUsage.cpuUsage : 0, tint: look.accent,
          detail: d.load1 >= 0 ? Translation.tr("load %1").arg(d.load1.toFixed(1)) : "--" },
        { name: Translation.tr("Memory"), ready: memReady, value: memReady ? ResourceUsage.memoryUsedPercentage : 0, tint: look.accent,
          detail: memReady ? Translation.tr("%1 GB").arg(gb(ResourceUsage.memoryUsed)) : "--" },
        { name: Translation.tr("Disk"), ready: diskReady, value: diskReady ? d.diskUsed / d.diskTotal : 0, tint: look.accent,
          detail: diskReady ? Translation.tr("%1 GB free").arg(Math.round((d.diskTotal - d.diskUsed) / 1e9)) : "--" }
    ]

    cookie: Component {
        VitalsCookie {
            cpu: ResourceUsage.cpuUsage
            ram: root.stats[1].value
            disk: root.stats[2].value
            temp: root.d.cpuTemp
            cpuKnown: root.cpuReady
            ramKnown: root.memReady
            diskKnown: root.diskReady
        }
    }
    body: Component {
        Item {
            Column { // S
                visible: root.small
                width: parent.width
                spacing: (parent.height - 3 * 26) / 2
                Repeater {
                    model: root.small ? 3 : 0
                    Item {
                        id: line
                        required property int index
                        readonly property var s: root.stats[index]
                        width: parent.width; height: 26
                        TileRow { look: root.look; implicitHeight: 18; label: line.s.name; value: line.s.ready ? `${Math.round(line.s.value * 100)}%` : "--" }
                        TileBar { look: root.look; anchors.bottom: parent.bottom; value: line.s.ready ? line.s.value : 0; tint: line.s.value > 0.9 ? root.look.bad : line.s.tint }
                    }
                }
            }
            Row { // M, L
                id: rings
                visible: !root.small
                width: parent.width
                Repeater {
                    model: root.small ? 0 : 3
                    Item {
                        id: ring
                        required property int index
                        readonly property var s: root.stats[index]
                        width: rings.width / 3; height: 104
                        TileGauge {
                            anchors.horizontalCenter: parent.horizontalCenter
                            look: root.look
                            size: 62
                            label: ring.s.name; detail: ring.s.detail; value: ring.s.value; ready: ring.s.ready
                            tint: ring.s.value > 0.9 ? root.look.bad : ring.s.tint
                        }
                    }
                }
            }
            Column { // L
                visible: root.large
                y: 116
                width: parent.width
                spacing: 10
                Repeater {
                    model: root.large ? 2 : 0
                    Column {
                        id: pane
                        required property int index
                        width: parent.width
                        spacing: 4
                        TileRow {
                            look: root.look
                            implicitHeight: 20
                            label: pane.index === 0 ? "CPU" : Translation.tr("Memory")
                            value: pane.index === 0 ? ResourceUsage.cpuText : root.memReady ? `${root.gb(ResourceUsage.memoryUsed)} / ${root.gb(ResourceUsage.memoryTotal)} GB` : "--"
                        }
                        TileGraph {
                            look: root.look
                            width: parent.width; height: 52
                            values: pane.index === 0 ? ResourceUsage.cpuUsageHistory : ResourceUsage.memoryUsageHistory
                        }
                    }
                }
            }
        }
    }
}
