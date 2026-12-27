// From impasto (github.com/andreumassanet/impasto), bar/modules/BrightnessModule.qml. GPL-3.0.
import QtQuick
import QtQuick.Layouts
import qs.services
import "../theme"
import "../services"
import "../components"

Page {
    pageWidth: 336

    Dimmer {
        glyph: BrightnessService.icon
        name: BrightnessService.available ? Tr.t("Brightness") : Tr.t("This screen cannot be dimmed")
        figure: BrightnessService.available ? `${BrightnessService.percent}%` : ""
        value: BrightnessService.percent / 100
        live: BrightnessService.available
        onMoved: value => BrightnessService.setPercent(value * 100)

        PillButton {
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            active: Hyprsunset.temperatureActive
            text: Tr.t("Night light")
            onClicked: Hyprsunset.toggleTemperature()
        }
        PillButton {
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            active: Theme.dark
            text: Tr.t("Dark")
            onClicked: MaterialThemeLoader.setDarkMode(!Theme.dark)
        }
    }
}
