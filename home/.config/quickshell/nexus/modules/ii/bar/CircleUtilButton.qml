import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.motion
import QtQuick
import Quickshell

RippleButton {
    id: button

    required default property Item content
    property string tip: ""
    // named for AT-SPI / Orca (the bar exposed only unnamed frames; GNOME Shell panel buttons name themselves)
    Accessible.name: button.tip

    implicitHeight: Math.max(content.implicitHeight, 26, content.implicitHeight)
    implicitWidth: implicitHeight
    contentItem: content

    // the same small hover box as the clock group, battery and status button (Settings: flat boxes,
    // no circles / pills); no 110 % hover zoom (nothing else in the bar grows), a light press dip only
    buttonRadius: Appearance.rounding.small
    transformOrigin: Item.Center
    scale: button.down ? 0.94 : 1.0
    Behavior on scale {
        Anim { type: Anim.FastSpatial }
    }

    // the tip is a PopupToolTip under the button. It is created on the icon
    // (children of this file land in the `content` default property, so a child tooltip never showed),
    // and a popup window is not clipped by the short bar surface the way a ToolTip is.
    property Component tipComponent: PopupToolTip {
        text: button.tip
        extraVisibleCondition: button.hovered && button.tip.length > 0
        anchorEdges: Config.options.bar.bottom ? Edges.Top : Edges.Bottom
    }
    Component.onCompleted: if (button.content) button.tipComponent.createObject(button.content)
}
