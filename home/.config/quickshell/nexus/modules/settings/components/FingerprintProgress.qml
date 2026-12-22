pragma ComponentBehavior: Bound
import qs.modules.common.motion
import QtQuick
import QtQuick.Shapes
import qs.modules.common
import qs.modules.common.widgets

// Big enrollment graphic: one ring segment per sensor touch, and the fingerprint
// glyph filling with the accent colour from the bottom up.
//   stages / done: progress (done of stages)
//   mode: "waiting" (listening) | "idle" | "success" | "error"
//   nudge(): small shake for a rejected touch
Item {
    id: root
    property int stages: 15
    property int done: 0
    property string mode: "idle"
    property real size: 176

    readonly property real progress: stages > 0 ? Math.min(1, done / stages) : 0
    readonly property real ringWidth: 5
    readonly property real ringRadius: size / 2 - ringWidth / 2
    readonly property real gap: stages > 24 ? 3 : 6 // degrees between segments
    readonly property color colLit: mode === "error" ? Appearance.colors.colError : Appearance.colors.colPrimary
    readonly property color colUnlit: Qt.alpha(Appearance.colors.colOutlineVariant, 0.9)

    implicitWidth: size
    implicitHeight: size

    function nudge() { shake.restart(); }

    // Segmented ring
    Repeater {
        model: root.stages
        delegate: Shape {
            id: seg
            required property int index
            readonly property bool lit: root.mode === "success" || index < root.done
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: seg.lit ? root.colLit : root.colUnlit
                strokeWidth: root.ringWidth
                capStyle: ShapePath.RoundCap
                fillColor: "transparent"
                Behavior on strokeColor { CAnim { baseDuration: Appearance.animation.motion.slowEffects } }
                PathAngleArc {
                    centerX: root.size / 2; centerY: root.size / 2
                    radiusX: root.ringRadius; radiusY: root.ringRadius
                    startAngle: -90 + seg.index * 360 / root.stages + root.gap / 2
                    sweepAngle: 360 / root.stages - root.gap
                }
            }
        }
    }

    Item {
        id: center
        anchors.centerIn: parent
        width: root.size - 40
        height: width
        transform: Translate { id: shift }

        Rectangle { // flat disc
            anchors.fill: parent
            radius: width / 2
            color: root.mode === "success" ? Appearance.colors.colPrimary : Appearance.m3colors.m3surfaceContainerHighest
            Behavior on color { CAnim { baseDuration: Appearance.animation.motion.slowEffects } }
        }

        Item {
            id: glyph
            anchors.centerIn: parent
            width: Math.round(center.width * 0.62)
            height: width
            opacity: root.mode === "success" ? 0 : 1
            Behavior on opacity { Anim { type: Anim.DefaultEffects } }

            SequentialAnimation {
                running: root.mode === "waiting" && !Appearance.reduceMotion // breathing loop: off under Reduce motion
                loops: Animation.Infinite
                Anim { target: glyph; property: "scale"; to: 1.04; type: Anim.StandardLarge; baseDuration: 1300 }
                Anim { target: glyph; property: "scale"; to: 1.0; type: Anim.StandardLarge; baseDuration: 1300 }
                onRunningChanged: if (!running) glyph.scale = 1
            }

            MaterialSymbol { // unfilled ridges
                anchors.fill: parent
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                text: "fingerprint"
                iconSize: glyph.width
                color: root.mode === "error" ? Qt.alpha(Appearance.colors.colError, 0.5) : Qt.alpha(Appearance.colors.colOutline, 0.7)
                Behavior on color { CAnim { baseDuration: Appearance.animation.motion.defaultEffects } }
            }
            Item { // filled ridges, revealed bottom-up
                anchors.bottom: parent.bottom
                width: parent.width
                // the glyph's ink spans roughly the middle 5/6 of its box
                height: root.progress <= 0 ? 0 : root.progress >= 1 ? parent.height
                    : parent.height * (1 / 12 + 10 / 12 * root.progress)
                clip: true
                Behavior on height { Anim { type: Anim.Standard } }
                MaterialSymbol {
                    anchors.bottom: parent.bottom
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: glyph.width
                    height: glyph.height
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    text: "fingerprint"
                    iconSize: glyph.width
                    color: root.colLit
                }
            }
        }

        MaterialSymbol {
            anchors.centerIn: parent
            text: "check"
            iconSize: Math.round(center.width * 0.5)
            color: Appearance.colors.colOnPrimary
            opacity: root.mode === "success" ? 1 : 0
            scale: root.mode === "success" ? 1 : 0.7
            Behavior on opacity { Anim { type: Anim.DefaultEffects } }
            Behavior on scale { Anim { type: Anim.FastSpatial } }
        }
    }

    SequentialAnimation {
        id: shake
        Anim { target: shift; property: "x"; to: -6; type: Anim.StandardSmall; baseDuration: 25 }
        Anim { target: shift; property: "x"; to: 6; type: Anim.StandardSmall; baseDuration: 50 }
        Anim { target: shift; property: "x"; to: -6; type: Anim.StandardSmall; baseDuration: 50 }
        Anim { target: shift; property: "x"; to: 5; type: Anim.StandardSmall; baseDuration: 50 }
        Anim { target: shift; property: "x"; to: -4; type: Anim.StandardSmall; baseDuration: 50 }
        Anim { target: shift; property: "x"; to: 2; type: Anim.StandardSmall; baseDuration: 45 }
        Anim { target: shift; property: "x"; to: 0; type: Anim.StandardSmall; baseDuration: 30 }
    }
}
