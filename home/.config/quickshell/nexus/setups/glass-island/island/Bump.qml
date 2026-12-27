// From iNiR by snowarch (https://github.com/snowarch/inir), GPL-3.0-only
// (families/iris/field): the shape that swells out of the frame. Drawn hanging from the top edge; `up` turns it over.
import QtQuick
import QtQuick.Shapes

Item {
    id: root
    property color color
    property bool up: false
    property real edge: 8      // the frame's own thickness
    property real flank: 22    // how far it runs out along the frame on each side
    property real corner: 18
    readonly property real tall: Math.max(0, height - edge)
    readonly property real r: Math.min(corner, tall / 2, width / 2)
    readonly property real f: Math.min(flank, tall - r)
    Shape {
        x: -root.flank
        width: root.width + 2 * root.flank
        height: root.height
        preferredRendererType: Shape.CurveRenderer
        transform: Scale { yScale: root.up ? -1 : 1; origin.y: root.height / 2 }
        ShapePath {
            id: line
            readonly property real l: root.flank
            readonly property real w: root.flank + root.width
            readonly property real e: root.edge
            readonly property real h: root.height
            strokeColor: "transparent"
            fillColor: root.color
            startX: 0; startY: 0
            PathLine { x: 0; y: line.e }
            PathCubic { x: line.l; y: line.e + root.f; control1X: line.l * 0.62; control1Y: line.e; control2X: line.l; control2Y: line.e + root.f * 0.38 }
            PathLine { x: line.l; y: line.h - root.r }
            PathCubic { x: line.l + root.r; y: line.h; control1X: line.l; control1Y: line.h - root.r * 0.4; control2X: line.l + root.r * 0.4; control2Y: line.h }
            PathLine { x: line.w - root.r; y: line.h }
            PathCubic { x: line.w; y: line.h - root.r; control1X: line.w - root.r * 0.4; control1Y: line.h; control2X: line.w; control2Y: line.h - root.r * 0.4 }
            PathLine { x: line.w; y: line.e + root.f }
            PathCubic { x: line.w + line.l; y: line.e; control1X: line.w; control1Y: line.e + root.f * 0.38; control2X: line.w + line.l * 0.38; control2Y: line.e }
            PathLine { x: line.w + line.l; y: 0 }
        }
    }
}
