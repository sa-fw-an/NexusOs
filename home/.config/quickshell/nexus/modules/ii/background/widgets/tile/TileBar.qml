import QtQuick
import qs.modules.ii.background.widgets.kit

// Thin level bar. Moves only on a change of 3 % or more, so an idle card does not render.
Rectangle {
    id: bar
    required property Look look
    property real value: 0
    property color tint: look.accent
    property real shown: 0
    function follow() {
        const v = Math.max(0, Math.min(1, value || 0));
        if (Math.abs(v - shown) >= 0.03 || v === 0 || v === 1) shown = v;
    }
    onValueChanged: follow()
    Component.onCompleted: follow()
    width: parent?.width ?? 0
    height: 6
    radius: look.ink ? 0 : 3
    color: look.track
    clip: false
    Rectangle {
        width: bar.shown > 0 ? Math.max(bar.height, bar.width * bar.shown) : 0
        height: parent.height
        radius: parent.radius
        color: bar.tint
        Behavior on width { NumberAnimation { duration: Kit.slow; easing.type: Easing.OutCubic } }
    }
}
