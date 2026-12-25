import qs.modules.common.widgets
import qs.services
import qs.services.gameMode as Service

QuickToggleButton {
    buttonIcon: "gamepad"
    toggled: Service.GameMode.on
    onClicked: Service.GameMode.toggle()
    StyledToolTip {
        text: Translation.tr("Game mode")
    }
}
