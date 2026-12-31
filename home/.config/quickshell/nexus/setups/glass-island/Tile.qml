// From iNiR by snowarch (https://github.com/snowarch/inir), GPL-3.0-only
// (families/iris/widgets/IrisControlsFace.qml): a wide control with its disc, name and state.
import QtQuick
import qs.services
import qs.modules.common

Rectangle {
    id: root
    required property Look look
    required property var control // { icon, name, state, on, ready, go, more }
    readonly property bool ready: control.ready ?? true
    readonly property bool list: ready && !!control.more && width >= 80 + look.px(56) // networks or devices to choose from, where the name has room beside the arrow
    implicitHeight: 42
    radius: 11
    color: area.pressed ? look.fillDown : area.containsMouse && ready ? look.fillHover : look.quiet
    Behavior on color { ColorAnimation { duration: Appearance.animation.motion.effect(100) } }
    Rectangle {
        id: disc
        x: 7
        anchors.verticalCenter: parent.verticalCenter
        width: 28; height: 28; radius: 14
        color: root.control.on ? root.look.accent : root.look.fill
        opacity: root.ready ? 1 : 0.5
        Symbol {
            anchors.centerIn: parent
            look: root.look
            text: root.control.icon
            size: 15
            fill: root.control.on ? 1 : 0
            color: root.control.on ? root.look.overAccent : root.look.ink
        }
    }
    Column {
        anchors { left: disc.right; leftMargin: 9; right: parent.right; rightMargin: root.list ? 32 : 8; verticalCenter: parent.verticalCenter }
        Label { width: parent.width; look: root.look; text: root.control.name; size: 12.5; fontSizeMode: Text.HorizontalFit; minimumPixelSize: 10; font.weight: Font.DemiBold; color: root.ready ? root.look.ink : root.look.second }
        Label { width: parent.width; look: root.look; text: root.ready ? root.control.state : Translation.tr("Unavailable"); size: 11; color: root.look.second }
    }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        enabled: root.ready
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: mouse => mouse.button === Qt.RightButton ? root.control.more?.() : root.control.go()
    }
    Press { // a right click opens the list as well
        visible: root.list
        look: root.look
        anchors { right: parent.right; rightMargin: 3; verticalCenter: parent.verticalCenter }
        width: 28; height: 28
        bare: true
        symbol: "chevron_right"
        symbolSize: 17
        name: root.control.name
        onActivated: root.control.more()
    }
    Accessible.role: Accessible.CheckBox
    Accessible.name: root.control.name
    Accessible.checked: root.control.on
    Accessible.onPressAction: if (root.ready) root.control.go()
}
