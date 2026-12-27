// From impasto (github.com/andreumassanet/impasto), bar/modules/VolumeModule.qml. GPL-3.0.
import QtQuick
import QtQuick.Layouts
import "../theme"
import "../services"
import "../components"

Page {
    pageWidth: 336

    Dimmer {
        glyph: AudioService.icon
        name: AudioService.available ? AudioService.device || Tr.t("Volume") : Tr.t("No output")
        figure: AudioService.muted ? Tr.t("Muted") : `${AudioService.volume}%`
        value: AudioService.volume / 100
        dimmed: AudioService.muted || !AudioService.available
        live: AudioService.available
        onMoved: value => AudioService.setVolume(value * 100)
        onPressed: AudioService.toggleMute()

        PillButton {
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            enabled: AudioService.available
            active: AudioService.muted
            text: AudioService.muted ? Tr.t("Unmute") : Tr.t("Mute")
            onClicked: AudioService.toggleMute()
        }
        PillButton {
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            enabled: AudioService.micAvailable
            active: AudioService.micMuted
            text: AudioService.micMuted ? Tr.t("Mic off") : Tr.t("Mic")
            onClicked: AudioService.toggleMic()
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        Layout.leftMargin: 4
        Layout.rightMargin: 4
        visible: AudioService.outputs.length > 1
        spacing: 2

        CardHeading { text: Tr.t("Output") }
        Repeater {
            model: AudioService.outputs.length > 1 ? AudioService.outputs.slice(0, 6) : []
            CardChoice {
                required property var modelData
                text: AudioService.nameOf(modelData)
                chosen: AudioService.isUsed(modelData)
                onPicked: AudioService.use(modelData)
            }
        }
    }
}
