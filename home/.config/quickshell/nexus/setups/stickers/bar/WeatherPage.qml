// From impasto (github.com/andreumassanet/impasto), bar/modules/WeatherModule.qml. GPL-3.0.
import QtQuick
import QtQuick.Layouts
import "../theme"
import "../services"

Page {
    Uses { weather: true }

    RowLayout {
        Layout.fillWidth: true
        spacing: 13

        Text {
            text: WeatherService.glyph
            font.family: Theme.fontMono
            font.pixelSize: 28
            color: Theme.text
        }
        Words {
            title: WeatherService.available ? WeatherService.place : Tr.t("No weather yet")
            line: WeatherService.available ? [WeatherService.description, Tr.t("feels %1°").arg(WeatherService.feelsLike), WeatherService.range].filter(part => part !== "").join(" · ")
                : Tr.t("It shows up once it has been fetched")
        }
        Text {
            visible: WeatherService.available
            text: `${WeatherService.temperature}°`
            font.family: Theme.fontFamily
            font.pixelSize: 22
            font.weight: Font.DemiBold
            color: Theme.text
        }
    }

    Row {
        id: hours
        Layout.fillWidth: true
        Layout.topMargin: 4
        visible: WeatherService.ahead.length > 0

        Repeater {
            model: WeatherService.ahead

            Column {
                id: hour
                required property var modelData
                width: hours.width / WeatherService.ahead.length
                spacing: 4

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: `${hour.modelData.hour}:00`
                    font.family: Theme.fontMono
                    font.pixelSize: Theme.fontSizeLabel
                    color: Theme.textMuted
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: hour.modelData.glyph
                    font.family: Theme.fontMono
                    font.pixelSize: 17
                    color: Theme.text
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: `${hour.modelData.temperature}°`
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.text
                }
            }
        }
    }
}
