pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// A desktop setup in Settings > Theme & colours: its picture and name, and for the user's own a button with more
ColumnLayout {
    id: card
    required property var setup
    readonly property bool active: Setups.current === card.setup.id
    signal more(button: Item)
    Layout.fillWidth: true
    Layout.preferredWidth: 1
    spacing: Appearance.spacing.s
    Item {
        id: shot
        Layout.fillWidth: true
        implicitHeight: width * 9 / 16
        activeFocusOnTab: true
        Keys.onSpacePressed: Setups.apply(card.setup.id)
        Keys.onReturnPressed: Setups.apply(card.setup.id)
        Keys.onEnterPressed: Setups.apply(card.setup.id)
        SetupPicture {
            anchors.fill: parent
            setup: card.setup
        }
        Rectangle {
            anchors.fill: parent
            radius: Appearance.rounding.small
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
        Accessible.onPressAction: Setups.apply(card.setup.id)
        RippleButton {
            id: moreButton
            visible: card.setup.own === true
            anchors { top: parent.top; right: parent.right; margins: Appearance.spacing.s }
            implicitWidth: 32
            implicitHeight: 32
            buttonRadius: 16
            colBackground: Appearance.m3colors.m3surfaceContainerHigh
            colBackgroundHover: Appearance.m3colors.m3surfaceContainerHighest
            activeFocusOnTab: true
            Accessible.name: Translation.tr("More about %1").arg(card.setup.name)
            onClicked: card.more(moreButton)
            Keys.onSpacePressed: card.more(moreButton)
            Keys.onReturnPressed: card.more(moreButton)
            Keys.onEnterPressed: card.more(moreButton)
            contentItem: MaterialSymbol {
                anchors.centerIn: parent
                horizontalAlignment: Text.AlignHCenter
                text: "more_vert"
                iconSize: 20
                color: Appearance.colors.colOnLayer1
            }
            Rectangle {
                anchors.fill: parent
                radius: 16
                color: "transparent"
                border.width: moreButton.activeFocus ? 2 : 1
                border.color: moreButton.activeFocus ? Appearance.colors.colFocus : Appearance.colors.colOutlineVariant
            }
        }
    }
    StyledText {
        Layout.fillWidth: true
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
        text: card.setup.name
        textFormat: Text.PlainText
        color: card.active ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer1
    }
}
