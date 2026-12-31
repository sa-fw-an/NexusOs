pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.themeicons

// minimized window in the bottom row (Mission Control mode)
Item {
    id: mc
    required property var mission
    required property string modelData
    readonly property string addr: modelData
    readonly property bool hasBar: false
    readonly property var cl: mc.mission.byAddr[modelData]
    readonly property var g: mc.mission.minGrid[modelData]
    readonly property real pc: Math.min(1, Math.max(0, mc.mission.p))
    visible: !!g && !!cl
    Accessible.role: Accessible.Button
    Accessible.name: cl ? mc.mission.a11yWindow(cl) : ""
    Accessible.selectable: true
    Accessible.selected: mc.mission.kbdSel === modelData
    Accessible.onPressAction: mc.mission.restore(modelData)
    // drag it onto a desktop or screen to restore it there
    property bool dragging: false
    property real dragDX: 0
    property real dragDY: 0
    property real gone: 1             // fades out once dropped (restored onto another desktop)
    Behavior on dragDX { enabled: !mc.dragging; Anim { type: Anim.StandardSmall; baseDuration: 220 } }
    Behavior on dragDY { enabled: !mc.dragging; Anim { type: Anim.StandardSmall; baseDuration: 220 } }
    Behavior on gone { Anim { type: Anim.DefaultEffects } }
    x: (g?.x ?? 0) + dragDX
    y: (g?.y ?? 0) + (1 - pc) * 160 + dragDY
    z: dragging ? 9000 : 0
    width: g?.w ?? 0
    height: g?.h ?? 0
    opacity: pc * (mcMouse.containsMouse || dragging || mc.mission.kbdSel === modelData ? 1 : 0.72) * gone * closeK
    Behavior on x { enabled: !mc.dragging && mc.dragDX === 0; Anim { type: Anim.StandardSmall; baseDuration: 240 } }
    property real dragPtrY: 0
    property point grab: Qt.point(width / 2, height / 2)
    property real handK: mc.dragging ? 0.8 + (Math.min(0.8, mc.mission.handScale(width, height)) - 0.8) * mc.mission.nearStrip(dragPtrY) : 1
    Behavior on handK { Anim { type: Anim.StandardSmall; baseDuration: 140 } }
    transform: Scale { origin.x: mc.grab.x; origin.y: mc.grab.y; xScale: mc.handK; yScale: mc.handK }
    // as in WindowCard
    readonly property real handX: x + grab.x * (1 - handK)
    readonly property real handY: y + grab.y * (1 - handK)
    readonly property real handW: width * handK
    property bool landing: false
    Timer { id: landT; interval: 700; onTriggered: mc.putBack() }
    function putBack() { landing = false; dragging = false; dragDX = 0; dragDY = 0; letGo(); }
    function letGo() { if (mc.mission.hand === mc) { mc.mission.hand = null; mc.mission.landing = null; } }
    Component.onDestruction: if (mc.mission.hand === mc) mc.mission.hand = null
    Connections {
        target: mc.mission
        function onHandOver(a) { if (a === mc.modelData) { mc.landing = true; landT.restart(); } }
        function onFlyRequest(a, tx, ty) { if (a === mc.modelData) { mc.gone = 0; mcBack.restart(); } }
    }
    Timer { id: mcBack; interval: 900; onTriggered: { mc.gone = 1; mc.dragDX = 0; mc.dragDY = 0; } }
    // Delete / middle click: fade out, then close the window (as WindowCard; it comes back if it stays open)
    readonly property bool closingOut: !!mc.mission.closingSet[modelData]
    property real closeK: closingOut ? 0 : 1
    Behavior on closeK { Anim { type: Anim.EmphasizedAccel } }
    onCloseKChanged: if (closeK <= 0.001 && closingOut) mc.mission.closeNow(modelData)
    Rectangle {
        anchors.fill: parent; anchors.margins: -4
        radius: 12; color: "transparent"
        border.width: 3; border.color: mc.mission.colPrimary
        opacity: mcMouse.containsMouse || mc.mission.kbdSel === mc.modelData || mc.mission.closeTo === mc.modelData ? 1 : 0
        Behavior on opacity { Anim { type: Anim.FastEffects } }
    }
    ClippingRectangle {
        anchors.fill: parent
        radius: 8
        color: mc.mission.colBar
        WindowShot {
            id: minShot
            anchors.fill: parent
            window: mc.mission.toplevelFor(mc.modelData)
        }
        IconImage {
            anchors.centerIn: parent
            implicitSize: Math.min(parent.width, parent.height) * 0.5
            visible: !minShot.hasContent
            source: ThemeIcons.path(DesktopEntries.heuristicLookup(mc.cl?.class ?? "")?.icon || "application-x-executable")
        }
    }
    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.bottom; anchors.topMargin: 6   // below: the "Minimised" header sits right above the row
        width: Math.min(minTitle.implicitWidth + 16, 320); height: 22; radius: 6
        color: Qt.rgba(mc.mission.colSurfaceHigh.r, mc.mission.colSurfaceHigh.g, mc.mission.colSurfaceHigh.b, 0.92)
        visible: mcMouse.containsMouse || mc.mission.kbdSel === mc.modelData || mc.mission.closeTo === mc.modelData
        Text {
            id: minTitle
            anchors.centerIn: parent; width: parent.width - 16
            horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
            text: mc.mission.labelFor(mc.cl, false)
            textFormat: Text.PlainText
            color: mc.mission.colOnSurface; font.family: Tokens.font.main; font.pixelSize: Tokens.pixelSize.smaller
        }
    }
    MouseArea {
        id: mcMouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton // as on a desktop
        enabled: mc.mission.p > 0.5 && !mc.mission.tracking
        property point start
        property bool justDragged: false
        property point grabAt
        function giveUp() {
            if (!mc.dragging) return;
            justDragged = true;
            mc.putBack(); mc.mission.dragAddr = ""; mc.mission.dropTarget = -1; mc.mission.dropScreen = "";
        }
        Connections { target: mc.mission; enabled: mc.dragging; function onGiveUp() { mcMouse.giveUp(); } }
        onPressed: ev => {
            if (pressedButtons !== ev.button) { giveUp(); return; }
            start = mapToItem(null, ev.x, ev.y); grabAt = Qt.point(ev.x, ev.y); justDragged = false;
        }
        onPositionChanged: ev => {
            if (!pressed || justDragged || !(pressedButtons & Qt.LeftButton) || mc.landing) return;
            const q = mapToItem(null, ev.x, ev.y);
            const dx = q.x - start.x, dy = q.y - start.y;
            if (!mc.dragging && Math.abs(dx) + Math.abs(dy) > 10) { mc.grab = grabAt; mc.dragPtrY = q.y; mc.dragging = true; mc.mission.dragAddr = mc.modelData; mc.mission.hand = mc; }
            if (mc.dragging) { mc.dragDX = dx; mc.dragDY = dy; mc.dragPtrY = mc.mission.onScreen(q.x, q.y) ? q.y : Infinity; mc.mission.dragOver(mc.modelData, q.x, q.y); }
        }
        onReleased: ev => {
            if (!mc.dragging || mc.landing || ev.button !== Qt.LeftButton) return;
            justDragged = true;
            const q = mapToItem(null, ev.x, ev.y);
            const r = mc.mission.dragEnd(mc.modelData, q.x, q.y);
            if (!r.startsWith("ok")) mc.putBack();
            else if (!mc.landing) { mc.dragging = false; mc.letGo(); }
        }
        onCanceled: giveUp()
        onClicked: ev => {
            if (justDragged || ev.button === Qt.RightButton) return;
            if (ev.button === Qt.MiddleButton) { mc.mission.closeCard(mc.modelData); return; }
            mc.mission.restore(mc.modelData);
        }
    }
}
