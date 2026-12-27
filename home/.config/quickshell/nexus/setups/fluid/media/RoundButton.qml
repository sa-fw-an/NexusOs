import qs.modules.common
import qs.modules.common.motion
import qs.modules.common.widgets
import qs.modules.common.widgets.states
import QtQuick

// A round button with one symbol; a little squarer while pressed.
Rectangle {
    id: root
    property string symbol: ""
    property string name: ""
    property real iconSize: 22
    property color ink: Appearance.m3colors.m3onSurface
    signal clicked()
    width: 36; height: 36
    radius: mouse.pressed ? height * 0.3 : height / 2
    color: "transparent"
    opacity: enabled ? 1 : 0.38
    Behavior on radius { Anim { type: Anim.FastSpatial } }
    HoverLayer { hovered: mouse.containsMouse; pressed: mouse.pressed; tint: root.ink }
    MaterialSymbol { anchors.centerIn: parent; text: root.symbol; iconSize: root.iconSize; fill: 1; color: root.ink; animateChange: true }
    MouseArea { id: mouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.clicked() }
    activeFocusOnTab: true
    Keys.onPressed: event => { if ([Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(event.key)) { root.clicked(); event.accepted = true; } }
    Accessible.role: Accessible.Button
    Accessible.name: root.name
    Accessible.onPressAction: root.clicked()
    FocusRing { show: root.activeFocus }
}
