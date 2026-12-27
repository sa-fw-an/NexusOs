// From iNiR by snowarch (https://github.com/snowarch/inir), GPL-3.0-only
// (families/iris/frame): a thin frame around the screen with round inner corners; the island and the dock grow out of it.
import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import qs
import qs.services.core
import qs.modules.common
import ".."

Variants {
    model: Screens.screens
    LazyLoader {
        id: slot
        required property var modelData
        active: GlobalStates.barOpen && !GlobalStates.screenLocked
        component: PanelWindow {
            id: win
            screen: slot.modelData
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "nexus-setup-frame"
            WlrLayershell.layer: WlrLayer.Top
            anchors { top: true; bottom: true; left: true; right: true }
            mask: Region {}
            Look { id: look }
            Shape {
                id: frame
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                readonly property real e: 8
                readonly property real r: Math.max(12, look.radius)
                ShapePath {
                    strokeColor: "transparent"
                    fillColor: look.surface
                    fillRule: ShapePath.OddEvenFill
                    PathRectangle { width: frame.width; height: frame.height }
                    PathRectangle { x: frame.e; y: frame.e; width: frame.width - 2 * frame.e; height: frame.height - 2 * frame.e; radius: frame.r }
                }
            }
        }
    }
}
