import QtQuick
import Quickshell.Services.UPower
import qs.services
import qs.services.server
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.background.widgets
import qs.modules.ii.background.widgets.kit
import qs.modules.ii.background.widgets.desk.cookie

// Server in the clock's language: an 8-sided sine-cookie carrying the uptime, with status bubbles
// orbiting its rim like the clock's date bubbles: services, sessions, load, and (when no other
// widget shows them) CPU and battery. The cookie turns to the error container if a service is down.
Item {
    id: s
    property string skin: "cookie"
    property bool live: true
    readonly property var d: HomeServerData
    readonly property bool svcOk: [d.sshd, d.rdp].every(w => ["active", "off", "unknown"].includes(w))
    readonly property bool known: d.serverReady
    readonly property int up: d.uptime
    readonly property int days: Math.floor(up / 86400)
    readonly property int hours: Math.floor((up % 86400) / 3600)
    readonly property int mins: Math.floor((up % 3600) / 60)
    readonly property int batteryPct: Math.round(Battery.percentage * 100)
    implicitWidth: 268
    implicitHeight: 262

    function enter() { core.enterAt(0); b1.enterAt(1); b2.enterAt(2); b3.enterAt(3); b4.enterAt(4); b5.enterAt(5); }
    function pulse() { core.breathe(); }

    Blob {
        id: core
        x: (s.width - size) / 2
        y: 22
        size: 200
        sides: 8
        value: 0.15
        numeral: !s.known ? "…" : DateTime.formatDuration(s.up, true)
        numeralScale: 0.2
        unit: ""
        label: "uptime"
        fill: s.known && !s.svcOk ? Kit.c.colErrorContainer : Kit.c.colPrimaryContainer
        inkColor: s.known && !s.svcOk ? Kit.c.colOnErrorContainer : Kit.c.colOnPrimaryContainer
        live: s.live
        function breathe() {}
    }
    KitText {
        anchors.horizontalCenter: core.horizontalCenter
        y: core.y + core.height * 0.73
        text: ServerState.host
        font.pixelSize: 12
        color: core.inkColor
    }

    // orbiting status bubbles
    OrbitPlace { cx: core.x + 100; cy: core.y + 100; radius: 104; angle: 215
        RimBubble { id: b1; clickable: false; shape: MaterialShape.Shape.Pentagon; size: 50
            glyph: s.svcOk ? "check" : "priority_high"
            fill: s.svcOk ? Kit.c.colTertiaryContainer : Kit.c.colError
            inkColor: s.svcOk ? Kit.c.colOnTertiaryContainer : Kit.c.colOnError
            tip: `sshd ${s.d.sshd} · nexus-rdp ${s.d.rdp}` } }
    OrbitPlace { cx: core.x + 100; cy: core.y + 100; radius: 106; angle: 325
        RimBubble { id: b2; clickable: false; shape: MaterialShape.Shape.Cookie6Sided; size: 58
            label: `${s.d.rdpClients + s.d.sshClients}`
            caption: s.d.rdpClients > 0 && s.d.sshClients > 0 ? "users" : s.d.rdpClients > 0 ? "RDP" : "SSH"
            fill: Kit.c.colSecondaryContainer; inkColor: Kit.c.colOnSecondaryContainer
            tip: `${s.d.rdpClients} Remote desktop · ${s.d.sshClients} SSH` } }
    OrbitPlace { cx: core.x + 100; cy: core.y + 100; radius: 108; angle: 30
        RimBubble { id: b3; clickable: false; shape: MaterialShape.Shape.Cookie4Sided; size: 58
            label: s.d.load1 >= 0 ? s.d.load1.toFixed(1) : "…"
            caption: "load"
            fill: Kit.c.colSecondaryContainer; inkColor: Kit.c.colOnSecondaryContainer
            tip: s.d.load1 >= 0 ? `load ${s.d.load1.toFixed(2)} / ${s.d.load5.toFixed(2)} / ${s.d.load15.toFixed(2)}` : "" } }
    OrbitPlace { cx: core.x + 100; cy: core.y + 100; radius: 106; angle: 150
        visible: !WidgetRegistry.hasType("charge") && Battery.available
        RimBubble { id: b4; clickable: false; shape: MaterialShape.Shape.Pill; size: 46
            glyph: Battery.isCharging ? "bolt" : !UPower.onBattery ? "power" : Icons.getBatteryIcon(s.batteryPct)
            fill: Kit.c.colTertiaryContainer; inkColor: Kit.c.colOnTertiaryContainer
            tip: `battery ${s.batteryPct} % · ${Battery.isCharging ? "charging" : !UPower.onBattery ? "plugged in" : "on battery"}` } }
    OrbitPlace { cx: core.x + 100; cy: core.y + 100; radius: 110; angle: 90
        visible: !WidgetRegistry.hasType("vitals")
        RimBubble { id: b5; clickable: false; shape: MaterialShape.Shape.Cookie7Sided; size: 58
            label: ResourceUsage.cpuText
            caption: "CPU"
            fill: s.d.cpuTemp > 90 ? Kit.c.colError : Kit.c.colPrimary
            inkColor: s.d.cpuTemp > 90 ? Kit.c.colOnError : Kit.c.colOnPrimary
            tip: `CPU ${ResourceUsage.cpuText} · ${Math.round(s.d.cpuTemp)} °C · RAM ${ResourceUsage.memoryText}` } }
}
