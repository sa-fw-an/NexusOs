import QtQuick
import Quickshell
import Quickshell.Wayland
import qs
import qs.services
import qs.modules.common
import qs.modules.ii.background.widgets
import qs.services.perfcount

/**
 * One desktop widget instance in its OWN layer-shell surface (Bottom layer, above the wallpaper,
 * below windows), so a widget tick repaints only this surface, not the full-screen wallpaper.
 *
 * The surface is anchored at the screen's top-left with zero margins and NEVER moves: the widget
 * sits at its real screen coordinates exactly like the cookie clock does in the wallpaper window.
 * Only the surface SIZE changes (it reaches the widget's bottom-right corner + pad; full screen
 * only while the widget is dragged and until the drop spring settles: a click never resizes it). A size change from a fixed top-left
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
    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.namespace: "nexus-widget"
    FrameTap { name: "widget" } // per-window frame counter (no connection unless perfProbe runs)
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    anchors { top: true; left: true }

    readonly property int pad: 28
    readonly property Item w: loader.item
    readonly property bool holding: w?.holding ?? false
    readonly property bool folded: w?.foldAway ?? false
    readonly property int sw: bgScreen?.width ?? 1920
    readonly property int sh: bgScreen?.height ?? 1080

    // Full screen only while a real DRAG runs (and until the drop spring settles), never on a plain press:
    // a click used to resize the surface twice (full on press, shrink 800 ms after release) and Hyprland
    // could show the old buffer in the new geometry for a frame, which read as the widget jumping from
    // the top-left corner. drag.active turns on only past the drag threshold (Qt startDragDistance); the
    // pointer stays grabbed by the pressed MouseArea meanwhile, so the small surface never loses it.
    // (DMS DesktopPluginWrapper keeps a widget-sized surface too and changes it only while dragging.)
    readonly property bool dragging: (w?.drag?.active ?? false) || (w?.simDrag ?? false)
    property bool full: false
    onDraggingChanged: if (dragging) { shrinkLater.stop(); full = true; }
    Connections { target: win.w; ignoreUnknownSignals: true; function onDropped() { if (win.full) shrinkLater.restart(); } }
    Timer { id: shrinkLater; interval: 800; onTriggered: if (!win.dragging) win.full = false }

    // size: up to the widget's bottom-right corner (+ the folded rect while folded)
    readonly property size need: {
        if (!w || w.width <= 0) return Qt.size(1, 1);
        let right = w.x + w.width, bottom = w.y + w.height;
        if (folded) right = Math.max(right, right + w.foldDx);
        return Qt.size(Math.min(sw, Math.ceil(right + pad)), Math.min(sh, Math.ceil(bottom + pad)));
    }
    implicitWidth: full ? sw : need.width
    implicitHeight: full ? sh : need.height

    // input only over the widget (whole surface while dragged)
    Item { id: hit; x: win.w ? win.w.x - 6 : 0; y: win.w ? win.w.y - 6 : 0; width: win.w ? win.w.width + 12 : 0; height: win.w ? win.w.height + 12 : 0 }
    property Region hitRegion: Region { item: hit }
    mask: full ? null : hitRegion

    // The wallpaper window is on the same Bottom layer and gets re-added on top whenever it maps
    // (startup, after fullscreen, after the lock moves it to Overlay and back). Hyprland stacks a
    // layer surface above the ones mapped before it, so show 200 ms AFTER the wallpaper (re)maps.
    readonly property bool wanted: desktopShown && !GlobalStates.screenLocked
    property bool shown: false
    onWantedChanged: if (!wanted) { shown = false; showDelay.stop(); } else showDelay.restart()
    Timer { id: showDelay; interval: 200; onTriggered: win.shown = win.wanted }
    Component.onCompleted: showDelay.start()
    visible: shown

    Item {
        id: canvas
        width: win.sw
        height: win.sh
        Item { // frame times of a simulated drag (desktopWidgets dragStats)
            id: probe
            visible: false
            Connections {
                target: probe.Window.window
                enabled: win.w?.simDrag ?? false
                function onFrameSwapped() { WidgetRegistry.dragFrames.push(Date.now()); }
            }
        }
        Rectangle { // where the widget lands when it is dropped now
            readonly property var to: win.w && win.full ? WidgetRegistry.snap(win.w.x, win.w.y, win.w.width, win.w.height, win.sw, win.sh) : null
            visible: win.dragging && to !== null
            x: to?.x ?? 0; y: to?.y ?? 0
            width: to?.w ?? 0; height: to?.h ?? 0
            radius: win.w?.look.radius ?? 0
            color: Qt.alpha(Appearance.colors.colPrimary, 0.14)
            border.width: 1
            border.color: Qt.alpha(Appearance.colors.colPrimary, 0.7)
        }
        RegistryWidgetLoader {
            id: loader
            instanceUid: win.uid
            instanceType: win.type
            bgScreen: win.bgScreen
            desktopShown: win.desktopShown && !win.covered
            hostOffsetX: 0
            hostOffsetY: 0
        }
    }
}
