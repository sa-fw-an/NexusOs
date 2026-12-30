import QtQuick
import qs.modules.common
import qs.modules.common.motion
import qs.modules.common.widgets.states

// A round or capsule key.
Rectangle {
    id: root
    property string icon: ""
    property real iconSize: 18
    property string text: ""
    property bool on: false
    property bool bare: false
    property string name: text
    readonly property alias hovered: area.containsMouse
    signal pressed()
    signal pressedRight()
    implicitWidth: text !== "" ? line.width + 28 : 34
    implicitHeight: 34
    radius: height / 2
    opacity: enabled ? 1 : 0.35
    color: on ? Look.accent : area.pressed ? Look.fillDown : area.containsMouse ? Look.fillHover : bare ? "transparent" : Look.fill
    scale: area.pressed ? 0.95 : 1
    Behavior on color { ColorAnimation { duration: Appearance.animation.motion.effect(120) } }
    Behavior on scale { Anim { type: Anim.FastSpatial } }
    Row {
        id: line
        anchors.centerIn: parent
        spacing: 8
        Icon { visible: root.icon !== ""; anchors.verticalCenter: parent.verticalCenter; text: root.icon; size: root.iconSize; color: root.on ? Look.overAccent : Look.ink }
        Words { visible: root.text !== ""; anchors.verticalCenter: parent.verticalCenter; text: root.text; size: 13; font.weight: Font.Medium; color: root.on ? Look.overAccent : Look.ink }
    }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: mouse => mouse.button === Qt.RightButton ? root.pressedRight() : root.pressed()
    }
    activeFocusOnTab: true
    Keys.onPressed: event => { if ([Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(event.key) && !event.modifiers) { root.pressed(); event.accepted = true; } }
    FocusRing { show: root.activeFocus }
    Accessible.role: Accessible.Button
    Accessible.name: root.name
    Accessible.onPressAction: root.pressed()
}
