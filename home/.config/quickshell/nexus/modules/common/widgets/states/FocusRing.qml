import QtQuick
import qs.modules.common

// Keyboard focus ring. Adapted from DMS dux-qml-common/DCommon/Widgets/FocusRing.qml
// + quickshell/Widgets/FocusRing.qml (2 px primary ring, offset outside the control, keyboard focus only).
// Put it inside the control (or its background) and bind `show`: Qt Quick Controls have `visualFocus`,
// which is true only for Tab / Backtab / shortcut focus, so a mouse click draws no ring.
// Provenance: ~/.config/nexusos/CREDITS.md.
Rectangle {
    id: root
    property bool show: false
    // on a filled button of the same colour the ring only made it look bigger: a gap of 2 px shows it
    readonly property bool sameColor: parent?.color !== undefined && parent.color.a > 0.5 && Appearance.contrast(parent.color, Appearance.colors.colFocus) < 3
    property real offset: root.sameColor ? 4 : 2
    property real baseRadius: parent?.radius ?? 0

    anchors.fill: parent
    anchors.margins: -root.offset
    radius: root.baseRadius > 0 ? root.baseRadius + root.offset : 0
    color: "transparent"
    border.width: 2
    border.color: Appearance.colors.colFocus
    visible: opacity > 0
    opacity: root.show ? 1 : 0
    Behavior on opacity {
        NumberAnimation {
            duration: Appearance.animation.motion.effect(Appearance.animation.motion.fastEffects)
            easing.type: Easing.Linear
        }
    }
}
