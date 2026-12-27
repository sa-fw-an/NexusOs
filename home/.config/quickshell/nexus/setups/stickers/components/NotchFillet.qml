// From impasto (github.com/andreumassanet/impasto), components/NotchFillet.qml. GPL-3.0.
import QtQuick
import QtQuick.Shapes

import "../theme"

Item {
    id: root

    property color color: Theme.island
    property bool mirrored: false

    implicitWidth: Theme.radiusNotch * 2
    implicitHeight: Theme.radiusNotch * 2

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer

        transform: Scale {
            xScale: root.mirrored ? -1 : 1
            origin.x: root.width / 2
        }

        ShapePath {
            strokeWidth: 0
            fillColor: root.color

            startX: 0
            startY: 0

            PathLine { x: root.width; y: 0 }

            PathAngleArc {
                centerX: root.width
                centerY: root.height
                radiusX: root.width
                radiusY: root.height
                startAngle: -90
                sweepAngle: -90
            }

            PathLine { x: 0; y: 0 }
        }
    }
}
