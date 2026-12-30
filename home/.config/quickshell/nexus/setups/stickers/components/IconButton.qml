// From impasto (github.com/andreumassanet/impasto), components/IconButton.qml. GPL-3.0.
import QtQuick
import qs.modules.common.widgets.states

import "../theme"

Rectangle {
    id: root

    property string icon: ""
    property int iconSize: 13
    property color iconColor: Theme.text
    property bool active: false
    property string name: ""
    property bool round: false

    signal clicked()

    implicitWidth: root.round ? 36 : 32
    implicitHeight: root.round ? 36 : 28
    radius: root.round ? height / 2 : Theme.radiusSmall
    opacity: root.enabled ? 1 : 0.3

    color: root.active ? (mouse.containsMouse ? (mouse.pressed ? Qt.darker(Theme.accentHover, 1.15) : Theme.accentHover) : Theme.accent)
        : (mouse.containsMouse ? Qt.alpha(root.iconColor, mouse.pressed ? 0.2 : 0.1) : "transparent")

    Behavior on color { ColorAnimation { duration: Theme.durationFast } }

    Text {
        anchors.centerIn: parent
        text: root.icon
        font.family: Theme.fontMono
        font.pixelSize: root.iconSize
        color: root.active ? Theme.accentText
            : root.iconColor

        Behavior on color { ColorAnimation { duration: Theme.durationFast } }
    }

    activeFocusOnTab: true
    Keys.onPressed: event => { if ([Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(event.key) && !event.modifiers) { root.clicked(); event.accepted = true } }
    FocusRing { show: root.activeFocus }
    Accessible.role: Accessible.Button
    Accessible.name: root.name
    Accessible.onPressAction: root.clicked()

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
