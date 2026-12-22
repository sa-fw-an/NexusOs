import QtQuick
import Qt5Compat.GraphicalEffects
import Quickshell.Services.UPower
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.ii.background.widgets
import qs.modules.ii.background.widgets.kit
import qs.modules.ii.background.widgets.desk.cookie

// Network in the clock's language: a 14-sided sine-cookie whose edge wave follows throughput
// (rebuilt at most once per 2 s sample, in half-pixel steps), the download rate as its numeral,
// upload / Wi-Fi / tunnel as orbiting bubbles, and the address in a pill below.
Item {
    id: n
    property string skin: "cookie"
    property bool live: true
    property string tunnelHost: ""
    readonly property var d: HomeServerData
    readonly property bool online: !(d.netReady && d.httpCode >= 0) || d.online
    readonly property real total: d.rxRate + d.txRate
    readonly property real activity: Math.min(1, Math.log(1 + total / 1024) / Math.log(1 + 4096)) // 0 .. ~4 MB/s
    function split(bps) {
        const u = ["B/s", "KB/s", "MB/s", "GB/s"]; let i = 0;
        while (bps >= 1000 && i < u.length - 1) { bps /= 1000; i++; }
        return { v: i === 0 || bps >= 100 ? bps.toFixed(0) : bps.toFixed(1), u: u[i] };
    }
    readonly property var rx: split(d.rxRate)
    implicitWidth: 268
    implicitHeight: 262

    function enter() { core.enterAt(0); w1.enterAt(1); w2.enterAt(2); w3.enterAt(3); w4.enterAt(4); }
    function pulse() {}

    Blob {
        id: core
        x: (n.width - size) / 2
        y: 22
        size: 200
        sides: 14
        value: n.activity
        numeral: n.rx.v
        unit: ""
        label: `${n.rx.u} ↓`
        fill: n.online ? Kit.c.colPrimaryContainer : Kit.c.colErrorContainer
        inkColor: n.online ? Kit.c.colOnPrimaryContainer : Kit.c.colOnErrorContainer
        live: n.live
    }
    OrbitPlace { cx: core.x + 100; cy: core.y + 100; radius: 106; angle: 215
        RimBubble { id: w1; clickable: false; shape: MaterialShape.Shape.Pentagon; size: 50
            glyph: Network.materialSymbol
            fill: Kit.c.colTertiaryContainer; inkColor: Kit.c.colOnTertiaryContainer
            tip: Network.ethernet ? "Ethernet" : `${Network.networkName} · ${Network.networkStrength} %` } }
    OrbitPlace { cx: core.x + 100; cy: core.y + 100; radius: 106; angle: 325
        visible: n.tunnelHost.length > 0
        RimBubble { id: w2; clickable: false; shape: MaterialShape.Shape.Cookie6Sided; size: 50
            glyph: n.d.cloudflared === "active" ? "cloud_done" : "cloud_off"
            fill: n.d.cloudflared === "active" ? Kit.c.colSecondaryContainer : Kit.c.colError
            inkColor: n.d.cloudflared === "active" ? Kit.c.colOnSecondaryContainer : Kit.c.colOnError
            tip: `${n.tunnelHost} · tunnel ${n.d.cloudflared}` } }
    OrbitPlace { cx: core.x + 100; cy: core.y + 100; radius: 108; angle: 40
        RimBubble { id: w3; clickable: false; shape: MaterialShape.Shape.Cookie4Sided; size: 58
            label: n.split(n.d.txRate).v
            caption: `↑ ${n.split(n.d.txRate).u}`
            fill: Kit.c.colSecondaryContainer; inkColor: Kit.c.colOnSecondaryContainer
            tip: `upload ${n.d.formatRate(n.d.txRate)}` } }

    // address: a rim bubble (hover for IP and hostname)
    OrbitPlace { cx: core.x + 100; cy: core.y + 100; radius: 108; angle: 140
        RimBubble { id: w4; clickable: false; shape: MaterialShape.Shape.Pill; size: 48
            glyph: "lan"
            fill: Kit.c.colTertiaryContainer; inkColor: Kit.c.colOnTertiaryContainer
            tip: (n.d.ip || "no address") + (n.d.hostname ? ` · ${n.d.hostname}.local` : "") } }
}
