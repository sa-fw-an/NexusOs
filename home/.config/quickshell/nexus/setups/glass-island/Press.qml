import QtQuick
import qs.modules.common
import qs.modules.common.motion

// A round or capsule button on glass.
Rectangle {
    id: root
    required property Look look
    property string symbol: ""
    property real symbolSize: 18
    property bool on: false
    property bool bare: false
    property string name: ""
    readonly property alias hovered: area.containsMouse
    signal activated()
    implicitWidth: 32
    implicitHeight: 32
    radius: height / 2
    opacity: enabled ? 1 : 0.35
    color: !look ? "transparent" /* the island is going */ : on ? look.accent : area.pressed ? look.fillDown : area.containsMouse ? look.fillHover : bare ? "transparent" : look.fill
    scale: area.pressed ? 0.95 : 1
    Behavior on color { ColorAnimation { duration: Appearance.animation.motion.effect(100) } }
    Behavior on scale { Anim { type: Anim.FastSpatial } }
    Symbol {
        anchors.centerIn: parent
        look: root.look
        visible: root.symbol !== ""
        text: root.symbol
        size: root.symbolSize
        fill: 1
        color: (root.on ? root.look?.overAccent : root.look?.ink) ?? "transparent"
    }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.activated()
    }
    Accessible.role: Accessible.Button
    Accessible.name: root.name
    Accessible.onPressAction: root.activated()
}
