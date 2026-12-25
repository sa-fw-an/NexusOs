import QtQuick
import Quickshell
import Quickshell.Wayland
import qs
import qs.services
import qs.modules.ii.background.widgets
import qs.modules.ii.background.widgets.place
import qs.services.perfcount
import qs.modules.common.motion

/**
 * One desktop widget instance in its OWN layer-shell surface (Bottom layer, above the wallpaper,
 * below windows), so a widget tick repaints only this surface, not the full-screen wallpaper.
 *
 * The surface is anchored at the screen's top-left with zero margins and NEVER moves: the widget
 * sits at its real screen coordinates exactly like the cookie clock does in the wallpaper window.
 * Only the surface SIZE changes (it reaches the widget's bottom-right corner + pad; full screen
 * only while the widget is moved or resized and until it has settled: a click never resizes it). A size change from a fixed top-left
 * origin never re-bases the content, so nothing can flash at the top-left (moving the origin did).
 * Input is limited to the widget's rect, so clicks elsewhere reach the desktop.
 */
PanelWindow {
    id: win
    required property string uid
    required property string type
    required property var bgScreen
    property bool desktopShown: true
    property var monitor: null          // HyprlandMonitor of this screen
    // pause (no polls, no motion) while a window covers this screen's workspace
    readonly property int activeWs: monitor?.activeWorkspace?.id ?? -1
    readonly property bool covered: HyprlandData.windowList.some(c => c.workspace?.id === win.activeWs && !c.hidden)

    screen: bgScreen
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: moving ? WlrLayer.Top : WlrLayer.Bottom
    WlrLayershell.namespace: "nexus-widget"
    FrameTap { name: "widget" } // per-window frame counter (no connection unless perfProbe runs)
    WlrLayershell.keyboardFocus: onTop ? WlrKeyboardFocus.Exclusive
        : moving ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None // for Esc. Not Exclusive with a button down: Hyprland then releases the button
    anchors { top: true; left: true }

    readonly property int pad: 28
    readonly property Item w: loader.item
    readonly property bool folded: w?.foldAway ?? false
    readonly property int sw: bgScreen?.width ?? 1920
    readonly property int sh: bgScreen?.height ?? 1080
    readonly property string screenName: bgScreen?.name ?? ""

    // Full screen only while something is really moved (and until it has settled), never on a plain press:
    // that would resize the surface twice, and Hyprland can show the old buffer in the new geometry for a frame,
    // which reads as the widget jumping from the top-left corner. The pointer stays grabbed by the
    // pressed MouseArea meanwhile, so the small surface never loses it.
    readonly property var session: WidgetRegistry.session
    readonly property bool mine: session.on && session.uid === win.uid && session.screenName === win.screenName
    readonly property bool byKeys: mine && session.mode === "keys"
    readonly property bool moving: (w?.moving ?? false) || byKeys
    property bool full: false
    readonly property bool onTop: byKeys
    onMovingChanged: if (moving) { settle.stop(); full = true; } else settle.restart()
    Timer { id: settle; interval: 800; onTriggered: if (!win.moving) { win.full = false; win.kept = win.need; } }

    // Size: up to the widget's bottom-right corner (+ the folded rect while folded), from the place it goes to,
    // not from its animated position. It grows at once, covers the way, and shrinks once after the movement:
    // two size changes per move instead of one per frame.
    readonly property size need: {
        if (!w || w.width <= 0) return Qt.size(1, 1);
        // the size it goes to: with the animated one the surface changed at every frame
        let right = w.targetX + (w.box?.w ?? w.width), bottom = w.targetY + (w.box?.h ?? w.height);
        if (folded) right = Math.max(right, right + w.foldDx);
        if (note.visible) bottom += note.height + 8;
        return Qt.size(Math.min(sw, Math.ceil(right + pad)), Math.min(sh, Math.ceil(bottom + pad)));
    }
    property size kept: Qt.size(1, 1)
    onNeedChanged: { kept = Qt.size(Math.max(kept.width, need.width), Math.max(kept.height, need.height)); settle.restart(); }
    implicitWidth: full ? sw : Math.max(kept.width, need.width)
    implicitHeight: full ? sh : Math.max(kept.height, need.height)

    // input only over the widget (whole surface while dragged)
    Item { id: hit; x: win.w ? win.w.targetX - 6 : 0; y: win.w ? win.w.targetY - 6 : 0; width: win.w && !win.leaving ? win.w.width + 12 : 0; height: win.w && !win.leaving ? win.w.height + 12 : 0 }
    property Region hitRegion: Region { item: hit }
    mask: moving ? null : hitRegion

    // The wallpaper window is on the same Bottom layer and gets re-added on top whenever it maps
    // (startup, after fullscreen, after the lock moves it to Overlay and back). Hyprland stacks a
    // layer surface above the ones mapped before it, so show 200 ms AFTER the wallpaper (re)maps.
    readonly property bool wanted: desktopShown && !GlobalStates.screenLocked
    property bool shown: false
    // Added now (not at login): the wallpaper is long there, so no waiting, and it is seen growing in. Removed: the other way.
    readonly property bool leaving: WidgetRegistry.leaving[uid] !== undefined
    property bool arrived: !WidgetRegistry.started
    property real presence: arrived && !leaving ? 1 : 0
    Behavior on presence { Anim { type: win.leaving ? Anim.EmphasizedAccel : Anim.EmphasizedDecel } }
    onShownChanged: if (shown) arrived = true
    onWantedChanged: if (!wanted) { if (mine) { w?.cancelMove(); WidgetRegistry.cancelMove(); } shown = false; showDelay.stop(); } else showDelay.restart()
    Timer { id: showDelay; interval: 200; onTriggered: win.shown = win.wanted }
    Component.onCompleted: if (arrived) showDelay.start(); else shown = wanted
    visible: shown

    Item {
        id: canvas
        width: win.sw
        height: win.sh
        focus: true
        Keys.onPressed: event => {
            if (!win.mine) return;
            const k = event.key, s = win.session;
            event.accepted = true;
            if (k === Qt.Key_Escape) { if (win.byKeys) WidgetRegistry.cancelMove(); else win.w?.cancelMove(); }
            else if (!win.byKeys) event.accepted = false;
            else if (k === Qt.Key_Left) s.step(-1, 0);
            else if (k === Qt.Key_Right) s.step(1, 0);
            else if (k === Qt.Key_Up) s.step(0, -1);
            else if (k === Qt.Key_Down) s.step(0, 1);
            else if (k === Qt.Key_Plus || k === Qt.Key_Equal) WidgetRegistry.resizeStep(1);
            else if (k === Qt.Key_Minus) WidgetRegistry.resizeStep(-1);
            else if (k === Qt.Key_Delete) { WidgetRegistry.cancelMove(); WidgetRegistry.removeInstance(win.uid); }
            else if (k === Qt.Key_Return || k === Qt.Key_Enter || k === Qt.Key_Space) WidgetRegistry.finishMove();
            else event.accepted = false;
        }
        Item { // frame times of a test move (desktopWidgets dragStats)
            id: probe
            visible: false
            Connections {
                target: probe.Window.window
                enabled: WidgetRegistry.simUid !== ""
                function onFrameSwapped() { WidgetRegistry.countFrame(win.uid); }
            }
        }
        MouseArea { // while the keys move it: a click drops it, a right click puts it back
            anchors.fill: parent
            enabled: win.byKeys
            visible: enabled
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: mouse => mouse.button === Qt.RightButton ? WidgetRegistry.cancelMove() : WidgetRegistry.finishMove()
        }
        DropOutline {
            session: win.session
            shown: win.mine && win.full
            radius: win.w?.look.radius ?? 0
        }
        Item {
            anchors.fill: parent
            opacity: win.presence
            transform: Scale {
                origin.x: (win.w?.targetX ?? 0) + (win.w?.width ?? 0) / 2; origin.y: (win.w?.targetY ?? 0) + (win.w?.height ?? 0) / 2
                xScale: 0.85 + 0.15 * win.presence; yScale: xScale
            }
        RegistryWidgetLoader {
            id: loader
            instanceUid: win.uid
            instanceType: win.type
            bgScreen: win.bgScreen
            desktopShown: win.wanted && !win.covered
            hostOffsetX: 0
            hostOffsetY: 0
        }
        }
        NoteLine { // what the keys do, or why nothing changed
            id: note
            text: win.byKeys ? Translation.tr("Arrows move · + and − change the size · Enter places · Esc cancels")
                : WidgetRegistry.note?.uid === win.uid ? WidgetRegistry.note.text : ""
            visible: text !== "" && win.w !== null
            readonly property real under: (win.w?.targetY ?? 0) + (win.w?.height ?? 0) + 8
            x: Math.max(16, Math.min(win.sw - width - 16, (win.w?.targetX ?? 0) + ((win.w?.width ?? 0) - width) / 2))
            y: under + height > win.sh - 16 ? (win.w?.targetY ?? 0) - height - 8 : under
        }
    }
}
