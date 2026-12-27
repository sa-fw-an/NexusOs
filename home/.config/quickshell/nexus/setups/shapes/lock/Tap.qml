import QtQuick
import qs.modules.common
import qs.modules.common.motion
import qs.modules.common.widgets

// A symbol in a Material shape that turns when it is pressed
Item {
    id: root
    property string symbol: ""
    property string name: ""
    property int shape: MaterialShape.Shape.Circle
    property bool on: false
    property real side: 44
    signal pressed()
    implicitWidth: side
    implicitHeight: side
    opacity: enabled ? 1 : 0.4
    MaterialShape {
        anchors.centerIn: parent
        implicitSize: root.side
        shape: root.shape
        color: root.on ? Appearance.colors.colPrimary : area.containsMouse ? Appearance.colors.colSecondaryContainerHover : Appearance.colors.colSecondaryContainer
        rotation: area.pressed ? 45 : 0
        scale: area.pressed ? 0.9 : 1
        Behavior on rotation { Anim { type: Anim.DefaultSpatial } }
        Behavior on scale { Anim { type: Anim.FastSpatial } }
    }
    MaterialSymbol { anchors.centerIn: parent; text: root.symbol; fill: 1; iconSize: Math.round(root.side * 0.52); color: root.on ? Appearance.colors.colOnPrimary : Appearance.colors.colOnSecondaryContainer }
    MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.pressed() }
    Accessible.role: Accessible.Button
    Accessible.name: root.name
    Accessible.onPressAction: root.pressed()
}
