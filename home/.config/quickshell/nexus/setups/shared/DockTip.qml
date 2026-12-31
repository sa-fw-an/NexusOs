import QtQuick
import qs.modules.common.motion

// The name over the icon under the pointer. The setup puts its own kind of text in it, with panel.overName.
Rectangle {
    id: tip
    required property DockWindow panel
    property real gap: 6 // to the dock
    visible: opacity > 0
    opacity: panel.tipShown ? 1 : 0
    Behavior on opacity { Anim { type: Anim.FastEffects } }
    x: Math.round(panel.overMiddle - width / 2)
    y: parent.height - panel.full - height - gap
}
