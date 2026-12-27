pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs
import qs.services
import qs.modules.ii.background.widgets
import qs.services.perfcount

/**
 * Every desktop widget of one screen, on ONE surface (Bottom layer: above the wallpaper, below the windows).
 * It is as large as the screen and stays so: picking a widget up, moving it and letting it go change neither its size
 * nor its layer, exactly like the clock in the wallpaper window. (Each widget used to have a small surface of its own
 * that grew to the whole screen and changed layer when it was picked up; both could show an old picture for a frame.)
 * A widget's tick repaints this surface only, not the wallpaper. Clicks beside the widgets reach the desktop.
 */
PanelWindow {
    id: win
    required property var bgScreen
    property var monitor: null          // HyprlandMonitor of this screen
    // pause (no polls, no motion) while a window covers this screen's workspace
    readonly property int activeWs: monitor?.activeWorkspace?.id ?? -1
    readonly property bool covered: HyprlandData.windowList.some(c => c.workspace?.id === win.activeWs && !c.hidden)
    readonly property string screenName: bgScreen?.name ?? ""
    readonly property var session: WidgetRegistry.session
    readonly property bool byKeys: session.on && session.mode === "keys" && session.screenName === win.screenName

    screen: bgScreen
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.namespace: "nexus-widget"
    // for Esc. Not Exclusive with a button down: Hyprland then releases the button
    WlrLayershell.keyboardFocus: byKeys ? WlrKeyboardFocus.Exclusive : session.on && session.screenName === win.screenName ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    anchors { top: true; left: true; right: true; bottom: true }
    FrameTap { name: "widget" } // per-window frame counter (no connection unless perfProbe runs)

    // The wallpaper window is on the same layer and gets re-added on top whenever it maps (startup, after the lock moves
    // it to Overlay and back). Hyprland stacks a layer surface above the ones mapped before it, so show 200 ms AFTER it.
    readonly property bool wanted: !GlobalStates.screenLocked && spots.count > 0
    property bool shown: false
    onWantedChanged: if (!wanted) { if (byKeys) WidgetRegistry.cancelMove(); shown = false; showDelay.stop(); } else showDelay.restart()
    Timer { id: showDelay; interval: 200; onTriggered: win.shown = win.wanted }
    Component.onCompleted: if (wanted) showDelay.start()
    visible: shown

    // input over the widgets only. A widget being carried keeps the pointer wherever it goes (the button is down).
    property list<Region> hits: []
    function syncHits() {
        const l = [];
        for (let i = 0; i < spots.count; i++) { const s = spots.itemAt(i); if (s) l.push(s.hitRegion); }
        hits = l;
    }
    Region { id: widgetsOnly; regions: win.hits }
    mask: byKeys ? null : widgetsOnly

    Item {
        id: canvas
        anchors.fill: parent
        focus: true
        Keys.onPressed: event => {
            const s = win.session, k = event.key;
            if (!s.on || s.screenName !== win.screenName) return;
            event.accepted = true;
            if (k === Qt.Key_Escape) { for (let i = 0; i < spots.count; i++) spots.itemAt(i)?.w?.cancelMove(); WidgetRegistry.cancelMove(); }
            else if (!win.byKeys) event.accepted = false;
            else if (k === Qt.Key_Left) s.step(-1, 0);
            else if (k === Qt.Key_Right) s.step(1, 0);
            else if (k === Qt.Key_Up) s.step(0, -1);
            else if (k === Qt.Key_Down) s.step(0, 1);
            else if (k === Qt.Key_Plus || k === Qt.Key_Equal) WidgetRegistry.resizeStep(1);
            else if (k === Qt.Key_Minus) WidgetRegistry.resizeStep(-1);
            else if (k === Qt.Key_Delete) { const uid = s.uid; WidgetRegistry.cancelMove(); WidgetRegistry.removeInstance(uid); }
            else if (k === Qt.Key_Return || k === Qt.Key_Enter || k === Qt.Key_Space) WidgetRegistry.finishMove();
            else event.accepted = false;
        }
        MouseArea { // while the keys move it: a click drops it, a right click puts it back
            anchors.fill: parent
            z: 1000
            enabled: win.byKeys
            visible: enabled
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: mouse => mouse.button === Qt.RightButton ? WidgetRegistry.cancelMove() : WidgetRegistry.finishMove()
        }
        Repeater {
            id: spots
            model: WidgetRegistry.instanceModel
            onItemAdded: Qt.callLater(win.syncHits)
            onItemRemoved: Qt.callLater(win.syncHits)
            delegate: WidgetSpot {
                bgScreen: win.bgScreen
                desktopShown: win.wanted && !win.covered
                ready: win.shown
            }
        }
        Item { // frame times of a test move (desktopWidgets dragStats)
            id: probe
            visible: false
            Connections {
                target: probe.Window.window
                enabled: WidgetRegistry.simUid !== ""
                function onFrameSwapped() { WidgetRegistry.countFrame(WidgetRegistry.simUid); }
            }
        }
    }
}
