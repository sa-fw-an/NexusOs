import QtQuick
import QtQuick.Shapes
import qs.modules.common

/**
 * Material 3 circular progress. See https://m3.material.io/components/progress-indicators/specs
 */
Item {
    id: root

    property int implicitSize: 30
    property int lineWidth: 2
    property real value: 0
    property color colPrimary: Appearance.style.ink ? Appearance.colors.colOnSurface : Appearance.m3colors.m3onSecondaryContainer
    property color colSecondary: Appearance.colors.colTrack
    property real gapAngle: 360 / 18
    property bool fill: false
    property int fillOverflow: 2
    property bool enableAnimation: true
    property int animationDuration: Appearance.animation.motion.scaled(800)
    property var easingType: Easing.OutCubic  // motion-lint: ignore (progress value easing; duration comes from the caller)

    implicitWidth: implicitSize
    implicitHeight: implicitSize

    // CPU: whole-percent steps. Every sub-percent change re-ran the arc animation and the
    // CurveRenderer path rebuild (pure CPU, per frame) for an invisible difference.
    property real degree: Math.round(Math.max(0, Math.min(1, value)) * 100) * 3.6
    property real centerX: root.width / 2
    property real centerY: root.height / 2
    property real arcRadius: root.implicitSize / 2 - root.lineWidth
    property real startAngle: -90

    Behavior on degree {
        enabled: root.enableAnimation
        NumberAnimation {
            duration: root.animationDuration
            easing.type: root.easingType
        }

    }

    Loader {
        active: root.fill
        anchors.fill: parent
        
        sourceComponent: Rectangle {
            radius: 9999
            color: root.colSecondary
        }
    }

    Shape {
        anchors.fill: parent
        layer.enabled: true
        layer.smooth: true
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            id: secondaryPath
            strokeColor: secondaryArc.sweepAngle < 0 ? root.colSecondary : "transparent"
            strokeWidth: root.lineWidth
            capStyle: ShapePath.RoundCap
            fillColor: "transparent"
            PathAngleArc {
                id: secondaryArc
                centerX: root.centerX
                centerY: root.centerY
                radiusX: root.arcRadius
                radiusY: root.arcRadius
                startAngle: root.startAngle - root.gapAngle
                sweepAngle: Math.min(0, root.degree + 2 * root.gapAngle - 360) // nearly full: no room for the rest, it went the other way
            }
        }
        ShapePath {
            id: primaryPath
            strokeColor: root.colPrimary
            strokeWidth: root.lineWidth
            capStyle: ShapePath.RoundCap
            fillColor: "transparent"
            PathAngleArc {
                centerX: root.centerX
                centerY: root.centerY
                radiusX: root.arcRadius
                radiusY: root.arcRadius
                startAngle: root.startAngle
                sweepAngle: root.degree
            }
        }
    }

}
