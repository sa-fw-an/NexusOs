import QtQuick
import qs.services
import qs.services.gameMode

QuickToggleModel {
    name: Translation.tr("Game mode")
    toggled: GameMode.on
    icon: "gamepad"
    mainAction: () => GameMode.toggle()
    tooltipText: Translation.tr("Game mode")
}
