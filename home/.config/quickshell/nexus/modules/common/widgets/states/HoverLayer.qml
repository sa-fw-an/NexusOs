import QtQuick
import qs.modules.common

// HoverLayer: shared hover / press state layer (named apart from the older enum-only widgets/StateLayer). Adapted from caelestia-dots/shell components/StateLayer.qml
// (hover 0.08 of the content colour, press ~0.1, Behavior on the state opacity); no ripple
// (the flat Settings look), press 0.12, FastEffects timing (so Reduce motion keeps a short fade).
// Fills its parent and follows its radius; drive `hovered` / `pressed` from the parent's MouseArea.
// Provenance: ~/.config/nexusos/CREDITS.md.
Rectangle {
    id: root
    property bool hovered: false
    property bool pressed: false
    property color tint: Appearance.m3colors.m3onSurface
    readonly property real stateOpacity: root.pressed && root.hovered ? 0.12 : root.hovered ? 0.08 : 0

    anchors.fill: parent
    radius: parent?.radius ?? 0
    color: Qt.alpha(root.tint, root.stateOpacity)
    Behavior on color {
        ColorAnimation {
            duration: Appearance.animation.motion.effect(Appearance.animation.motion.fastEffects)
            easing.type: Appearance.reduceMotion ? Easing.Linear : Easing.BezierSpline
            easing.bezierCurve: Appearance.animationCurves.expressiveFastEffects
        }
    }
}
