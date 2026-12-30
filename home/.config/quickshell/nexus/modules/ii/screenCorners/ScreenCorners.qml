import qs
import qs.modules.common.widgets
import qs.services.core
import qs.services.dashboard
import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.modules.ii.screenCorners.edges

Scope {
    id: screenCorners
    // with the sidebars off, a corner opens the Dashboard on the corner's own screen
    function cornerToggle(left, screen) {
        if (left ? Dashboard.leftSidebarKeys : Dashboard.rightSidebarOn) {
            if (left) GlobalStates.sidebarLeftOpen = !GlobalStates.sidebarLeftOpen;
            else GlobalStates.sidebarRightOpen = !GlobalStates.sidebarRightOpen;
        } else Dashboard.toggle(screen?.name ?? "");
    }
    property var actionForCorner: ({
        [RoundCorner.CornerEnum.TopLeft]: s => screenCorners.cornerToggle(true, s),
        [RoundCorner.CornerEnum.BottomLeft]: s => screenCorners.cornerToggle(true, s),
        [RoundCorner.CornerEnum.TopRight]: s => screenCorners.cornerToggle(false, s),
        [RoundCorner.CornerEnum.BottomRight]: s => screenCorners.cornerToggle(false, s)
    })

    Variants {
        model: Screens.screens // no FALLBACK/zero-size screens (quickshell#919)

        Scope {
            id: monitorScope
            required property var modelData
            property HyprlandMonitor monitor: Hyprland.monitorFor(modelData)

            // Hide when fullscreen
            property list<HyprlandWorkspace> workspacesForMonitor: Hyprland.workspaces.values.filter(workspace => workspace.monitor && workspace.monitor.name == monitor?.name)
            property var activeWorkspaceWithFullscreen: workspacesForMonitor.filter(workspace => ((workspace.toplevels.values.filter(window => window.wayland?.fullscreen)[0] != undefined) && workspace.active))[0]
            property bool fullscreen: activeWorkspaceWithFullscreen != undefined
            // a maximized window reaches into the corners: round ones look like a bite taken out of it
            readonly property bool maximized: workspacesForMonitor.some(ws => ws.active && ws.toplevels.values.some(w => w.wayland?.maximized && !w.wayland.minimized))

            CornerStrip {
                actionForCorner: screenCorners.actionForCorner
                screen: monitorScope.modelData
                bottomEdge: false
                fullscreen: monitorScope.fullscreen
                maximized: monitorScope.maximized
            }
            CornerStrip {
                actionForCorner: screenCorners.actionForCorner
                screen: monitorScope.modelData
                bottomEdge: true
                fullscreen: monitorScope.fullscreen
                maximized: monitorScope.maximized
            }
        }
    }
}
