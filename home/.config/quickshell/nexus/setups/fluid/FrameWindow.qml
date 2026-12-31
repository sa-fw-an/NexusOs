pragma ComponentBehavior: Bound
import qs
import qs.services
import qs.services.dashboard
import qs.services.perfcount
import qs.modules.common
import qs.modules.common.motion
import qs.modules.ii.bar as Shared
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import "."
import "bar"
import "blob"
import "panels"
import "popouts"

// Layout from caelestia-dots/shell, modules/drawers (ContentWindow, Panels, PanelBlobs, Interactions, Exclusions), GPL-3.0.
// One window over the whole screen: the frame, the bar in it, and the panels that flow out of it. The desktop stays
// reachable through the mask.
Scope {
    id: root
    required property var frame
    required property ShellScreen screen
    readonly property string name: root.screen?.name ?? ""
    readonly property HyprlandMonitor monitor: Hyprland.monitorFor(root.screen)
    readonly property bool fullscreen: (root.monitor?.activeWorkspace?.toplevels.values ?? []).some(w => w.wayland?.fullscreen)

    readonly property bool dashOpen: Dashboard.open && Dashboard.screenName === root.name
    readonly property bool sessionOpen: root.frame.sessionScreen === root.name
    readonly property bool modal: root.dashOpen && !root.frame.dashByHover || root.sessionOpen || popout.typing
    readonly property bool hasBar: GlobalStates.barOpen && (Config.options.bar.screenList.length === 0 || Config.options.bar.screenList.includes(root.name))

    Shared.BarHide { id: hide; busy: popout.shown || root.modal }

    component Edge: PanelWindow {
        screen: root.screen
        WlrLayershell.namespace: "nexus-setup-edge"
        WlrLayershell.layer: WlrLayer.Top
        color: "transparent"
        mask: Region {}
        implicitWidth: 1
        implicitHeight: 1
    }
    Edge { anchors.left: true; exclusiveZone: root.hasBar && hide.takesRoom ? 60 : 10 }
    Edge { anchors.right: true; exclusiveZone: 10 }
    Edge { anchors.top: true; exclusiveZone: 10 }
    Edge { anchors.bottom: true; exclusiveZone: 10 }

    PanelWindow {
        id: win
        screen: root.screen
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.namespace: "nexus-setup-frame"
        // under a full screen window there is no frame. It is not mapped then: a covered surface gets no frames, so it could
        // not come up again for the volume or a notification.
        visible: !root.fullscreen || root.modal || osd.open || notifs.active || dash.shown || osd.shown || session.shown || notifs.shown
        WlrLayershell.layer: root.fullscreen ? WlrLayer.Overlay : WlrLayer.Top
        WlrLayershell.keyboardFocus: notifs.replying ? WlrKeyboardFocus.Exclusive : root.modal ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
        FrameTap { name: "frame" }
        Binding { target: win.contentItem; property: "LayoutMirroring.enabled"; value: Translation.rightToLeft }
        Binding { target: win.contentItem; property: "LayoutMirroring.childrenInherit"; value: true }

        property real edge: root.fullscreen ? 0 : 10
        property real side: root.fullscreen ? 0 : root.hasBar && hide.out ? 60 : 10
        Behavior on edge { Anim {} }
        Behavior on side { Anim {} }

        mask: root.modal ? everything : parts
        Region { id: everything; item: ground }
        Region {
            id: parts
            Region { width: win.side; height: win.height }
            Region { x: win.width - win.edge; width: win.edge; height: win.height }
            Region { width: win.width; height: win.edge }
            Region { y: win.height - win.edge; width: win.width; height: win.edge }
            Region { item: dash.shown ? dash : null }
            Region { item: popout.shown ? popout : null }
            Region { item: osd.shown ? osd : null }
            Region { item: session.shown ? session : null }
            Region { item: notifs.shown ? notifs : null }
        }

        // the focus grab that takes the keyboard to the open panel and closes it on a click elsewhere
        Timer { running: root.modal; interval: 120; onTriggered: if (root.modal) GlobalFocusGrab.addDismissable(win) }
        Connections {
            target: root
            function onModalChanged() { if (!root.modal) GlobalFocusGrab.removeDismissable(win); }
        }
        Component.onDestruction: GlobalFocusGrab.removeDismissable(win)
        Connections { target: GlobalFocusGrab; function onDismissed() { win.dismiss(); } }
        function dismiss(): void {
            if (root.dashOpen) Dashboard.hide();
            if (root.sessionOpen) root.frame.sessionScreen = "";
            if (popout.typing) popout.close();
        }

        Item { id: ground; anchors.fill: parent }
        Rectangle { // the power buttons dim the screen
            anchors.fill: parent
            visible: opacity > 0
            opacity: root.sessionOpen ? 0.5 : 0
            color: Appearance.m3colors.m3scrim
            Behavior on opacity { Anim { type: Anim.DefaultEffects } }
        }
        MouseArea { anchors.fill: parent; enabled: root.modal; onPressed: win.dismiss() }

        BlobFrame {
            anchors.fill: parent
            border: win.edge
            borderLeft: win.side
            frameRadius: root.fullscreen ? 0 : 25
            shapes: [dashShape, popoutShape, osdShape, sessionShape, notifShape]
        }
        BlobShape { id: dashShape; shown: dash.shown; x: dash.x; y: dash.y; width: dash.width; height: dash.height; deformScale: 0.1 }
        BlobShape { id: popoutShape; shown: popout.shown; x: popout.x - popout.width * 0.2; y: popout.y; width: popout.width * 1.2; height: popout.height; deformScale: 0.15 }
        BlobShape { id: osdShape; shown: osd.shown; x: osd.x; y: osd.y; width: osd.width; height: osd.height; deformScale: 0.25 }
        BlobShape { id: sessionShape; shown: session.shown; x: session.x; y: session.y; width: session.width; height: session.height; deformScale: 0.2 }
        BlobShape { id: notifShape; shown: notifs.shown; x: notifs.x; y: notifs.y; width: notifs.width; height: notifs.height; deformScale: 0.15 }

        HoverHandler {
            id: pointer
            onPointChanged: win.pointerAt(point.position.x, point.position.y)
            onHoveredChanged: if (!hovered) { hide.hovered = false; popout.leave(); win.leaveDash(); osd.edgeHovered = false; }
        }
        function pointerAt(x: real, y: real): void {
            if (!pointer.hovered || root.fullscreen) return;
            hide.hovered = x < (hide.hovered ? 60 : win.edge);
            if (x < win.side && win.side > 40) bar.pointerAt(y);
            else if (popout.shown && x < popout.x + popout.width + 8 && y > popout.y - 8 && y < popout.y + popout.height + 8) popout.stay();
            else popout.leave();
            // the dashboard: a short rest on the middle of the top edge
            const inWidth = Math.abs(x - dash.centre) < dash.width / 2;
            if (inWidth && y < win.edge && !root.dashOpen && !root.modal) dashDwell.start();
            else if (!(inWidth && y < win.edge)) dashDwell.stop();
            if (inWidth && y < dash.y + dash.height + 12) dashLeave.stop();
            else win.leaveDash();
            osd.edgeHovered = x > win.width - win.edge && Math.abs(y - win.height / 2) < osd.implicitHeight / 2
                || osd.edgeHovered && x > osd.x - 8 && Math.abs(y - win.height / 2) < osd.implicitHeight / 2 + 8;
        }
        function leaveDash(): void {
            dashDwell.stop();
            if (root.dashOpen && root.frame.dashByHover && !dashLeave.running) dashLeave.start();
        }
        Timer { id: dashDwell; interval: 120; onTriggered: { root.frame.dashByHover = true; Dashboard.tab = "home"; Dashboard.show(root.name); } }
        Timer { id: dashLeave; interval: 200; onTriggered: if (root.frame.dashByHover) Dashboard.hide() }

        Bar {
            id: bar
            width: 60
            x: win.side - 60
            height: parent.height
            visible: win.side > 12
            frame: root.frame
            screen: root.screen
            monitor: root.monitor
            popout: popout
        }

        Popouts {
            id: popout
            screenName: root.name
            trayShown: bar.trayShown
            x: win.side + (-width - 5) * offset
            topEdge: win.edge
            bottomEdge: win.height - win.edge
            matrix: popoutShape.matrix
        }
        DashPanel {
            id: dash
            frame: root.frame
            screenName: root.name
            open: root.dashOpen
            readonly property real centre: (win.side + win.width - win.edge) / 2
            maxHeight: win.height - 2 * win.edge - 24
            maxWidth: win.width - win.side - win.edge - 24
            x: Math.round(centre - width / 2)
            y: win.edge + (-height - 5) * offset
            matrix: dashShape.matrix
        }
        SessionPanel {
            id: session
            open: root.sessionOpen
            x: win.width - win.edge - width
            y: Math.round((win.height - height) / 2)
            matrix: sessionShape.matrix
            onDone: root.frame.sessionScreen = ""
        }
        OsdPanel {
            id: osd
            frame: root.frame
            screen: root.screen
            property bool edgeHovered: false
            open: GlobalStates.osdVolumeOpen && ActiveScreen.name === root.name || edgeHovered && !root.sessionOpen && !root.fullscreen
            x: win.width - win.edge - session.width - width
            y: Math.round((win.height - height) / 2)
            matrix: osdShape.matrix
        }
        NotifPanel {
            id: notifs
            window: win
            screenName: root.name
            maxHeight: win.height - 2 * win.edge - 24
            x: win.width - win.edge - width
            y: win.edge
            matrix: notifShape.matrix
        }
    }
}
