import QtQuick
import qs.modules.common
import qs.modules.ii.background.widgets.kit

// A number with its unit on the same baseline, and an optional small icon before it.
Row {
    id: v
    required property Look look
    property string value: ""
    property string unit: ""
    property string icon: ""
    property int size: look.value
    property color tint: look.fg
    spacing: 3
    KitIcon {
        visible: v.icon.length > 0
        anchors.verticalCenter: num.verticalCenter
        text: v.icon
        iconSize: 16
        color: v.look.sub
        rightPadding: 3
    }
    MorphText {
        id: num
        text: v.value
        font.family: v.look.num
        font.pixelSize: v.size
        font.weight: v.look.ink ? Font.Bold : Font.DemiBold
        font.features: ({ "tnum": 1 })
        color: v.tint
    }
    KitText {
        visible: v.unit.length > 0
        anchors.baseline: num.baseline
        text: v.unit
        font.family: v.look.font
        font.pixelSize: v.size > 30 ? 20 : v.look.caption
        font.weight: Font.Medium
        color: v.look.sub
    }
}
