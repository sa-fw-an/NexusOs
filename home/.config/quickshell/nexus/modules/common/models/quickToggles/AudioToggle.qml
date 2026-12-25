import QtQuick
import qs.services

QuickToggleModel {
    name: Translation.tr("Audio output")
    statusText: !Audio.sink ? Translation.tr("No speaker") : toggled ? Translation.tr("Unmuted") : Translation.tr("Muted")
    tooltipText: Translation.tr("Audio output | Right-click for volume mixer & device selector")
    toggled: !(Audio.sink?.audio?.muted ?? true)
    icon: Audio.sink?.audio?.muted ?? true ? "volume_off" : "volume_up"
    mainAction: () => {
        Audio.toggleMute()
    }
    hasMenu: true
}
