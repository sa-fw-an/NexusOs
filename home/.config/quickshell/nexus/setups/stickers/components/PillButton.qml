// From impasto (github.com/andreumassanet/impasto), components/PillButton.qml. GPL-3.0.
import QtQuick
import qs.modules.common.widgets.states
import QtQuick.Layouts

import "../theme"

Rectangle {
    id: root

    property string text: ""
    property var ink: Theme.islandInk
    property string icon: ""
    property string name: root.text
    property bool active: false
    property int horizontalPadding: 10

    signal clicked()

    readonly property bool filled: root.active
    readonly property color foreground: root.filled ? Theme.accentText : root.ink.text

    implicitHeight: 28
    implicitWidth: layout.implicitWidth + root.horizontalPadding * 2
    radius: Theme.radiusPill
    opacity: root.enabled ? 1 : 0.4

    color: root.filled
        ? (mouse.containsMouse ? (mouse.pressed ? Qt.darker(Theme.accentHover, 1.15) : Theme.accentHover) : Theme.accent)
        : (mouse.containsMouse ? Qt.tint(root.ink.raised, mouse.pressed ? "#30808080" : "#14808080") : root.ink.raised)
    border.color: root.filled ? Theme.accent
        : (mouse.containsMouse ? Theme.accent : root.ink.border)
    border.width: 1

    Behavior on color { ColorAnimation { duration: Theme.durationFast } }
    Behavior on border.color { ColorAnimation { duration: Theme.durationFast } }
    Behavior on opacity { NumberAnimation { duration: Theme.durationFast } }

    RowLayout {
        id: layout
        anchors.centerIn: parent
        spacing: 6

        Text {
            visible: root.icon !== ""
            text: root.icon
            font.family: Theme.fontMono
            font.pixelSize: 12
            color: root.filled ? Theme.accentText : root.ink.text
        }

        Text {
            visible: root.text !== ""
            text: root.text
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            font.weight: root.filled ? Font.DemiBold : Font.Normal
            color: root.foreground
        }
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
        enabled: root.enabled
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
