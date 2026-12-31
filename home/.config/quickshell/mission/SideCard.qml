pragma ComponentBehavior: Bound

import QtQuick

Item {
    id: sc
    required property var mission
    required property string modelData
    property var gridMap: ({})
    property var m: null
    readonly property var cl: sc.mission.byAddr[modelData] ?? ({ at: [0, 0], size: [1, 1], title: "", class: "", fullscreen: 0 })
    readonly property bool hasBar: sc.mission.hasBarFor(cl)
    readonly property real rx: cl.at[0] - (m?.x ?? 0)
    readonly property real ry: cl.at[1] - (m?.y ?? 0) - (hasBar ? sc.mission.barH : 0)
    readonly property real rw: Math.max(1, cl.size[0])
    readonly property real rh: cl.size[1] + (hasBar ? sc.mission.barH : 0)
    Accessible.role: Accessible.Button
    Accessible.name: sc.mission.a11yWindow(cl)
    Accessible.onPressAction: sc.mission.activate(modelData)
    readonly property var g: gridMap[modelData]
    readonly property real pp: Math.max(0, sc.mission.p)
    // the others make room when a window comes or goes, as the cards of the screen you're on
    property real gx: g?.x ?? rx
    property real gy: g?.y ?? ry
    property real gw: g?.w ?? rw
    Behavior on gx { enabled: sc.mission.ready && !sc.mission.tracking; Anim { type: Anim.StandardSmall; baseDuration: 280 } }
    Behavior on gy { enabled: sc.mission.ready && !sc.mission.tracking; Anim { type: Anim.StandardSmall; baseDuration: 280 } }
    Behavior on gw { enabled: sc.mission.ready && !sc.mission.tracking; Anim { type: Anim.StandardSmall; baseDuration: 280 } }
    // dropped here by the pointer: it glides from the hand to its place
    property var from: null
    property real way: 1              // 0 = where the hand let go, 1 = its place
    NumberAnimation { id: land; target: sc; property: "way"; from: 0; to: 1; duration: Tokens.reduceMotion ? 0 : Tokens.ms(320); easing.type: Easing.OutCubic }
    Component.onCompleted: {
        const l = sc.mission.landing;
        if (!l || l.addr !== modelData || l.screen !== m?.name) return;
        sc.from = { x: l.x - m.x, y: l.y - m.y, w: l.w };
        sc.way = 0;
        land.restart();
        sc.mission.landing = null; sc.mission.hand = null;
    }
    function between(a, b) { return a + (b - a) * way; }
    z: way < 1 ? 1 : 0
    readonly property real s: between(from?.w ?? 0, rw + (gw - rw) * pp) / rw
    readonly property real corner: sc.mission.winRadius * (cl.fullscreen ? Math.min(1, pp) : 1)
    x: between(from?.x ?? 0, rx + (gx - rx) * pp)
    y: between(from?.y ?? 0, ry + (gy - ry) * pp)
    width: rw * s
    height: rh * s
    Rectangle {
        anchors.fill: parent; anchors.margins: -5
        radius: sc.corner * sc.s + 5
        color: "transparent"
        border.width: 3; border.color: sc.mission.colPrimary
        opacity: scMouse.containsMouse ? 1 : 0
        Behavior on opacity { Anim { type: Anim.FastEffects } }
    }
    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.bottom; anchors.topMargin: 8
        width: Math.min(scTitle.implicitWidth + 20, Math.max(sc.width, 160)); height: 24; radius: 6
        color: Qt.rgba(sc.mission.colSurfaceHigh.r, sc.mission.colSurfaceHigh.g, sc.mission.colSurfaceHigh.b, 0.92)
        opacity: scMouse.containsMouse ? 1 : 0
        Behavior on opacity { Anim { type: Anim.FastEffects } }
        Text {
            id: scTitle
            anchors.centerIn: parent; width: parent.width - 20
            horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
            text: sc.mission.labelFor(sc.cl, sc.hasBar)
            textFormat: Text.PlainText
            color: sc.mission.colOnSurface
            font.family: Tokens.font.main; font.pixelSize: Tokens.pixelSize.smaller; font.weight: Font.Medium
        }
    }
    WindowPicture {
        mission: sc.mission; addr: sc.modelData; cl: sc.cl; hasBar: sc.hasBar; corner: sc.corner
        scale: sc.s
        window: sc.mission.shown && sc.mission.mode === "mc" ? sc.mission.toplevelFor(sc.modelData) : null
    }
    MouseArea {
        id: scMouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
        enabled: sc.mission.p > 0.5 && !sc.mission.tracking
        onClicked: ev => { if (ev.button === Qt.MiddleButton) sc.mission.closeNow(sc.modelData); else sc.mission.activate(sc.modelData); }
    }
}
