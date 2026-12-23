import qs
import qs.modules.common
import qs.modules.common.widgets
import qs.services
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.services.perfcount

// One window per screen edge with both of its corners: every window costs its own GL contexts and shaders
// (6 MB and a render thread each), and four of them held 23x23 px.
PanelWindow {
    id: cornerStrip
    property var brightnessMonitor: Brightness.getMonitorForScreen(screen)
    property bool fullscreen
    required property bool bottomEdge
    required property var actionForCorner // corner -> function(screen)
    readonly property bool deadPixel: Config.options.interactions.deadPixelWorkaround.enable
    visible: (Config.options.appearance.fakeScreenRounding === 1 || (Config.options.appearance.fakeScreenRounding === 2 && !fullscreen))

    exclusionMode: ExclusionMode.Ignore
    mask: Region {
        Region { item: leftCorner.openArea }
        Region { item: rightCorner.openArea }
    }
    WlrLayershell.namespace: "quickshell:screenCorners"
    FrameTap { name: "screenCorners" } // per-window frame counter (no connection unless perfProbe runs)
    WlrLayershell.layer: WlrLayer.Overlay
    color: "transparent"

    anchors { top: !cornerStrip.bottomEdge; bottom: cornerStrip.bottomEdge; left: true; right: true }
    margins {
        right: cornerStrip.deadPixel * -1
        bottom: (cornerStrip.deadPixel && cornerStrip.bottomEdge) * -1
    }
    implicitHeight: Math.max(leftCorner.implicitHeight, rightCorner.implicitHeight)

    EdgeCorner {
        id: leftCorner
        win: cornerStrip
        corner: cornerStrip.bottomEdge ? RoundCorner.CornerEnum.BottomLeft : RoundCorner.CornerEnum.TopLeft
        anchors.left: parent.left
    }
    EdgeCorner {
        id: rightCorner
        win: cornerStrip
        corner: cornerStrip.bottomEdge ? RoundCorner.CornerEnum.BottomRight : RoundCorner.CornerEnum.TopRight
        anchors.right: parent.right
    }
}
