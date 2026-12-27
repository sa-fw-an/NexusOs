// From end4-pC (https://github.com/pctrade/end4-pC, GPL-3.0), modules/common/widgets/WidgetCard.qml
import QtQuick
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets

// Plain, or glass over the wallpaper in a setup with "glass": true
Item {
    id: root
    default property alias content: inside.data
    property color color: Appearance.colors.colPrimaryContainer
    readonly property bool glass: Setups.data.glass === true
    property real radius: Appearance.rounding.verylarge
    StyledRectangularShadow { target: box }
    Rectangle {
        id: box
        anchors.fill: parent
        radius: root.radius
        color: root.color
        Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
        Loader {
            anchors.fill: parent
            active: root.glass
            sourceComponent: Glass { radius: root.radius; tint: Qt.alpha(ColorUtils.mix(Appearance.colors.colLayer0Base, root.color, 0.6), 1) }
        }
        Item { id: inside; anchors.fill: parent }
    }
}
