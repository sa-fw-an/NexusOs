import QtQuick
import qs.modules.common
import qs.modules.common.widgets

// Material shape with a filled symbol (badges, bubbles). The shape can turn (shapeRotation)
// while the symbol stays upright. Colour from a role via Kit.
Item {
    id: root
    property string icon: ""
    property string role: "primary"
    property var shape: MaterialShape.Shape.Cookie9Sided
    property real iconSize: Appearance.font.pixelSize.huge
    property real padding: 8
    property real implicitSize: iconSize + padding * 2
    property real shapeRotation: 0
    property color color: Kit.container(role)
    property color colSymbol: Kit.onContainer(role)
    implicitWidth: implicitSize
    implicitHeight: implicitSize

    MaterialShape {
        anchors.fill: parent
        implicitSize: root.implicitSize
        shape: root.shape
        color: root.color
        rotation: root.shapeRotation
        Behavior on color { ColorAnimation { duration: Kit.med; easing.type: Easing.OutCubic } }
        Behavior on rotation { NumberAnimation { duration: Kit.slow; easing.type: Easing.OutBack; easing.overshoot: 1.2 } }
    }
    KitIcon {
        anchors.centerIn: parent
        visible: root.icon.length > 0
        text: root.icon
        iconSize: root.iconSize
        color: root.colSymbol
    }
}
