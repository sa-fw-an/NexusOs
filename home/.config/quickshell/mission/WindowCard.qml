pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.themeicons

Item {
    id: card
    required property var mission
    required property string modelData
    readonly property string addr: modelData
    readonly property var cl: card.mission.byAddr[addr] ?? ({ at: [0, 0], size: [1, 1], title: "", class: "", fullscreen: 0, focusHistoryID: 0 })
    readonly property int order: card.mission.clients.findIndex(c => c.address === addr)
    readonly property bool hasBar: card.mission.hasBarFor(cl)
    readonly property bool isMin: cl.workspace?.name === "special:minimized"
    // not on this desktop (switcher: other desktops / minimized): no real place to fly from, fade instead
    readonly property bool foreign: isMin || cl.workspace?.id !== card.mission.activeWs
    readonly property bool selected: card.mission.mode === "switch" && card.mission.selAddr === addr
    Accessible.role: Accessible.Button
    Accessible.name: card.mission.a11yWindow(cl)
    Accessible.selectable: true
    Accessible.selected: selected || card.mission.kbdSel === addr
    Accessible.onPressAction: {
        if (card.mission.mode === "switch") card.mission.switchTake(addr);
        else card.mission.activate(addr);
    }
    // staggered: cards arrive one after another in reading order (spring-driven p, so it stays physical)
    readonly property int rank: { const o = card.mission.readingOrder(); const i = o.indexOf(addr); return i < 0 ? 0 : i; }
    readonly property real pp: foreign ? 1 : Math.max(0, card.mission.stag(card.mission.p, rank, card.mission.clients.length))
    // real rect (incl. the hyprbars title bar, which is part of the window)
    readonly property real rx: cl.at[0] - (card.mission.mon?.x ?? 0)
    readonly property real ry: cl.at[1] - (card.mission.mon?.y ?? 0) - (hasBar ? card.mission.barH : 0)
    readonly property real rw: Math.max(1, cl.size[0])
    readonly property real rh: cl.size[1] + (hasBar ? card.mission.barH : 0)
    readonly property var g: card.mission.grid[addr]
    property real gx: g?.x ?? rx
    property real gy: g?.y ?? ry
    property real gw: g?.w ?? rw
    Behavior on gx { enabled: card.mission.ready && !card.mission.tracking; Anim { type: Anim.StandardSmall; baseDuration: 280 } }
    Behavior on gy { enabled: card.mission.ready && !card.mission.tracking; Anim { type: Anim.StandardSmall; baseDuration: 280 } }
    Behavior on gw { enabled: card.mission.ready && !card.mission.tracking; Anim { type: Anim.StandardSmall; baseDuration: 280 } }

    readonly property real s: (rw + (gw - rw) * pp) / rw
    // a maximized window has square corners: they get round on the way to the card and square again on the way back
    readonly property real corner: card.mission.winRadius * (cl.fullscreen ? Math.min(1, pp) : 1)
    readonly property bool hovered: cardMouse.containsMouse && card.mission.p > 0.9 && !(card.mission.springing && card.mission.target === 1) && !dragging && !flying   // not for a card sliding past the pointer
    property bool dragging: false
    property real dragDX: 0
    property real dragDY: 0
    // macOS Mission Control: the card shrinks gradually as the pointer nears the desktops strip, down to less than a
    // desktop's tile whatever its size was (rest size 240 px below the strip), around the point it was taken at: so
    // the row it is dropped on stays in view. It lifts 1.03 for a moment when picked up
    property real dragPtrY: 0
    property point grab: Qt.point(0, 0)
    property bool grabbed: false
    readonly property real ox: grabbed && !flying ? grab.x : width / 2
    readonly property real oy: grabbed && !flying ? grab.y : height / 2
    property real lift: 1
    Behavior on lift { Anim { type: Anim.FastSpatial } }
    Timer { id: liftT; interval: 120; onTriggered: card.lift = 1 }
    onDraggingChanged: if (dragging) { lift = 1.03; liftT.restart(); } else lift = 1
    readonly property real dragScale: {
        return (restScale + (Math.min(restScale, card.mission.handScale(width, height)) - restScale) * card.mission.nearStrip(dragPtrY)) * lift;
    }
    // closing (middle click / Ctrl+W) fades the card out before the window goes
    readonly property bool closingOut: !!card.mission.closingSet[addr]
    property real closeK: closingOut ? 0 : 1
    Behavior on closeK { Anim { type: Anim.EmphasizedAccel } }
    onCloseKChanged: if (closeK <= 0.001 && closingOut) card.mission.closeNow(addr)
    // dropped: the card flies into the tile it was dropped on (frozen geometry, independent of the
    // grid, which re-flows without it), then stays hidden until the refetch removes it
    property bool flying: false
    property real flyX: 0
    property real flyY: 0
    property real flyW: 0
    property real flyH: 0
    property real flyScale: 1
    property real flyOpacity: 1
    Behavior on dragDX { enabled: !card.dragging && !card.flying; Anim { type: Anim.StandardSmall; baseDuration: 220 } }
    Behavior on dragDY { enabled: !card.dragging && !card.flying; Anim { type: Anim.StandardSmall; baseDuration: 220 } }
    Behavior on flyOpacity { enabled: !card.flying; Anim { type: Anim.DefaultEffects } }

    x: flying ? flyX : rx + (gx - rx) * pp + dragDX
    y: flying ? flyY : ry + (gy - ry) * pp + dragDY
    width: flying ? flyW : rw * s
    height: flying ? flyH : rh * s
    z: dragging || flying ? 9000 : (card.mission.clickedAddr === addr ? 8000 : 100 + order)
    opacity: (foreign ? Math.min(1, Math.max(0, card.mission.p)) * (isMin && !selected && !hovered ? 0.6 : 1) : 1) * flyOpacity * closeK

    // shrink while dragging toward the strip
    readonly property real restScale: (card.foreign ? 0.92 + 0.08 * Math.min(1, Math.max(0, card.mission.p)) : 1)
    transform: Scale {
        id: grip
        origin.x: card.ox; origin.y: card.oy
        xScale: (card.flying ? card.flyScale : card.dragging ? card.dragScale : card.restScale) * (0.9 + 0.1 * card.closeK)
        yScale: xScale
        Behavior on xScale { enabled: !card.flying; Anim { type: Anim.StandardSmall; baseDuration: 160 } }
    }
    // where it is on this screen while it is in the hand: HandCard draws the part that is over another one
    readonly property real handX: x + ox * (1 - grip.xScale)
    readonly property real handY: y + oy * (1 - grip.yScale)
    readonly property real handW: width * grip.xScale
    // let go over another screen: it stays in the air until the window has moved, then the card there takes over
    property bool landing: false
    Timer { id: landT; interval: 700; onTriggered: card.putBack() } // it did not move
    function putBack() { landing = false; dragging = false; dragDX = 0; dragDY = 0; if (card.mission.hand === card) { card.mission.hand = null; card.mission.landing = null; } }
    Component.onDestruction: if (card.mission.hand === card) card.mission.hand = null
    function flyTo(tx, ty) {
        if (flying) return;
        const sc = dragging ? dragScale : restScale, gx = ox, gy = oy;
        flyW = width; flyH = height;
        flyX = x + (gx - flyW / 2) * (1 - sc); flyY = y + (gy - flyH / 2) * (1 - sc);     // from here on around the middle
        flyScale = sc;
        card.mission.holdFlying(addr, true);
        flying = true; dragging = false;
        flyXA.to = tx - flyW / 2; flyYA.to = ty - flyH / 2;
        // land at about the size of the window in the 176 px tile
        flyScaleA.to = Math.max(0.04, Math.min(sc, 150 / Math.max(1, flyW)));
        flyAnim.restart();
    }
    Connections {
        target: card.mission
        function onFlyRequest(a, tx, ty) { if (a === card.addr) card.flyTo(tx, ty); }
        function onHandOver(a) { if (a === card.addr) { card.landing = true; landT.restart(); } }
    }
    ParallelAnimation {
        id: flyAnim
        Anim { id: flyXA; target: card; property: "flyX"; type: Anim.StandardSmall; baseDuration: 260 }
        Anim { id: flyYA; target: card; property: "flyY"; type: Anim.StandardSmall; baseDuration: 260 }
        Anim { id: flyScaleA; target: card; property: "flyScale"; type: Anim.StandardSmall; baseDuration: 260 }
        Anim { target: card; property: "flyOpacity"; to: 0; type: Anim.EmphasizedAccel; baseDuration: 260 }
        onFinished: { card.mission.holdFlying(card.addr, false); flyBack.restart(); }
    }
    // still here after the refetch: the move didn't happen (or it is still on a shown desktop): come back
    Timer {
        id: flyBack
        interval: 600
        onTriggered: { card.flying = false; card.dragDX = 0; card.dragDY = 0; card.flyScale = 1; card.flyOpacity = 1; }
    }

    // highlight ring
    Rectangle {
        anchors.fill: parent
        anchors.margins: -5
        radius: card.corner * card.s + 5
        color: "transparent"
        border.width: 3
        border.color: card.mission.colPrimary
        opacity: (card.hovered && !card.mission.kbdSel) || card.selected || card.mission.dragAddr === card.addr || card.mission.kbdSel === card.addr || card.mission.closeTo === card.addr ? 1 : 0
        Behavior on opacity { Anim { type: Anim.FastEffects } }
    }

    // Clip at the window's real size inside the scale transform: the clip's offscreen
    // textures keep a constant size, so they aren't reallocated every animation frame.
    Item {
        width: card.rw; height: card.rh
        transformOrigin: Item.TopLeft
        scale: card.s
        ClippingRectangle {
            anchors.fill: parent
            radius: card.corner
            color: card.mission.colCardBg
            // fake hyprbars title bar (real bar is a decoration, not in the capture)
            FakeBar { mission: card.mission; visible: card.hasBar; width: parent.width; title: card.cl.title; big: (card.cl.fullscreen & 1) === 1 }
            // fallback until the live capture arrives: cached thumbnail, else app icon on a tint
            Rectangle {
                y: card.hasBar ? card.mission.barH : 0
                width: card.rw; height: card.cl.size[1]
                color: Qt.rgba(card.mission.colPrimary.r, card.mission.colPrimary.g, card.mission.colPrimary.b, 0.10)
                visible: !shot.hasContent || shot.opacity < 1
                IconImage {
                    anchors.centerIn: parent
                    implicitSize: Math.min(parent.width, parent.height) * 0.28
                    visible: !cached.visible
                    source: ThemeIcons.path(DesktopEntries.heuristicLookup(card.cl.class ?? "")?.icon || "application-x-executable")
                }
                Image {
                    id: cached
                    anchors.fill: parent
                    readonly property var res: { card.mission.thumbsRev; return card.mission.thumbs[card.addr] ?? null; }
                    source: res ? res.url : ""
                    visible: !!res && status === Image.Ready
                    smooth: true
                    cache: false
                }
            }
            WindowShot {
                id: shot
                y: card.hasBar ? card.mission.barH : 0
                width: card.rw; height: card.cl.size[1]
                // one frame when Mission Control opens, one more for the card you're on (moving again when WindowClosings.mayFollow is true)
                // (hover, keyboard / switcher selection, drag), not N full-size recordings at once
                follow: card.hovered || card.selected || card.mission.kbdSel === card.addr || card.dragging
                opacity: hasContent ? 1 : 0
                Behavior on opacity { enabled: card.mission.warmed; Anim { type: Anim.FastEffects } }
                readonly property bool awaited: !card.foreign && !!window && !hasContent
                property bool noted: false
                property bool gone: false       // nothing counts it again while it is taken apart
                function note(on) { if (!gone && noted !== on) { noted = on; card.mission.awaited += on ? 1 : -1; } }
                onAwaitedChanged: note(awaited)
                Component.onDestruction: { note(false); gone = true; }
                function grabThumb() {
                    if (!hasContent) return;
                    const a = card.addr;
                    grabToImage(r => card.mission.storeThumb(a, r), Qt.size(Math.round(card.rw / 4), Math.round(card.cl.size[1] / 4)));
                }
                Connections {
                    target: card.mission
                    function onSpringingChanged() { if (!card.mission.springing && card.mission.p >= 0.99) thumbTimer.restart(); }
                }
                // one after another once settled, never into a close
                Timer { id: thumbTimer; interval: 80 + 40 * card.rank; onTriggered: if (card.mission.target === 1 && !card.mission.fading && !card.mission.springing) shot.grabThumb() }
                window: card.mission.toplevelFor(card.addr)
                // hyprland can fail a capture (e.g. window mid-resize); quickshell then stops. Re-arm.
                Timer {
                    interval: 350; running: !shot.hasContent; repeat: true
                    onTriggered: shot.again()
                }
                Connections {
                    target: card
                    function onRwChanged() { shot.again(); }
                }
                property bool counted: false
                onHasContentChanged: if (hasContent && !counted) { counted = true; card.mission.capturedCount++; if (card.mission.debug) console.log("mission: capture at", Date.now() - card.mission.t0); }
                Component.onCompleted: { note(awaited); if (!window) { counted = true; card.mission.capturedCount++; } }
            }
        }
    }

    // title label under the thumbnail (macOS shows it on hover)
    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.bottom
        anchors.topMargin: 8
        width: Math.min(titleText.implicitWidth + 20, Math.max(card.width, 160))
        height: 24
        radius: 6
        color: Qt.rgba(card.mission.colSurfaceHigh.r, card.mission.colSurfaceHigh.g, card.mission.colSurfaceHigh.b, 0.92)
        opacity: (card.hovered && !card.mission.kbdSel) || card.selected || card.mission.kbdSel === card.addr || card.mission.closeTo === card.addr ? 1 : 0
        Behavior on opacity { Anim { type: Anim.FastEffects } }
        Text {
            id: titleText
            anchors.centerIn: parent
            width: parent.width - 20
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            text: (card.isMin ? "Minimised  ·  " : (card.foreign ? card.mission.deskName(card.cl.workspace?.id) + "  ·  " : "")) + card.mission.labelFor(card.cl, card.hasBar)
            textFormat: Text.PlainText
            color: card.mission.colOnSurface
            font.family: Tokens.font.main; font.pixelSize: Tokens.pixelSize.smaller; font.weight: Font.Medium
        }
    }

    MouseArea {
        id: cardMouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton // as on a desktop
        enabled: card.mission.p > 0.5 && !card.mission.tracking
        property point start
        property point grabAt
        property bool justDragged: false
        function giveUp() {
            if (!card.dragging) return;
            justDragged = true; // the button is still down: no new drag, no click
            card.putBack(); card.mission.dragAddr = ""; card.mission.dropTarget = -1; card.mission.dropScreen = "";
        }
        Connections { target: card.mission; enabled: card.dragging; function onGiveUp() { cardMouse.giveUp(); } }
        onContainsMouseChanged: {
            if (containsMouse) card.mission.hoverAddr = card.addr;
            else if (card.mission.hoverAddr === card.addr) card.mission.hoverAddr = "";
        }
        onPressed: ev => {
            if (pressedButtons !== ev.button) { giveUp(); return; }
            start = mapToItem(null, ev.x, ev.y); grabAt = Qt.point(ev.x, ev.y); justDragged = false;
        }
        onPositionChanged: ev => {
            if (card.mission.mode === "switch") {
                // select on real pointer motion only (cards sliding under a still cursor don't count)
                const q = mapToItem(null, ev.x, ev.y);
                if (card.mission.lastPtr && (Math.abs(q.x - card.mission.lastPtr.x) > 2 || Math.abs(q.y - card.mission.lastPtr.y) > 2) && card.mission.selAddr !== card.addr) card.mission.switchPick(card.addr);
                card.mission.lastPtr = q;
                return;
            }
            if (card.mission.kbdSel) {
                const k = mapToItem(null, ev.x, ev.y);
                if (card.mission.kbdPtr && (Math.abs(k.x - card.mission.kbdPtr.x) > 4 || Math.abs(k.y - card.mission.kbdPtr.y) > 4)) { card.mission.kbdSel = ""; card.mission.kbdPtr = null; }
                else if (!card.mission.kbdPtr) card.mission.kbdPtr = k;
            }
            if (!pressed || justDragged || !(pressedButtons & Qt.LeftButton) || card.flying || card.landing) return;
            const q = mapToItem(null, ev.x, ev.y);
            const dx = q.x - start.x, dy = q.y - start.y;
            if (!card.dragging && Math.abs(dx) + Math.abs(dy) > 10) { card.grab = grabAt; card.grabbed = true; card.dragPtrY = q.y; card.dragging = true; card.mission.dragAddr = card.addr; card.mission.hand = card; }
            if (card.dragging) { card.dragDX = dx; card.dragDY = dy; card.dragPtrY = card.mission.onScreen(q.x, q.y) ? q.y : Infinity; card.mission.dragOver(card.addr, q.x, q.y); }
        }
        onReleased: ev => {
            if (!card.dragging || card.landing || ev.button !== Qt.LeftButton) return;
            justDragged = true;
            const q = mapToItem(null, ev.x, ev.y);
            // a successful drop starts the flight (flyRequest); anything else springs back to the grid
            card.mission.dragEnd(card.addr, q.x, q.y);
            if (card.flying) card.mission.hand = null;
            else if (!card.landing) card.putBack();
        }
        onCanceled: giveUp()
        onClicked: ev => {
            if (card.dragging || justDragged || card.flying || ev.button === Qt.RightButton) return; // the right button only gives a drag up
            if (ev.button === Qt.MiddleButton) { card.mission.closeCard(card.addr); return; }
            if (card.mission.mode === "switch") { card.mission.switchTake(card.addr); return; }
            card.mission.activate(card.addr);
        }
    }
}
