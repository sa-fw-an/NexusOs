import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs
import qs.services
import qs.services.core
import qs.modules.common
import qs.modules.common.functions

// The visualiser along the lower edge. A window of its own, so that its ticks do not repaint the wallpaper's.
Variants {
    id: root
    property real tall: 112 // up to the lowest row of cards
    property real base: 0
    model: Screens.screens
    PanelWindow {
        id: win
        required property ShellScreen modelData
        readonly property int workspace: Hyprland.monitorFor(modelData)?.activeWorkspace?.id ?? -1
        readonly property bool covered: HyprlandData.windowList.some(c => c.workspace?.id === win.workspace && !c.hidden)
        screen: modelData
        // The wallpaper's window is mapped anew at the start and after a lock; the last one mapped lies on top
        property bool settled: false
        visible: settled && !GlobalStates.screenLocked
        Timer {
            interval: 700
            running: !GlobalStates.screenLocked
            onRunningChanged: if (running) win.settled = false
            onTriggered: win.settled = true
        }
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        anchors { left: true; right: true; bottom: true }
        implicitHeight: root.tall
        WlrLayershell.layer: WlrLayer.Bottom
        WlrLayershell.namespace: "nexus-setup-bars"
        mask: Region {}
        Visualiser {
            anchors.fill: parent
            base: root.base
            thick: root.base > 0 ? 9 : 4
            low: root.base > 0 ? ColorUtils.mix(Appearance.colors.colPrimary, Appearance.colors.colPrimaryContainer, 0.75) : Appearance.colors.colPrimaryContainer
            live: win.visible && !win.covered && HyprlandData.screensOn
        }
    }
}
