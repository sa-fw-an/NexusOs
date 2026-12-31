import QtQuick
import Quickshell
import qs
import qs.services
import qs.services.pulse
import qs.modules.common
import qs.modules.ii.background.widgets
import qs.modules.ii.background.widgets.tile
import qs.modules.ii.background.widgets.place

/**
 * Base for NexusOS desktop widgets that live as instances (background.widgets.instances).
 * Host (parent Loader) provides: instanceUid, bgScreen, desktopShown, preview, previewConfig.
 * Handles: placement, dragging, resizing by the corner, S/M/L size, skin, right-click menu, polling
 * registration (only while visible, not covered by windows, output awake, not a store preview).
 *
 * Subclass: set `type`, `icon`, `title`, `body` (a Component drawn inside the shared Tile),
 * optionally `cookie` (the cookie style's shape) and `polls` (["server"], ["net"]...).
 */
AbstractBackgroundWidget {
    id: root

    readonly property var host: parent
    readonly property string uid: host?.instanceUid ?? ""
    readonly property bool preview: host?.preview ?? false
    readonly property var bgScreen: host?.bgScreen ?? null
    readonly property bool desktopShown: host?.desktopShown ?? true
    readonly property bool inView: desktopShown || ((host?.inView ?? false) && !Appearance.style.glass) // the glass style fades it under any window
    readonly property string screenName: bgScreen?.name ?? ""

    configEntryName: ""
    screenWidth: bgScreen?.width ?? 1920
    screenHeight: bgScreen?.height ?? 1080
    scaledScreenWidth: screenWidth
    scaledScreenHeight: screenHeight
    wallpaperScale: 1

    // instance config (plain object, replaced on every change)
    readonly property var inst: preview ? (host?.previewConfig ?? ({})) : (WidgetRegistry.instance(uid) ?? WidgetRegistry.leaving[uid]?.inst ?? ({}))
    configEntry: ({ placementStrategy: "free", x: inst.x ?? 120, y: inst.y ?? 120 })
    // instance skin > style skin (Appearance.style.widgetSkin: Ink / Terminal / Pixel = "ink") > the global setting
    // Glass style: translucent windows would show the widgets sharply through them, so the widgets fade while
    // windows cover the desktop (host.desktopShown false), and come back when the desktop is shown
    opacity: Appearance.style.glass && !root.desktopShown && !root.preview ? 0.18 : 1
    Behavior on opacity { NumberAnimation { duration: Appearance.animation.motion.effect(240); easing.type: Easing.OutCubic } }
    readonly property string skin: (inst.skin ?? "").length > 0 ? inst.skin : Setups.face(type) !== "" ? "setup"
        : (Appearance.style?.widgetSkin ?? "").length > 0 ? Appearance.style.widgetSkin : WidgetRegistry.globalSkin()
    // size: "s" / "m" / "l" = grid cells (WidgetRegistry.boxOf). The box never follows the content.
    readonly property string sizeName: WidgetRegistry.sizeOf(type, slot?.size ?? inst.size) // a crowded small screen may show it smaller
    readonly property bool small: sizeName === "s"
    readonly property bool large: sizeName === "l"
    readonly property var box: WidgetRegistry.boxOf(type, sizeName, skin)

    // placement: per-screen layout from the registry, with neighbours giving way to a move in progress
    readonly property real edge: 16
    readonly property var slot: preview || !uid ? null : WidgetRegistry.shownOn(uid, scaledScreenWidth, scaledScreenHeight, screenName)
    targetX: preview ? 0 : (slot ? slot.x : Math.max(edge, Math.min(configEntry.x, scaledScreenWidth - width - edge)))
    targetY: preview ? 0 : (slot ? slot.y : Math.max(edge, Math.min(configEntry.y, scaledScreenHeight - height - edge)))
    x: held ? grab.itemX : targetX
    y: held ? grab.itemY : targetY
    property bool animReady: false
    property bool held: false // carried by the pointer: no x / y animation
    property bool carried: false // the same, but changed first: the place and its animation both hung on `held`, and the
                                 // place was quicker, so a widget let go jumped home in one frame instead of gliding
    animateXPos: animReady && !carried
    animateYPos: animReady && !carried
    function letGo() { carried = false; held = false; }
    Timer { interval: 600; running: true; onTriggered: root.animReady = true }

    // One card for every widget (tile/Tile.qml); the cookie style shows the widget's own cookie shape,
    // fitted to the same grid box.
    property string type: ""
    property string icon: ""
    property string title: ""
    property string trailing: ""
    property string level: ""
    property bool header: true
    property Component body: null
    property Component cookie: null
    readonly property Look look: Look { ink: root.skin === "ink" }
    readonly property bool useCookie: skin === "cookie" && cookie !== null
    readonly property Item card: frame.item
    implicitWidth: box.w
    implicitHeight: box.h
    Behavior on implicitWidth { enabled: root.animReady && !root.preview; animation: Appearance.animation.elementMove.numberAnimation.createObject(this) }
    Behavior on implicitHeight { enabled: root.animReady && !root.preview; animation: Appearance.animation.elementMove.numberAnimation.createObject(this) }
    Loader {
        id: frame
        anchors.fill: parent
        sourceComponent: root.skin === "setup" ? setupFrame : root.useCookie ? cookieFrame : tileFrame
        onLoaded: if (root.live) item.enter()
    }
    Component {
        id: tileFrame
        Tile {
            look: root.look
            icon: root.icon
            title: root.title
            trailing: root.trailing
            level: root.level
            header: root.header
            interactive: !root.preview
            body: root.body
            onMenuRequested: (x, y) => root.openMenu(x, y)
        }
    }
    Component {
        id: setupFrame // the current setup's face (setups/README.md)
        Loader {
            function enter() { item?.enter?.(); }
            source: Setups.face(root.type)
            onLoaded: {
                if ("size" in item) item.size = Qt.binding(() => root.sizeName);
                if ("live" in item) item.live = Qt.binding(() => root.live);
                if ("preview" in item) item.preview = Qt.binding(() => root.preview);
            }
        }
    }
    Component {
        id: cookieFrame
        Item {
            id: cf
            function enter() { art.item?.enter?.(); }
            property size natural: Qt.size(260, 260)
            Loader {
                id: art
                anchors.centerIn: parent
                sourceComponent: root.cookie
                onLoaded: { cf.natural = Qt.size(item.implicitWidth, item.implicitHeight); if ("live" in item) item.live = Qt.binding(() => root.live); }
                scale: Math.min(cf.width / cf.natural.width, cf.height / cf.natural.height)
            }
        }
    }

    // Moving: the widget follows the pointer 1:1 (place/Grab.qml), the outline in WidgetSpot shows where it lands,
    // the drop saves exactly that. A right click or Esc puts it back.
    enabled: !preview
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    draggable: false // not MouseArea's own drag
    scale: 1
    cursorShape: preview ? Qt.ArrowCursor : held ? Qt.ClosedHandCursor : Qt.OpenHandCursor
    readonly property bool moving: grab.active || sizer.active
    readonly property bool simulating: !preview && uid !== "" && WidgetRegistry.simUid === uid && WidgetRegistry.simScreen === screenName
    readonly property bool holding: grab.down || simulating
    function cancelMove() { grab.cancel(); sizer.cancel(); }
    Grab {
        id: grab
        area: root
        space: root.parent
        armed: !root.preview && !root.foldAway
        onStarted: { if (!WidgetRegistry.beginMove("move", root.uid, root.screenName)) { cancel(); return; } root.carried = true; root.held = true; }
        onMoved: WidgetRegistry.session.moveTo(itemX, itemY)
        onDropped: { WidgetRegistry.finishMove(); root.letGo(); }
        onCancelled: { WidgetRegistry.cancelMove(); root.letGo(); }
    }
    // the corner: drag it to small, medium or large. The card changes once, on release.
    readonly property bool canResize: !preview && !foldAway && (WidgetRegistry.entry(type)?.sizes.length ?? 0) > 1
    HoverHandler { id: over; enabled: root.canResize }
    MouseArea {
        id: corner
        z: 10
        visible: root.canResize && (over.hovered || sizer.active) && !root.held
        anchors { right: parent.right; bottom: parent.bottom }
        width: 22; height: 22
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.SizeFDiagCursor
        onClicked: mouse => { if (mouse.button === Qt.RightButton && !sizer.swallow) root.openMenu(corner.x + mouse.x, corner.y + mouse.y); }
        Rectangle { x: 6; y: 14; width: 10; height: 2; color: root.look.fg; opacity: 0.55 }
        Rectangle { x: 14; y: 6; width: 2; height: 8; color: root.look.fg; opacity: 0.55 }
        Accessible.role: Accessible.Grip
        Accessible.name: Translation.tr("Change the size")
    }
    Grab {
        id: sizer
        area: corner
        item: root
        space: root.parent
        armed: root.canResize
        onStarted: if (!WidgetRegistry.beginMove("size", root.uid, root.screenName)) cancel()
        onMoved: {
            const dx = px - startX, dy = py - startY;
            WidgetRegistry.resizeTo(root.box.w + dx, root.box.h + dy); // not the animated size
            WidgetRegistry.resizeEnd(Math.abs(dx) > Math.abs(dy) ? dx : dy);
        }
        onDropped: WidgetRegistry.finishMove()
        onCancelled: WidgetRegistry.cancelMove()
    }
    // test driver: see WidgetRegistry.simulate
    property real simT: 0
    onSimulatingChanged: {
        const g = WidgetRegistry.simWhat === "size" ? sizer : grab;
        if (simulating) {
            if (g === sizer) g.press(x + width - 6, y + height - 6); else g.press(x + 40, y + 12);
            if (WidgetRegistry.simWhat !== "hold") { simAnim.duration = WidgetRegistry.simMs; simAnim.restart(); }
        } else {
            simAnim.stop();
            if (WidgetRegistry.simWhat === "cancel") g.cancel(); else g.release();
        }
    }
    NumberAnimation { id: simAnim; target: root; property: "simT"; from: 0; to: 1 }
    onSimTChanged: if (simAnim.running) {
        const g = WidgetRegistry.simWhat === "size" ? sizer : grab, to = WidgetRegistry.simTo;
        const ex = g === sizer ? g.startX + to.x - width : to.x + g.offX, ey = g === sizer ? g.startY + to.y - height : to.y + g.offY;
        g.move(g.startX + (ex - g.startX) * simT, g.startY + (ey - g.startY) * simT);
    }
    readonly property real hostOffX: host?.hostOffsetX ?? 0
    readonly property real hostOffY: host?.hostOffsetY ?? 0
    onClicked: mouse => {
        if (mouse.button !== Qt.RightButton || preview || grab.swallow || sizer.swallow) return;
        openMenu(mouse.x, mouse.y);
    }
    function openMenu(x, y) {
        const s = root.mapToItem(null, x, y);
        WidgetRegistry.requestMenu(uid, screenName, s.x + hostOffX, s.y + hostOffY);
    }

    property var polls: []
    // replay the entrance after an unlock (GlobalStates.justUnlocked from the lock screen)
    Connections {
        target: GlobalStates
        ignoreUnknownSignals: true
        function onJustUnlocked() { if (root.live) root.card?.enter(); }
    }

    // ---- Focus mode / night server: fold into a small cookie at the nearest side edge, paused.
    // Motion: fold 260 ms emphasizedAccel, unfold 320 ms emphasizedDecel with a small spring.
    readonly property bool foldAway: !preview && ((GlobalStates.focusMode ?? false) || (GlobalStates.nightServer ?? false) || WidgetRegistry.foldTest)
    readonly property real foldScale: 0.3
    readonly property real foldDx: {
        const c = targetX + width / 2;
        return (c < scaledScreenWidth / 2 ? edge + width * foldScale / 2 : scaledScreenWidth - edge - width * foldScale / 2) - c;
    }
    transform: [
        Scale {
            origin.x: root.width / 2; origin.y: root.height / 2
            xScale: root.foldAway ? root.foldScale : 1
            yScale: root.foldAway ? root.foldScale : 1
            Behavior on xScale { enabled: !root.wakeSnap; NumberAnimation { duration: Appearance.animation.motion.scaled(root.foldAway ? 260 : 320); easing.type: Easing.BezierSpline; easing.bezierCurve: root.foldAway ? [0.3, 0, 0.8, 0.15, 1, 1] : [0.38, 1.21, 0.22, 1, 1, 1] } }
            Behavior on yScale { enabled: !root.wakeSnap; NumberAnimation { duration: Appearance.animation.motion.scaled(root.foldAway ? 260 : 320); easing.type: Easing.BezierSpline; easing.bezierCurve: root.foldAway ? [0.3, 0, 0.8, 0.15, 1, 1] : [0.38, 1.21, 0.22, 1, 1, 1] } }
        },
        Translate {
            x: root.foldAway ? root.foldDx : 0
            Behavior on x { enabled: !root.wakeSnap; NumberAnimation { duration: Appearance.animation.motion.scaled(root.foldAway ? 260 : 320); easing.type: Easing.BezierSpline; easing.bezierCurve: root.foldAway ? [0.3, 0, 0.8, 0.15, 1, 1] : [0.05, 0.7, 0.1, 1, 1, 1] } }
        }
    ]
    onFoldAwayChanged: { updateLive(); if (!foldAway && card && live) card.enter(); }

    // ---- polling registration (handlers, not bindings, so teardown never re-evaluates it)
    // updated from a handler (no binding to re-evaluate while the shell tears down)
    property bool outputAwake: true
    // a screen that just woke (lid open) shows the widgets already unfolded; the unfold is not
    // played on the first frames the user sees
    property bool wakeSnap: false
    Timer { id: wakeSnapTimer; interval: 3000; onTriggered: root.wakeSnap = false }
    Connections { // HomeServerData.awakeGen bumps on any DPMS / enable change (native monitors)
        target: HomeServerData
        function onAwakeGenChanged() { root.outputAwake = HomeServerData.outputAwake(root.screenName); }
    }
    Connections {
        target: HyprlandData
        function onMonitorsChanged() { root.outputAwake = HomeServerData.outputAwake(root.screenName); }
    }
    property bool live: false
    property bool registered: false
    function updateLive() { live = visible && (preview || (inView && outputAwake && !foldAway)); }
    // (a store preview is live too, so it shows real values while the sheet is open)
    onVisibleChanged: updateLive()
    onInViewChanged: updateLive()
    onOutputAwakeChanged: { updateLive(); if (outputAwake) { wakeSnap = true; wakeSnapTimer.restart(); } }
    property var registeredPolls: []
    function syncPolls() {
        const want = live ? polls : [];
        for (const kind of registeredPolls) HomeServerData.addUser(kind, -1);
        for (const kind of want) HomeServerData.addUser(kind, 1);
        registeredPolls = want.slice();
    }
    onPollsChanged: if (registered) syncPolls()
    onLiveChanged: {
        if (live === registered) return;
        registered = live;
        syncPolls();
        if (live) CookiePulse.acquire(); else CookiePulse.release();
        if (live && card) card.enter();
    }
    Component.onCompleted: {
        if (!preview) HomeServerData.widgetCount += 1;
        updateLive();
    }
    Component.onDestruction: {
        if (moving) WidgetRegistry.cancelMove();
        if (!preview) HomeServerData.widgetCount -= 1;
        for (const kind of registeredPolls) HomeServerData.addUser(kind, -1);
        if (registered) CookiePulse.release();
    }
}
