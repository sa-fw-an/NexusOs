import QtQuick
import QtQuick.Layouts
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.background.widgets.kit
import qs.modules.ii.background.widgets.desk.shapes

// Network: Wi-Fi, live speeds + sparkline, local IP, internet + tunnel status.
// Data: HomeServerData (/proc/net/dev every 2 s in-process; poll.sh net every 10 s,
// internet check every 60 s; only while visible) + the shell's Network service for SSID/signal.
DeskWidget {
    id: root
    polls: ["net"]

    readonly property var d: HomeServerData
    readonly property string tunnelHost: Config.options.background.widgets.network.tunnelHostname ?? ""
    readonly property bool linkUp: Network.wifiStatus === "connected" || Network.ethernet
    readonly property bool checked: d.netReady && d.httpCode >= 0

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
            icon: Network.materialSymbol
            title: Translation.tr("Network")
            subtitle: Network.ethernet ? "Ethernet" : root.linkUp ? `${Network.networkName} · ${Network.networkStrength} %` : "Not connected"
            statusText: !root.checked ? "" : root.d.online ? "Online" : "Offline"
            statusLevel: !root.checked ? "off" : root.d.online ? "good" : "bad"
            badgeShape: MaterialShape.Shape.Cookie7Sided

            // speed hero: pill-ish container with big numbers and the sparkline
            Rectangle {
                id: hero
                Layout.fillWidth: true
                Layout.bottomMargin: 10
                implicitHeight: heroCol.implicitHeight + 24
                readonly property bool ink: root.skin === "ink"
                property string skin: "cookie"
                radius: ink ? 0 : 12
                color: ink ? "transparent" : Kit.well
                border.width: ink ? 1 : 0
                border.color: Kit.ink
                transform: Translate { id: heroShift; y: 0 }
                function enterAt(i) { heroEnter.restart(); }
                ParallelAnimation {
                    id: heroEnter
                    NumberAnimation { target: hero; property: "opacity"; from: 0; to: 1; duration: Kit.med; easing.type: Easing.OutCubic }
                    NumberAnimation { target: heroShift; property: "y"; from: 8; to: 0; duration: Kit.slow; easing.type: Easing.OutCubic }
                }

                ColumnLayout {
                    id: heroCol
                    anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
                    spacing: 8
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        ShapeIcon {
                            visible: !hero.ink
                            shape: MaterialShape.Shape.Cookie4Sided
                            padding: 4
                            iconSize: Appearance.font.pixelSize.normal
                            icon: "arrow_downward"
                            role: "primary"
                        }
                        MorphText {
                            Layout.fillWidth: true
                            text: (hero.ink ? "↓ " : "") + root.d.formatRate(root.d.rxRate)
                            font.family: hero.ink ? Kit.fontMono : Kit.fontNum
                            font.pixelSize: Appearance.font.pixelSize.huge
                            font.weight: Font.Medium
                            font.features: ({ "tnum": 1 })
                            color: hero.ink ? Kit.ink : Kit.text
                        }
                        ShapeIcon {
                            visible: !hero.ink
                            shape: MaterialShape.Shape.Cookie4Sided
                            padding: 3
                            iconSize: Appearance.font.pixelSize.small
                            icon: "arrow_upward"
                            role: "tertiary"
                        }
                        MorphText {
                            text: (hero.ink ? "↑ " : "") + root.d.formatRate(root.d.txRate)
                            font.family: hero.ink ? Kit.fontMono : Kit.fontNum
                            font.pixelSize: Appearance.font.pixelSize.normal
                            font.features: ({ "tnum": 1 })
                            color: hero.ink ? Kit.ink : Kit.subtext
                        }
                    }
                    Canvas {
                        id: spark
                        Layout.fillWidth: true
                        implicitHeight: 48
                        readonly property bool ink: hero.ink
                        readonly property color colRx: ink ? Kit.ink : Kit.c.colPrimary
                        readonly property color colTx: ink ? Kit.ink : Kit.c.colTertiary
                        onInkChanged: requestPaint()
                        onColRxChanged: requestPaint()
                        onColTxChanged: requestPaint()
                        onWidthChanged: requestPaint()
                        Connections {
                            target: HomeServerData
                            function onRxHistoryChanged() { spark.requestPaint(); }
                        }
                        onPaint: {
                            const ctx = getContext("2d");
                            ctx.reset();
                            const w = width, h = height;
                            const rx = HomeServerData.rxHistory, tx = HomeServerData.txHistory;
                            // faint baseline + two grid lines
                            ctx.strokeStyle = Qt.alpha(ink ? Kit.ink : Kit.text, ink ? 0.35 : 0.10);
                            ctx.lineWidth = 1;
                            ctx.setLineDash(ink ? [] : [2, 4]);
                            for (const f of [1 / 3, 2 / 3]) { ctx.beginPath(); ctx.moveTo(0, Math.round(h * f) + 0.5); ctx.lineTo(w, Math.round(h * f) + 0.5); ctx.stroke(); }
                            ctx.setLineDash([]);
                            ctx.beginPath(); ctx.moveTo(0, h - 0.5); ctx.lineTo(w, h - 0.5); ctx.stroke();
                            const n = rx.length;
                            if (n < 1) return;
                            // auto-scale to the recent max with an 8 KB/s floor (idle chatter still shows)
                            let max = 8000;
                            for (let i = 0; i < n; i++) max = Math.max(max, rx[i], tx[i] ?? 0);
                            max *= 1.15;
                            const yOf = v => h - 1 - (v / max) * (h - 4);
                            if (ink) { // chunky bars across the full width
                                const slots = HomeServerData.historyLength;
                                const bw = w / slots;
                                const off = slots - n;
                                ctx.fillStyle = colRx;
                                for (let i = 0; i < n; i++) {
                                    const y = Math.min(h - 3, yOf(rx[i]));
                                    ctx.fillRect(Math.floor((off + i) * bw) + 1, y, Math.max(1, Math.floor(bw) - 1), h - y);
                                }
                                ctx.strokeStyle = colTx; ctx.lineWidth = 1; ctx.setLineDash([2, 2]);
                                ctx.beginPath();
                                for (let i = 0; i < n; i++) { const x = (off + i + 0.5) * bw, y = yOf(tx[i] ?? 0); i === 0 ? ctx.moveTo(x, y) : ctx.lineTo(x, y); }
                                ctx.stroke(); ctx.setLineDash([]);
                                return;
                            }
                            // cookie: smooth area + line spanning the whole width
                            const step = n > 1 ? w / (n - 1) : w;
                            const path = arr => {
                                ctx.beginPath();
                                ctx.moveTo(0, yOf(arr[0] ?? 0));
                                if (n === 1) { ctx.lineTo(w, yOf(arr[0] ?? 0)); return; }
                                for (let i = 1; i < n; i++) {
                                    const xa = (i - 1) * step, xb = i * step, xm = (xa + xb) / 2;
                                    ctx.bezierCurveTo(xm, yOf(arr[i - 1] ?? 0), xm, yOf(arr[i] ?? 0), xb, yOf(arr[i] ?? 0));
                                }
                            };
                            path(rx);
                            ctx.lineTo(w, h); ctx.lineTo(0, h); ctx.closePath();
                            ctx.fillStyle = Qt.alpha(colRx, 0.20);
                            ctx.fill();
                            ctx.lineCap = "round"; ctx.lineJoin = "round";
                            path(rx); ctx.strokeStyle = colRx; ctx.lineWidth = 2; ctx.stroke();
                            path(tx); ctx.strokeStyle = colTx; ctx.lineWidth = 1.5; ctx.stroke();
                        }
                    }
                }
            }

            HomeRow {
                icon: "router"; label: Translation.tr("Local IP")
                value: root.d.ip || "—"
            }
            HomeRow {
                icon: "home"; label: Translation.tr("Host")
                value: root.d.hostname ? `${root.d.hostname}.local` : "…"
            }
            HomeRow {
                visible: root.tunnelHost.length > 0
                icon: "cloud"; label: Translation.tr("Tunnel")
                value: root.tunnelHost
                level: root.d.cloudflared === "active" ? "good" : root.d.cloudflared === "unknown" ? "off" : "bad"
            }
        }
    }
    Component {
        id: cookieLayout
        NetworkShape { live: root.live; tunnelHost: root.tunnelHost }
    }

}
