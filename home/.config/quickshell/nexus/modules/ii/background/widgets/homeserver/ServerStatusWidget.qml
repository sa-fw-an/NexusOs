import QtQuick
import qs.services
import qs.modules.ii.background.widgets.kit
import qs.modules.ii.background.widgets.tile
import qs.modules.ii.background.widgets.desk.shapes

// Server. S: uptime, load, sessions; M: the same as rows with the services; L: everything.
// CPU, memory and disk usage live in the System widget. Data: HomeServerData, only while on show.
DeskWidget {
    id: root
    type: "serverStatus"
    icon: "dns"
    title: Translation.tr("Server")
    polls: useCookie ? ["server", "resources"] : ["server"] // only the cookie shape has a CPU bubble
    level: d.serverReady ? (issue ? "bad" : "good") : ""
    trailing: !root.small && d.serverReady ? (issue || Translation.tr("All good")) : ""

    readonly property var d: HomeServerData
    readonly property bool ready: d.serverReady
    readonly property string issue: d.sshd !== "active" && d.sshd !== "unknown" ? `SSH ${d.sshd}`
        : d.rdp !== "active" && d.rdp !== "unknown" ? Translation.tr("Remote desktop %1").arg(d.rdp) : ""
    function dot(s) { return s === "active" ? "good" : s === "unknown" || s === "off" ? "off" : (s === "activating" || s === "reloading") ? "warn" : "bad"; }
    function people(n) { return !ready ? "--" : n === 0 ? Translation.tr("Nobody") : Translation.tr("%1 connected").arg(n); }
    readonly property string load: d.load1 >= 0 ? `${d.load1.toFixed(2)} · ${d.load5.toFixed(2)} · ${d.load15.toFixed(2)}` : "--"

    cookie: Component { ServerShape {} }
    body: Component {
        Item {
            Item { // S
                visible: root.small
                anchors.fill: parent
                TileValue {
                    look: root.look
                    size: 26
                    value: root.ready ? DateTime.formatDuration(root.d.uptime, true) : "--"
                }
                KitText { y: 32; text: Translation.tr("uptime"); font.family: root.look.font; font.pixelSize: root.look.caption; color: root.look.sub }
                Column {
                    anchors.bottom: parent.bottom
                    width: parent.width
                    TileRow { look: root.look; implicitHeight: 22; label: Translation.tr("Load"); value: root.d.load1 >= 0 ? root.d.load1.toFixed(2) : "--" }
                    TileRow { look: root.look; implicitHeight: 22; label: Translation.tr("Connected"); value: root.ready ? `${root.d.sshClients + root.d.rdpClients}` : "--" }
                }
            }
            Column { // M, L
                visible: !root.small
                width: parent.width
                readonly property int rh: root.large ? 35 : 26
                TileRow { look: root.look; dots: true; implicitHeight: parent.rh; icon: "schedule"; label: Translation.tr("Uptime"); value: root.ready ? root.d.formatUptime(root.d.uptime) : "--" }
                TileRow { look: root.look; dots: true; implicitHeight: parent.rh; icon: "speed"; label: Translation.tr("Load"); value: root.load }
                TileRow { look: root.look; implicitHeight: parent.rh; icon: "desktop_windows"; label: Translation.tr("Remote desktop"); value: root.people(root.d.rdpClients); level: root.dot(root.d.rdp) }
                TileRow { look: root.look; implicitHeight: parent.rh; icon: "terminal"; label: "SSH"; value: root.people(root.d.sshClients); level: root.dot(root.d.sshd) }
                TileRow { visible: root.large && root.d.cloudflared !== "off"; look: root.look; implicitHeight: parent.rh; icon: "cloud"; label: Translation.tr("Tunnel"); value: root.d.cloudflared === "active" ? Translation.tr("Connected") : root.d.cloudflared === "unknown" ? "--" : Translation.tr("Stopped"); level: root.dot(root.d.cloudflared) }
                TileRow { visible: root.large; look: root.look; dots: true; implicitHeight: parent.rh; icon: "device_thermostat"; label: Translation.tr("Temperature"); value: root.d.cpuTemp > 0 ? `${Math.round(root.d.cpuTemp)} °C` : "--" }
                TileRow { visible: root.large; look: root.look; dots: true; implicitHeight: parent.rh; icon: "hard_drive"; label: Translation.tr("Disk free"); value: root.d.diskTotal > 0 ? root.d.formatBytes(root.d.diskTotal - root.d.diskUsed) : "--" }
                TileRow { visible: root.large; look: root.look; dots: true; implicitHeight: parent.rh; icon: Battery.onAc ? "power" : "battery_android_full"; label: Translation.tr("Power"); value: !Battery.available ? Translation.tr("No battery") : `${Math.round(Battery.percentage * 100)}% · ${Battery.isCharging ? Translation.tr("Charging") : Battery.onAc ? Translation.tr("Plugged in") : Translation.tr("On battery")}` }
            }
        }
    }
}
