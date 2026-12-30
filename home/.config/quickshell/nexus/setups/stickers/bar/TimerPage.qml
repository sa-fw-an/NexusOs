// From impasto (github.com/andreumassanet/impasto), bar/modules/TimerModule.qml. GPL-3.0.
import QtQuick
import QtQuick.Layouts
import "../theme"
import "../services"
import "../components"

Page {
    pageWidth: 344

    RowLayout {
        Layout.fillWidth: true
        spacing: 16

        RingIndicator {
            implicitWidth: 68
            implicitHeight: 68
            thickness: 4
            progress: TimerService.running ? TimerService.progress : 1
            trackColor: Theme.indicatorDim
            fillColor: TimerService.paused || !TimerService.running ? Theme.textMuted : Theme.indicatorTimer

            Text {
                anchors.centerIn: parent
                text: TimerService.display
                font.family: Theme.fontMono
                font.pixelSize: Theme.fontSizeMedium
                font.weight: Font.DemiBold
                color: Theme.text
            }
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 9

            Words {
                title: TimerService.label
                line: TimerService.going ? Tr.t("Running") : TimerService.paused ? Tr.t("Held") : Tr.t("Ready when you are")
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 9

                PillButton {
                    Layout.fillWidth: true
                    icon: TimerService.going ? "󰏤" : "󰐊"
                    text: TimerService.action
                    active: !TimerService.going
                    onClicked: TimerService.toggle()
                }
                PillButton {
                    Layout.preferredWidth: 46
                    enabled: TimerService.running
                    icon: "󰑐"
                    name: Tr.t("Reset")
                    onClicked: TimerService.cancel()
                }
            }
        }
    }
}
