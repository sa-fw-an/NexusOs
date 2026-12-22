import QtQuick
import Quickshell
import qs
import qs.services
import qs.services.pulse
import qs.modules.common
import qs.modules.ii.background.widgets

/**
 * Base for NexusOS desktop widgets that live as instances (background.widgets.instances).
 * Host (parent Loader) provides: instanceUid, bgScreen, desktopShown, preview, previewConfig.
 * Handles: placement + 16 px edge margin, S/M/L size, skin, right-click menu, polling
 * registration (only while visible, desktop not covered, output awake, not a store preview).
 *
 * Subclass: set `card` (a HomeCard), `polls` (["server"], ["net"]...), put content as children.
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
        : (Appearance.style?.widgetSkin ?? "").length > 0 ? Appearance.style.widgetSkin : (Config.options.background.widgets.skin ?? "cookie")
    // size: "s" / "m" / "l" scale the card; sizes listed in layoutSizes switch to another layout instead
    readonly property string sizeName: inst.size ?? "m"
    property var layoutSizes: []
    readonly property real k: layoutSizes.includes(sizeName) ? 1 : sizeName === "s" ? 0.85 : sizeName === "l" ? 1.2 : 1

    // placement: per-screen layout from the registry (edge-anchored, 16 px margin, no overlaps; RDP
    // outputs are smaller). Falls back to the plain clamp until the registry has a slot for it.
    readonly property real edge: 16
    readonly property var slot: preview || !uid ? null : WidgetRegistry.placedOn(uid, scaledScreenWidth, scaledScreenHeight)
    function placeX() { return preview ? 0 : (slot ? slot.x : Math.max(edge, Math.min(configEntry.x, scaledScreenWidth - width - edge))); }
    function placeY() { return preview ? 0 : (slot ? slot.y : Math.max(edge, Math.min(configEntry.y, scaledScreenHeight - height - edge))); }
    targetX: placeX()
    targetY: placeY()
    property bool animReady: false
    animateXPos: animReady && !pressed
    animateYPos: animReady && !pressed
    Timer { interval: 600; running: true; onTriggered: root.animReady = true }

    // size: content is drawn at 1x and scaled (text uses QtRendering so it stays crisp)
    default property alias content: holder.data
    implicitWidth: holder.childrenRect.width * k
    implicitHeight: holder.childrenRect.height * k
    Item {
        id: holder
        width: childrenRect.width
        height: childrenRect.height
        scale: root.k
        transformOrigin: Item.TopLeft
        Behavior on scale { NumberAnimation { duration: Kit.slow; easing.type: Easing.OutCubic } }
    }

    // interaction: exactly the cookie clock's drag (AbstractBackgroundWidget / AbstractWidget):
    // MouseArea drag.target follows the pointer 1:1, the press lifts it to 1.05 (base `scale`), the
    // x/y Behaviors are off while pressed, and on release it snaps to the 8 px grid (inside the 16 px
    // edge) with the shell's move spring. The host window never moves its origin (see WidgetWindow).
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
    onSimHoldChanged: if (!simHold) root.dropped()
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
            const tx = Math.max(edge, Math.min(scaledScreenWidth - width - edge, Math.round(x / 8) * 8));
            const ty = Math.max(edge, Math.min(scaledScreenHeight - height - edge, Math.round(y / 8) * 8));
            // stored in this screen's frame (refW / refH), so other screens can anchor it
            WidgetRegistry.updateInstance(uid, { x: tx, y: ty, refW: Math.round(scaledScreenWidth), refH: Math.round(scaledScreenHeight) });
        }
        rebind();          // x/y animate from the drop point to the snapped place (move spring)
        root.dropped();
    }
    onClicked: mouse => {
        if (mouse.button !== Qt.RightButton || preview) return;
        const s = root.mapToItem(null, mouse.x, mouse.y);
        WidgetRegistry.requestMenu(uid, screenName, s.x + hostOffX, s.y + hostOffY);
    }

    onWidthChanged: if (!preview && uid && width > 0) WidgetRegistry.reportSize(uid, width, height)
    onHeightChanged: if (!preview && uid && height > 0) WidgetRegistry.reportSize(uid, width, height)

    // card hookup
    property Item card: null
    property var polls: []
    Connections {
        target: root.card
        ignoreUnknownSignals: true
        function onRemoveRequested() { WidgetRegistry.removeInstance(root.uid); }
        function onSettingsRequested() { WidgetRegistry.openSettings(); }
    }
    onSkinChanged: if (card) card.skin = skin
    // replay the entrance after an unlock (GlobalStates.justUnlocked from the lock screen)
    Connections {
        target: GlobalStates
        ignoreUnknownSignals: true
        function onJustUnlocked() { if (root.live && root.card) root.card.enter(); }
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
    function updateLive() { live = !preview && visible && desktopShown && outputAwake && !foldAway; }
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
        if (card) card.skin = skin;
        if (!preview) HomeServerData.widgetCount += 1;
        updateLive();
    }
    Component.onDestruction: {
        if (!preview) HomeServerData.widgetCount -= 1;
        for (const kind of registeredPolls) HomeServerData.addUser(kind, -1);
        if (registered) CookiePulse.release();
    }
}
