import QtQuick
import qs.services

QuickToggleModel {
    name: Translation.tr("Audio input")
    statusText: !Audio.source ? Translation.tr("No microphone") : toggled ? Translation.tr("Enabled") : Translation.tr("Muted")
    toggled: !(Audio.mic?.muted ?? true)
    icon: Audio.mic?.muted ?? true ? "mic_off" : "mic"
    mainAction: () => {
        Audio.toggleMicMute()
    }
    hasMenu: true

    tooltipText: Translation.tr("Audio input | Right-click for volume mixer & device selector")
}
