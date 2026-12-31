pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Widgets

// a window on its way into the Dock or out of it: its picture flies, the real window is hidden or shown behind it
Item {
    id: fl
    required property var mission
    required property var modelData
    readonly property var f: modelData
    property string dir: "min"
    property real t: 0                 // 0 = the window's place, 1 = the Dock icon
    property int warm: 0
    property bool going: false
    property bool shownReal: false     // the real window has been asked to appear
    // the last frames move the picture by less than two pixels: the real window takes over there, not after a rest
    onTChanged: if (going && dir !== "min" && t < 0.003) showReal()
    function showReal() { if (!shownReal) { shownReal = true; fl.mission.flightLua("reveal", f.addr); } }
    readonly property real bar: f.barH > 0 && !(f.full & 2) && !fl.mission.noBar({ tags: f.tags, class: f.cls, title: f.title }) ? f.barH : 0
    readonly property real fullH: f.h + bar
    readonly property var spot: fl.mission.dockSpot(f, parent.width, parent.height)
    property real tx: spot[0] + spot[2] / 2
    property real ty: spot[1] + spot[3] / 2
    Behavior on tx { enabled: fl.going; Anim { type: Anim.StandardSmall; baseDuration: 140 } }   // the Dock makes room meanwhile
    readonly property real fit: Math.min(1, spot[2] / Math.max(f.w, fullH))
    width: f.w; height: fullH
    x: f.x + (tx - f.w / 2 - f.x) * t
    y: f.y - bar + (ty - fullH / 2 - (f.y - bar)) * t
    scale: 1 + (fit - 1) * t
    opacity: !going ? 0.004 : Math.min(1, Math.max(0, (1 - t) / (f.dir === "min" ? 0.12 : 0.05)))
    Component.onCompleted: { dir = f.dir; t = dir === "min" ? 0 : 1; if (dir !== "min") go(); }
    function go() {
        going = true; shownReal = false;
        if (dir === "min") fl.mission.flightLua("hide", f.addr);
        fly.to = dir === "min" ? 1 : 0;
        fly.restart();
    }
    Connections {
        target: fl.mission
        function onFlightTurn(a, d) {
            if (a !== fl.f.addr || d === fl.dir) return;
            fl.dir = d;
            landed.stop();
            if (fl.going) fl.go();
        }
    }
    // minimize: two frames unseen, the picture must cover the window before that goes. Restore covers nothing and
    // starts on the icon at its size, so it leaves at once (onCompleted); its content arrives on the way
    FrameAnimation { running: still.hasContent && !fl.going; onTriggered: if (++fl.warm >= 2) fl.go() }
    Timer { interval: 160; running: !fl.going; onTriggered: { fl.mission.flightLua(fl.dir === "min" ? "hide" : "reveal", fl.f.addr); fl.mission.flightDone(fl.f); } }
    Anim {
        id: fly
        target: fl; property: "t"; type: Anim.StandardSmall
        baseDuration: fl.dir === "min" ? 300 : 260
        onFinished: { if (fl.dir !== "min") fl.showReal(); landed.restart(); }
    }
    Timer { id: landed; interval: fl.dir === "min" ? 1 : 20; onTriggered: fl.mission.flightDone(fl.f) }   // the real window is drawn under it first
    ClippingRectangle {
        anchors.fill: parent
        radius: fl.f.full ? 0 : fl.f.radius
        color: fl.mission.colBar
        FakeBar { mission: fl.mission; visible: fl.bar > 0; height: fl.bar; width: parent.width; title: fl.f.title; big: (fl.f.full & 1) === 1 }
        WindowShot {
            id: still
            y: fl.bar; width: fl.f.w; height: fl.f.h
            window: fl.mission.toplevelFor(fl.f.addr)
        }
    }
}
