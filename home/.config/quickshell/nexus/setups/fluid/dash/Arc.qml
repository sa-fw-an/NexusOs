import qs.modules.common
import qs.modules.common.motion
import QtQuick
import QtQuick.Shapes

// A round gauge: a track and its value, both with round ends and a gap between them.
Shape {
    id: root
    property real value: 0
    property real from: -90    // degrees, clockwise from three o'clock
    property real sweep: 360   // negative: the other way round
    property real stroke: 8
    property color color: Appearance.m3colors.m3primary
    property color track: Appearance.m3colors.m3secondaryContainer
    readonly property real r: (Math.min(width, height) - root.stroke) / 2
    readonly property real cap: root.r > 0 ? root.stroke / root.r * 180 / Math.PI : 0 // the angle a round end takes
    property real shown: Math.max(0, Math.min(1, root.value))
    readonly property real part: root.shown * root.sweep
    readonly property real gap: (root.shown > 0 ? root.cap * 1.9 : 0) * Math.sign(root.sweep)
    readonly property real rest: root.sweep - root.part - root.gap
    Behavior on shown { enabled: root.visible; Anim { type: Anim.StandardLarge } }
    preferredRendererType: Shape.CurveRenderer
    ShapePath {
        fillColor: "transparent"
        strokeWidth: root.stroke
        capStyle: ShapePath.RoundCap
        strokeColor: root.rest * root.sweep > 0 ? root.track : "transparent"
        PathAngleArc { centerX: root.width / 2; centerY: root.height / 2; radiusX: root.r; radiusY: root.r; startAngle: root.from + root.part + root.gap; sweepAngle: root.rest * root.sweep > 0 ? root.rest : 0 }
    }
    ShapePath {
        fillColor: "transparent"
        strokeWidth: root.stroke
        capStyle: ShapePath.RoundCap
        strokeColor: root.shown > 0 ? root.color : "transparent"
        PathAngleArc { centerX: root.width / 2; centerY: root.height / 2; radiusX: root.r; radiusY: root.r; startAngle: root.from; sweepAngle: root.part }
    }
}
