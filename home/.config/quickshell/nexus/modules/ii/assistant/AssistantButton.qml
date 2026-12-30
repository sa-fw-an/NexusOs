import qs
import qs.services
import qs.services.assistant
import qs.modules.common
import qs.modules.common.widgets
import QtQuick

// Opens the assistant sidebar from the bar. Only there when an agent is configured.
RippleButton {
    id: root
    visible: Assistant.available
    implicitWidth: 30
    implicitHeight: 30
    buttonRadius: Appearance.rounding.verysmall
    rippleEnabled: false
    toggled: GlobalStates.sidebarLeftOpen
    colBackgroundHover: Appearance.colors.colLayer0Hover
    colBackgroundToggled: Appearance.colors.colSecondaryContainer
    colBackgroundToggledHover: Appearance.colors.colSecondaryContainerHover
    colRippleToggled: Appearance.colors.colSecondaryContainerActive
    Accessible.name: Assistant.name
    Accessible.description: Assistant.ping ? Translation.tr("Something new is waiting") : ""
    onClicked: GlobalStates.sidebarLeftOpen = !GlobalStates.sidebarLeftOpen
    contentItem: Item {
        MaterialSymbol {
            anchors.centerIn: parent
            text: Assistant.agent?.icon ?? "smart_toy"
            iconSize: 20
            color: root.toggled ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer0
        }
        Rectangle { // an answer or a question is waiting
            visible: Assistant.ping
            anchors { right: parent.right; top: parent.top }
            width: 8
            height: 8
            radius: 4
            color: Appearance.colors.colPrimary
        }
    }
    StyledToolTip { text: Assistant.name }
}
