import QtQuick
import QtQuick.Layouts
import Quickshell.Services.UPower
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.background.widgets
import qs.modules.ii.background.widgets.kit
import qs.modules.ii.background.widgets.desk.shapes

// Server status: uptime, CPU/RAM/disk, services, connected clients, battery.
// Data: HomeServerData (poll.sh server, 5 s, only while visible) + ResourceUsage + Battery.
DeskWidget {
    id: root
    polls: ["server", "resources"]

    readonly property var d: HomeServerData
    function svc(s) { return s === "active" ? "good" : (s === "activating" || s === "reloading") ? "warn" : "bad"; }
    // no redundant text: a running service is just its dot; anything else says what it is
    function svcText(s) { return s === "active" ? "" : s === "unknown" ? "…" : s.charAt(0).toUpperCase() + s.slice(1); }
    readonly property real memUsedGb: ResourceUsage.memoryUsed / (1024 * 1024)
    readonly property real memTotalGb: ResourceUsage.memoryTotal / (1024 * 1024)
    readonly property real diskFrac: d.diskTotal > 0 ? d.diskUsed / d.diskTotal : 0
    readonly property bool allServicesUp: d.sshd === "active" && d.rdp === "active"
    readonly property string svcIssue: [d.sshd !== "active" && d.sshd !== "unknown" ? `SSH ${d.sshd}` : "", d.rdp !== "active" && d.rdp !== "unknown" ? `Remote desktop ${d.rdp}` : ""].filter(x => x).join(" · ")
    readonly property bool onAc: !UPower.onBattery
    readonly property bool vitalsPlaced: WidgetRegistry.hasType("vitals")
    readonly property bool chargePlaced: WidgetRegistry.hasType("charge")
    readonly property int batteryPct: Math.round(Battery.percentage * 100)
    readonly property string batteryText: !Battery.available ? Translation.tr("No battery") // tr, "100%" like the Dashboard, "Fully charged"
        : `${batteryPct}% · ${Battery.isCharging ? Translation.tr("Charging") : onAc ? (UPower.displayDevice?.state === UPowerDeviceState.FullyCharged ? Translation.tr("Fully charged") : Translation.tr("Plugged in")) : Translation.tr("On battery")}`
    readonly property string batteryIcon: Battery.isCharging ? "bolt" : onAc ? "power"
        : batteryPct > 50 ? "battery_android_full" : batteryPct > 20 ? "battery_android_3" : "battery_android_alert"

    Connections {
        target: HomeServerData
        function onServerTickChanged() { if (root.live && root.card) root.card.pulse(); }
    }

    // Cookie skin: shapes floating on the wallpaper like the clock. Ink skin: the retro card.
    readonly property bool useCookie: root.skin !== "ink"
    Loader {
        id: layoutLoader
        sourceComponent: root.useCookie ? cookieLayout : cardLayout
        onLoaded: { root.card = item; item.skin = root.skin; if (root.live) item.enter(); }
    }
    Component {
        id: cardLayout
        HomeCard {
            id: card
            icon: "dns"
            title: Translation.tr("Server")
            subtitle: root.d.serverReady ? Translation.tr("Up %1").arg(root.d.formatUptime(root.d.uptime)) : "…"
            statusText: root.d.serverReady ? (root.allServicesUp ? Translation.tr("All good") : root.svcIssue) : ""
            statusLevel: root.d.serverReady ? (root.allServicesUp ? "good" : "bad") : "off"
            badgeShape: MaterialShape.Shape.Cookie9Sided

            // Vitals already shows the rings: one compact line instead
            HomeRow {
                visible: root.vitalsPlaced
                icon: "speed"; label: Translation.tr("Load")
                value: root.d.load1 >= 0 ? `${root.d.load1.toFixed(2)} · ${root.d.load5.toFixed(2)} · ${root.d.load15.toFixed(2)}` : "…"
                tip: "load average 1 / 5 / 15 min"
                level: root.d.cpuTemp > 90 ? "bad" : root.d.cpuTemp > 80 ? "warn" : "good"
            }
            RowLayout {
                visible: !root.vitalsPlaced
                Layout.fillWidth: true
                Layout.bottomMargin: 10
                spacing: 4
                function enterAt(i) { cpu.enterAt(i); ram.enterAt(i + 1); disk.enterAt(i + 2); }
                HomeStat {
                    id: cpu
                    value: `${Math.round(ResourceUsage.cpuUsage * 100)}%`
                    label: "CPU"
                    sublabel: root.d.cpuTemp > 0 ? `${Math.round(root.d.cpuTemp)} °C` : "…"
                    fraction: ResourceUsage.cpuUsage
                    level: root.d.cpuTemp > 90 ? "bad" : root.d.cpuTemp > 80 ? "warn" : "good"
                    calmShape: MaterialShape.Shape.Cookie9Sided
                    role: "primary"
                }
                HomeStat {
                    id: ram
                    value: `${Math.round(ResourceUsage.memoryUsedPercentage * 100)}%`
                    label: "RAM"
                    sublabel: `${root.memUsedGb.toFixed(1)}/${root.memTotalGb.toFixed(1)} GB`
                    fraction: ResourceUsage.memoryUsedPercentage
                    level: ResourceUsage.memoryUsedPercentage > 0.95 ? "bad" : ResourceUsage.memoryUsedPercentage > 0.85 ? "warn" : "good"
                    calmShape: MaterialShape.Shape.Pill
                    role: "secondary"
                }
                HomeStat {
                    id: disk
                    value: root.d.diskTotal > 0 ? `${Math.round(root.diskFrac * 100)}%` : "…"
                    label: Translation.tr("Disk /")
                    sublabel: root.d.diskTotal > 0 ? `${Math.round(root.d.diskUsed / 1e9)}/${Math.round(root.d.diskTotal / 1e9)} GB` : ""
                    fraction: root.diskFrac
                    level: root.diskFrac > 0.95 ? "bad" : root.diskFrac > 0.85 ? "warn" : "good"
                    calmShape: MaterialShape.Shape.Clover4Leaf
                    role: "tertiary"
                }
            }

            // who is connected: one row, one bubble per client
            HomeRow {
                icon: "group"; label: ""
                tip: "connected remote desktop / SSH sessions"
                value: root.d.serverReady ? Translation.tr("%1 Remote desktop · %2 SSH").arg(root.d.rdpClients).arg(root.d.sshClients) : "…"
                level: (root.d.rdpClients + root.d.sshClients) > 0 ? "good" : "off"
                extra: (root.d.rdpClients + root.d.sshClients) > 0 ? bubbles : null
            }
            Component {
                id: bubbles
                Row {
                    spacing: -5
                    Repeater {
                        model: [...Array(Math.min(root.d.rdpClients, 3)).fill("rdp"), ...Array(Math.min(root.d.sshClients, 3)).fill("ssh")].slice(0, 3)
                        delegate: ShapeIcon {
                            required property var modelData
                            required property int index
                            shape: index % 2 === 0 ? MaterialShape.Shape.Cookie6Sided : MaterialShape.Shape.Cookie4Sided
                            padding: 3
                            iconSize: 13
                            icon: "person"
                            role: modelData === "ssh" ? "secondary" : "primary"
                            scale: 0
                            Component.onCompleted: popIn.start()
                            NumberAnimation on scale { id: popIn; running: false; to: 1; duration: Kit.slow; easing.type: Easing.OutBack; easing.overshoot: 2 }
                        }
                    }
                }
            }
            HomeRow {
                visible: !root.chargePlaced
                icon: root.batteryIcon; label: Translation.tr("Battery")
                value: root.batteryText
                level: !Battery.available ? "" : (root.onAc || Battery.isCharging) ? "good" : root.batteryPct <= 15 ? "bad" : root.batteryPct <= 30 ? "warn" : "good"
            }
        }
    }
    Component {
        id: cookieLayout
        ServerShape { live: root.live }
    }

}
