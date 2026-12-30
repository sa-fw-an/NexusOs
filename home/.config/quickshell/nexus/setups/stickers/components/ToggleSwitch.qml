// From impasto (github.com/andreumassanet/impasto), components/ToggleSwitch.qml. GPL-3.0.
import QtQuick
import qs.modules.common.widgets.states

import "../theme"

Rectangle {
    id: root

    property bool checked: false
    property string name: ""

    signal toggled(bool checked)

    implicitWidth: 40
    implicitHeight: 22
    radius: height / 2
    opacity: root.enabled ? 1 : 0.45

    Behavior on opacity { NumberAnimation { duration: Theme.durationFast } }

    color: Qt.tint(root.checked ? Theme.accent : Theme.surfaceHover, mouse.containsMouse ? (mouse.pressed ? "#30808080" : "#18808080") : "transparent")
    border.color: root.checked || mouse.containsMouse ? Theme.accent : Theme.border
    border.width: 1

    Behavior on color { ColorAnimation { duration: Theme.durationFast } }
    Behavior on border.color { ColorAnimation { duration: Theme.durationFast } }

    Rectangle {
        y: 3
        x: root.checked ? root.width - width - 3 : 3
        width: root.height - 6
        height: width
        radius: width / 2
        color: root.checked ? Theme.accentText : Theme.textMuted

        Behavior on x {
            NumberAnimation { duration: Theme.durationFast; easing.type: Theme.easing }
        }
        Behavior on color { ColorAnimation { duration: Theme.durationFast } }
    }

    activeFocusOnTab: true
    Keys.onPressed: event => { if ([Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(event.key) && !event.modifiers) { root.toggled(!root.checked); event.accepted = true } }
    FocusRing { show: root.activeFocus }
    Accessible.role: Accessible.CheckBox
    Accessible.name: root.name
    Accessible.onPressAction: root.toggled(!root.checked)
    Accessible.checked: root.checked

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        enabled: root.enabled
        cursorShape: root.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: root.toggled(!root.checked)
    }
}
