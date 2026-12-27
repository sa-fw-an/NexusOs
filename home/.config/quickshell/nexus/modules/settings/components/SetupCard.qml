pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// A desktop setup in Settings > Theme & colours: its picture and name
ColumnLayout {
    id: card
    required property var setup
    readonly property bool active: Setups.current === card.setup.id
    Layout.fillWidth: true
    Layout.preferredWidth: 1
    spacing: Appearance.spacing.s
    Rectangle {
        id: shot
        Layout.fillWidth: true
        implicitHeight: width * 9 / 16
        radius: Appearance.rounding.small
        color: Appearance.m3colors.m3surfaceContainer
        clip: true
        activeFocusOnTab: true
        Keys.onSpacePressed: Setups.apply(card.setup.id)
        Keys.onReturnPressed: Setups.apply(card.setup.id)
        Image {
            anchors.fill: parent
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            sourceSize.width: 480
            source: Quickshell.shellPath(`setups/${card.setup.id}/preview.webp`)
        }
        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: "transparent"
            border.width: card.active || shot.activeFocus ? 2 : 1
            border.color: card.active || shot.activeFocus ? Appearance.colors.colPrimary : Qt.alpha(Appearance.colors.colOnLayer1, cardMouse.containsMouse ? 0.35 : 0.12)
        }
        MouseArea {
            id: cardMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: Setups.apply(card.setup.id)
        }
        Accessible.role: Accessible.RadioButton
        Accessible.name: card.setup.name
        Accessible.checked: card.active
    }
    StyledText {
        Layout.fillWidth: true
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
        text: card.setup.name
        color: card.active ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer1
    }
}
