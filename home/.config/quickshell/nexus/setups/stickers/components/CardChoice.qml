// From impasto (github.com/andreumassanet/impasto), components/CardChoice.qml. GPL-3.0.
import QtQuick
import qs.modules.common.widgets.states
import QtQuick.Layouts

import "../theme"

Item {
    id: root

    property string text: ""
    property bool chosen: false

    signal picked()

    Layout.fillWidth: true
    Layout.preferredHeight: Theme.cardRow

    Rectangle {
        anchors.fill: parent
        anchors.leftMargin: -8
        anchors.rightMargin: -8
        radius: Theme.radiusSmall
        color: mouse.pressed ? Qt.tint(Theme.surfaceHover, "#18808080") : Theme.surfaceHover
        opacity: mouse.containsMouse && !root.chosen ? 1 : 0

        Behavior on opacity { NumberAnimation { duration: Theme.durationFast } }
    }

    Text {
        anchors.left: parent.left
        anchors.right: check.left
        anchors.rightMargin: 10
        anchors.verticalCenter: parent.verticalCenter
        text: root.text
        textFormat: Text.PlainText
        elide: Text.ElideRight
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeSmall
        font.weight: root.chosen ? Font.DemiBold : Font.Normal
        color: root.chosen ? Theme.text : Theme.textMuted
    }

    Text {
        id: check

        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        visible: root.chosen
        text: "󰄬"
        font.family: Theme.fontMono
        font.pixelSize: Theme.fontSizeRegular
        color: Theme.accent
    }

    activeFocusOnTab: true
    Keys.onPressed: event => { if ([Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(event.key) && !event.modifiers) { if (!root.chosen) root.picked(); event.accepted = true } }
    FocusRing { offset: 0; show: root.activeFocus } // inside: the list is clipped
    Accessible.role: Accessible.RadioButton
    Accessible.name: root.text
    Accessible.onPressAction: if (!root.chosen) root.picked()
    Accessible.checked: root.chosen

    MouseArea {
        id: mouse

        anchors.fill: parent
        hoverEnabled: true
        cursorShape: root.chosen ? Qt.ArrowCursor : Qt.PointingHandCursor
        onClicked: {
            if (!root.chosen)
                root.picked()
        }
    }
}
