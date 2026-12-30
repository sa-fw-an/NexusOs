import QtQuick

// A word to press. Lit while it is on or under the pointer.
Rectangle {
    id: root
    property string say: ""
    property bool on: false
    property bool boxed: true // a cell of room on both sides
    property color tone: Tui.soft
    property string name: say
    readonly property alias hovered: area.containsMouse
    signal pressed()
    signal pressedRight()
    signal wheel(var event)
    implicitWidth: word.implicitWidth + (boxed ? 2 * Tui.cw : 0)
    implicitHeight: Tui.ch
    color: on ? (area.containsMouse && enabled ? Qt.tint(Tui.accent, Qt.alpha(Tui.overAccent, area.pressed ? 0.24 : 0.12)) : Tui.accent)
        : area.containsMouse && enabled ? Qt.alpha(Tui.fg, area.pressed ? 0.2 : 0.1) : "transparent"
    opacity: enabled ? 1 : 0.45
    T { id: word; x: root.boxed ? Tui.cw : 0; width: Math.min(implicitWidth, root.width - x); anchors.verticalCenter: parent.verticalCenter; text: root.say; color: root.on ? Tui.overAccent : area.containsMouse ? Tui.fg : root.tone; font.bold: root.on }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: mouse => mouse.button === Qt.RightButton ? root.pressedRight() : root.pressed()
        onWheel: e => root.wheel(e)
    }
    Accessible.role: Accessible.Button
    Accessible.name: root.name
    Accessible.onPressAction: root.pressed()
}
