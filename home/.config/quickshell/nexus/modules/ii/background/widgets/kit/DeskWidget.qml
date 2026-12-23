import QtQuick
import Quickshell
import qs
import qs.services
import qs.services.pulse
import qs.modules.common
import qs.modules.ii.background.widgets
import qs.modules.ii.background.widgets.tile

/**
 * Base for NexusOS desktop widgets that live as instances (background.widgets.instances).
 * Host (parent Loader) provides: instanceUid, bgScreen, desktopShown, preview, previewConfig.
 * Handles: placement + 16 px edge margin, S/M/L size, skin, right-click menu, polling
 * registration (only while visible, desktop not covered, output awake, not a store preview).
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
    readonly property string screenName: bgScreen?.name ?? ""

    configEntryName: ""
    screenWidth: bgScreen?.width ?? 1920
    screenHeight: bgScreen?.height ?? 1080
    scaledScreenWidth: screenWidth
    scaledScreenHeight: screenHeight
    wallpaperScale: 1

    // instance config (plain object, replaced on every change)
    readonly property var inst: preview ? (host?.previewConfig ?? ({})) : (WidgetRegistry.instance(uid) ?? ({}))
    configEntry: ({ placementStrategy: "free", x: inst.x ?? 120, y: inst.y ?? 120 })
    // instance skin > style skin (Appearance.style.widgetSkin: Ink / Terminal / Pixel = "ink") > the global setting
    // Glass style: translucent windows would show the widgets sharply through them, so the widgets fade while
    // windows cover the desktop (host.desktopShown false), and come back when the desktop is shown
    opacity: Appearance.style.glass && !root.desktopShown && !root.preview ? 0.18 : 1
    Behavior on opacity { NumberAnimation { duration: Appearance.animation.motion.effect(240); easing.type: Easing.OutCubic } }
    readonly property string skin: (inst.skin ?? "").length > 0 ? inst.skin
        : (Appearance.style?.widgetSkin ?? "").length > 0 ? Appearance.style.widgetSkin : WidgetRegistry.globalSkin()
    // size: "s" / "m" / "l" = grid cells (WidgetRegistry.boxOf). The box never follows the content.
    readonly property string sizeName: WidgetRegistry.sizeOf(type, inst.size)
    readonly property bool small: sizeName === "s"
    readonly property bool large: sizeName === "l"
    readonly property var box: WidgetRegistry.boxOf(type, sizeName, skin)

    // placement: per-screen layout from the registry (edge-anchored, 16 px margin, no overlaps; RDP
    // outputs are smaller). Falls back to the plain clamp until the registry has a slot for it.
    readonly property real edge: 16
    readonly property var slot: preview || !uid ? null : WidgetRegistry.placedOn(uid, scaledScreenWidth, scaledScreenHeight)
    function placeX() { return preview ? 0 : (slot ? slot.x : Math.max(edge, Math.min(configEntry.x, scaledScreenWidth - width - edge))); }
    function placeY() { return preview ? 0 : (slot ? slot.y : Math.max(edge, Math.min(configEntry.y, scaledScreenHeight - height - edge))); }
    targetX: placeX()
    targetY: placeY()
    property bool animReady: false
    animateXPos: animReady && !pressed && !simDrag
    animateYPos: animReady && !pressed && !simDrag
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
    Loader {
        id: frame
        anchors.fill: parent
        sourceComponent: root.useCookie ? cookieFrame : tileFrame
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

    // interaction: exactly the cookie clock's drag (AbstractBackgroundWidget / AbstractWidget):
    // MouseArea drag.target follows the pointer 1:1, the press lifts it to 1.05 (base `scale`), the
    // x/y Behaviors are off while pressed, and on release it snaps to the widget grid with the shell's move spring. The host window never moves its origin (see WidgetWindow).
    enabled: !preview
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    draggable: !preview && !foldAway && !(pressedButtons & Qt.RightButton)
    drag.minimumX: 0
    drag.minimumY: 0
    drag.maximumX: scaledScreenWidth - width
    drag.maximumY: scaledScreenHeight - height
    readonly property bool holding: (pressed && (pressedButtons & Qt.LeftButton) !== 0) || simHold
    // test hooks (no input injection): `ipc call desktopWidgets simulateHold <uid> <ms>` plays a press and
    // release; simulateDrag also marks it as dragged (the host surface goes full screen, as in a real drag)
    readonly property bool simHold: !preview && WidgetRegistry.simHoldUid === uid && uid !== ""
    readonly property bool simDrag: simHold && WidgetRegistry.simHoldDrag
    property real simT: 0
    onSimHoldChanged: {
        if (simHold && WidgetRegistry.simHoldDrag) { pressPos = Qt.point(x, y); simAnim.duration = WidgetRegistry.simMs; simAnim.restart(); }
        else if (!simHold) { if (simAnim.duration > 0) { simAnim.stop(); simAnim.duration = 0; dropPending = true; commitDrop(); } else root.dropped(); }
    }
    NumberAnimation { id: simAnim; target: root; property: "simT"; from: 0; to: 1; duration: 0 }
    onSimTChanged: if (simAnim.running) { x = pressPos.x + (WidgetRegistry.simTo.x - pressPos.x) * simT; y = pressPos.y + (WidgetRegistry.simTo.y - pressPos.y) * simT; }
    scale: (draggable && (containsPress || simHold)) ? 1.05 : 1
    readonly property real hostOffX: host?.hostOffsetX ?? 0
    readonly property real hostOffY: host?.hostOffsetY ?? 0
    property point pressPos
    property bool dropPending: false
    signal dropped()
    onPressed: mouse => { if (mouse.button === Qt.LeftButton) { pressPos = Qt.point(x, y); dropPending = true; } }
    // runs after the base onReleased (which writes targetX = x); then rebinds and springs to the grid
    Connections { target: root; function onReleased() { if (root.dropPending) Qt.callLater(root.commitDrop); } }
    onCanceled: if (dropPending) Qt.callLater(commitDrop)
    function rebind() {
        targetX = Qt.binding(() => placeX());
        targetY = Qt.binding(() => placeY());
        x = Qt.binding(() => targetX);
        y = Qt.binding(() => targetY);
    }
    function commitDrop() {
        if (!dropPending) return;
        dropPending = false;
        const moved = Math.abs(x - pressPos.x) + Math.abs(y - pressPos.y) >= 1;
        if (moved && uid) {
            const c = WidgetRegistry.snap(x, y, width, height, scaledScreenWidth, scaledScreenHeight);
            // stored in this screen's frame (refW / refH), so other screens can anchor it
            WidgetRegistry.updateInstance(uid, { x: c.x, y: c.y, refW: Math.round(scaledScreenWidth), refH: Math.round(scaledScreenHeight) });
        }
        rebind();          // x/y animate from the drop point to the snapped place (move spring)
        root.dropped();
    }
    onClicked: mouse => {
        if (mouse.button !== Qt.RightButton || preview) return;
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
        const c = x + width / 2;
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
    // played on the first frames the user sees (it used to be caught mid-way, a 40 px mini cookie)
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
    function updateLive() { live = visible && (preview || (desktopShown && outputAwake && !foldAway)); }
    // (a store preview is live too, so it shows real values while the sheet is open)
    onVisibleChanged: updateLive()
    onDesktopShownChanged: updateLive()
    onOutputAwakeChanged: { updateLive(); if (outputAwake) { wakeSnap = true; wakeSnapTimer.restart(); } } // + P4-49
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
        if (!preview) HomeServerData.widgetCount -= 1;
        for (const kind of registeredPolls) HomeServerData.addUser(kind, -1);
        if (registered) CookiePulse.release();
    }
}
