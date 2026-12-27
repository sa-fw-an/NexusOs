// From impasto (github.com/andreumassanet/impasto), components/NotchOutline.qml. GPL-3.0.
import QtQuick
import QtQuick.Shapes

import "../theme"

Item {
    id: root

    property real shapeLeft: 0
    property real shapeRight: 0
    property real shapeHeight: 0
    property real radius: 0
    property color color: Theme.border
    property int inset: 0

    readonly property real fillet: Theme.radiusNotch * 2
    readonly property real r: Math.max(0, Math.min(root.radius,
        (root.shapeRight - root.shapeLeft) / 2, root.shapeHeight - root.fillet))

    readonly property real d: root.inset + 0.5
    readonly property real ri: Math.max(0, root.r - root.d)

    anchors.fill: parent

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeWidth: 1
            strokeColor: root.color
            fillColor: "transparent"
            capStyle: ShapePath.FlatCap

            startX: root.shapeLeft - root.fillet
            startY: -root.d

            PathArc {
                x: root.shapeLeft + root.d
                y: root.fillet
                radiusX: root.fillet + root.d
                radiusY: root.fillet + root.d
            }
            PathLine { x: root.shapeLeft + root.d; y: root.shapeHeight - root.r }
            PathArc {
                x: root.shapeLeft + root.r
                y: root.shapeHeight - root.d
                radiusX: root.ri
                radiusY: root.ri
                direction: PathArc.Counterclockwise
            }
            PathLine { x: root.shapeRight - root.r; y: root.shapeHeight - root.d }
            PathArc {
                x: root.shapeRight - root.d
                y: root.shapeHeight - root.r
                radiusX: root.ri
                radiusY: root.ri
                direction: PathArc.Counterclockwise
            }
            PathLine { x: root.shapeRight - root.d; y: root.fillet }
            PathArc {
                x: root.shapeRight + root.fillet
                y: -root.d
                radiusX: root.fillet + root.d
                radiusY: root.fillet + root.d
            }
        }
    }
}
