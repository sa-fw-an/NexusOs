import QtQuick
import QtQuick.Layouts
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.background.widgets.kit
import qs.modules.ii.background.widgets.desk.cookie
import qs.modules.ii.background.widgets.desk.panes

// Vitals: CPU / RAM / disk as rings around cookies. The CPU cookie warms toward the error colour
// with package temperature. Data: ResourceUsage + HomeServerData (temp, disk; 5 s while visible).
DeskWidget {
    id: root
    polls: graphs ? ["server", "net", "resources"] : ["server", "resources"]
    layoutSizes: ["g"]
    readonly property bool graphs: sizeName === "g"

    readonly property var d: HomeServerData
    readonly property real heat: Math.max(0, Math.min(1, (d.cpuTemp - 55) / 35)) // 55 °C cool .. 90 °C hot
    // above 90 °C the CPU dial is plainly the error colour
    readonly property color cpuTint: d.cpuTemp > 90 ? Kit.c.colError : Kit.mix(Kit.c.colError, Kit.accent("primary"), heat * 0.7)
    readonly property real diskFrac: d.diskTotal > 0 ? d.diskUsed / d.diskTotal : 0

    // Cookie skin: shapes floating on the wallpaper like the clock. Ink skin / alternate sizes: a card.
    readonly property bool useCookie: root.skin !== "ink" && !root.graphs
    Loader {
        id: layoutLoader
        sourceComponent: root.useCookie ? cookieLayout : cardLayout
        onLoaded: { root.card = item; item.skin = root.skin; if (root.live) item.enter(); }
    }
    Component {
        id: cardLayout
        HomeCard {
            id: card
            icon: "monitor_heart"
            title: Translation.tr("Vitals")
            subtitle: `${(ResourceUsage.memoryTotal / 1048576).toFixed(0)} GB memory` + (root.d.diskTotal > 0 ? ` · ${Math.round(root.d.diskTotal / 1e9)} GB disk` : "")
            badgeShape: MaterialShape.Shape.Cookie12Sided
            statusLevel: root.d.cpuTemp > 90 ? "bad" : ""
            contentWidth: root.graphs ? 420 : 276

            RowLayout {
                visible: !root.graphs
                Layout.fillWidth: true
                spacing: 0
                function enterAt(i) { r1.enterAt(i); r2.enterAt(i + 1); r3.enterAt(i + 2); }
                VitalRing { id: r1; label: "CPU"; value: ResourceUsage.cpuUsage; tint: root.cpuTint; shape: MaterialShape.Shape.Cookie9Sided; sub: root.d.cpuTemp > 0 ? `${Math.round(root.d.cpuTemp)}°` : "" }
                VitalRing { id: r2; label: "RAM"; value: ResourceUsage.memoryUsedPercentage; tint: Kit.accent("secondary"); shape: MaterialShape.Shape.Cookie7Sided; sub: `${(ResourceUsage.memoryUsed / 1048576).toFixed(1)} GB` }
                VitalRing { id: r3; label: Translation.tr("Disk"); value: root.diskFrac; tint: Kit.accent("tertiary"); shape: MaterialShape.Shape.Cookie6Sided; sub: root.d.diskTotal > 0 ? Translation.tr("%1 GB free").arg(Math.round((root.d.diskTotal - root.d.diskUsed) / 1e9)) : "" }
            }

            // "Graphs" size: btop-like history panes in the card language
            HistoryPane {
                visible: root.graphs
                label: "CPU"
                valueText: `${Math.round(ResourceUsage.cpuUsage * 100)} %` + (root.d.cpuTemp > 0 ? ` · ${Math.round(root.d.cpuTemp)} °C` : "")
                values: root.graphs ? ResourceUsage.cpuUsageHistory : []
                slots: 60
                color: root.cpuTint
            }
            HistoryPane {
                visible: root.graphs
                Layout.topMargin: 8
                label: Translation.tr("Memory")
                valueText: `${(ResourceUsage.memoryUsed / 1048576).toFixed(1)} / ${(ResourceUsage.memoryTotal / 1048576).toFixed(1)} GB`
                values: root.graphs ? ResourceUsage.memoryUsageHistory : []
                slots: 60
                color: Kit.accent("secondary")
            }
            HistoryPane {
                visible: root.graphs
                Layout.topMargin: 8
                label: Translation.tr("Network")
                valueText: `↓ ${root.d.formatRate(root.d.rxRate)}  ↑ ${root.d.formatRate(root.d.txRate)}`
                values: root.graphs ? root.d.rxHistory : []
                values2: root.graphs ? root.d.txHistory : []
                fixedMax: 0
                floor: 8000
                slots: 60
                color: Kit.accent("tertiary")
                color2: Kit.accent("primary")
            }
        }
    }
    Component {
        id: cookieLayout
        VitalsCookie {
            live: root.live
            cpu: ResourceUsage.cpuUsage
            ram: ResourceUsage.memoryUsedPercentage
            disk: root.diskFrac
            temp: root.d.cpuTemp
        }
    }

}