import QtQuick
import qs.modules.common
import ".."

// A sign that is only there while it matters: a recording, a shared screen, messages, updates.
Rectangle {
    id: root
    required property Look look
    property string symbol: ""
    property string text: ""
    property string name: ""
    property color tone: look.danger
    signal pressed()
    width: Math.max(30, line.width + 18); height: 30; radius: 15
    color: area.containsMouse ? Qt.tint(look.surface, area.pressed ? look.fillDown : look.fill) : look.surface
    Behavior on color { ColorAnimation { duration: Appearance.animation.motion.effect(100) } }
    Row {
        id: line
        anchors.centerIn: parent
        spacing: 5
        Symbol { look: root.look; anchors.verticalCenter: parent.verticalCenter; size: 16; fill: 1; text: root.symbol; color: root.tone }
        Label { look: root.look; visible: text !== ""; anchors.verticalCenter: parent.verticalCenter; text: root.text; size: 12.5; font.weight: Font.DemiBold; color: root.tone }
    }
    MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.pressed() }
    Accessible.role: Accessible.Button
    Accessible.name: root.name
    Accessible.onPressAction: root.pressed()
}
