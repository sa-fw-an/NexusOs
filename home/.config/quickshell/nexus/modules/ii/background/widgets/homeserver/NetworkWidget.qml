import QtQuick
import qs.services
import qs.modules.common
import qs.modules.ii.background.widgets.kit
import qs.modules.ii.background.widgets.tile
import qs.modules.ii.background.widgets.desk.shapes

// Network. S: name and live speed; M adds the graph; L adds addresses, internet and the tunnel.
DeskWidget {
    id: root
    type: "network"
    icon: Network.materialSymbol
    title: Network.ethernet ? Translation.tr("Ethernet") : (Network.networkName || Translation.tr("Network"))
    level: !d.netReady ? "" : !d.iface ? "bad" : d.httpCode < 0 ? "off" : d.online ? "good" : "bad"
    trailing: root.small || !d.netReady ? "" : !d.iface ? Translation.tr("Offline") : d.httpCode < 0 ? Translation.tr("Checking…") : d.online ? Translation.tr("Online") : Translation.tr("No internet")
    polls: ["net"]

    readonly property var d: HomeServerData
    readonly property string tunnelHost: Config.options.background.widgets.network.tunnelHostname ?? ""
    readonly property var down: d.rateReady ? d.formatRateShort(d.rxRate).split(" ") : ["--", ""]
    readonly property var up: d.rateReady ? d.formatRateShort(d.txRate).split(" ") : ["--", ""]

    cookie: Component { NetworkShape { tunnelHost: root.tunnelHost } }
    body: Component {
        Item {
            Column {
                id: speeds
                y: root.large ? 0 : (parent.height - height) / 2
                width: root.small ? parent.width : 124
                spacing: 6
                Repeater {
                    model: 2
                    Column {
                        id: sp
                        required property int index
                        KitText {
                            text: sp.index === 0 ? Translation.tr("Download") : Translation.tr("Upload")
                            font.family: root.look.font
                            font.pixelSize: root.look.caption
                            color: root.look.sub
                        }
                        TileValue {
                            look: root.look
                            size: 24
                            value: (sp.index === 0 ? root.down : root.up)[0]
                            unit: (sp.index === 0 ? root.down : root.up)[1]
                            tint: root.d.rateReady ? (sp.index === 0 ? root.look.fg : root.look.fg) : root.look.sub
                        }
                    }
                }
            }
            TileGraph {
                visible: !root.small
                look: root.look
                x: 136
                y: 4
                width: parent.width - x
                height: speeds.height - 4
                values: root.small ? [] : root.d.rxHistory
                values2: root.small ? [] : root.d.txHistory
                fixedMax: 0
                floor: 8000
            }
            Column {
                visible: root.large
                y: speeds.height + 14
                width: parent.width
                readonly property real rh: (parent.height - y) / 5
                TileRow { look: root.look; dots: true; implicitHeight: parent.rh; icon: Network.materialSymbol; label: Translation.tr("Signal"); value: Network.ethernet ? Translation.tr("Cable") : Network.wifiName !== "" ? `${Network.networkStrength}%` : "--" }
                TileRow { look: root.look; dots: true; implicitHeight: parent.rh; icon: "lan"; label: Translation.tr("Local IP"); value: root.d.ip || "--" }
                TileRow { look: root.look; dots: true; implicitHeight: parent.rh; icon: "home"; label: Translation.tr("Host"); value: root.d.hostname ? `${root.d.hostname}.local` : "--" }
                TileRow { look: root.look; implicitHeight: parent.rh; icon: "public"; label: Translation.tr("Internet"); value: root.trailing || "--"; level: root.level || "off" }
                TileRow { visible: root.tunnelHost.length > 0; look: root.look; implicitHeight: parent.rh; icon: "cloud"; label: Translation.tr("Tunnel"); value: root.tunnelHost; level: root.d.cloudflared === "active" ? "good" : root.d.cloudflared === "unknown" ? "off" : "bad" }
            }
        }
    }
}
