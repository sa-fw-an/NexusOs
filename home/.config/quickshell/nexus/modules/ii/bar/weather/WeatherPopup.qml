import qs.services
import qs.modules.common
import qs.modules.common.widgets

import QtQuick
import QtQuick.Layouts
import qs.modules.ii.bar

// the weather popup in the bar-popup look of Battery / Clock / Resources (a Settings card
// with a header row and title / value rows), instead of a grid of tinted mini cards with negative spacing.
// With no reading it says why (offline, no city) like the Dashboard weather tile (Weather.stateText).
StyledPopup {
    id: root

    ColumnLayout {
        id: columnLayout
        anchors.centerIn: parent
        spacing: Appearance.spacing.xs

        StyledPopupHeaderRow {
            icon: "location_on"
            label: Weather.hasData ? String(Weather.data.city) : Translation.tr("Weather")
        }

        StyledPopupValueRow {
            visible: !Weather.hasData
            icon: Weather.stateIcon
            label: Weather.stateText
            value: ""
        }

        StyledText {
            visible: Weather.hasData
            text: Weather.placeText
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Appearance.colors.colSubtext
        }

        Repeater {
            model: Weather.hasData ? [
                { icon: "thermostat", label: Translation.tr("Now"), value: `${Weather.data.temp} · ${Translation.tr("feels like %1").arg(Weather.data.tempFeelsLike)}` },
                { icon: "humidity_low", label: Translation.tr("Humidity"), value: String(Weather.data.humidity) },
                { icon: "air", label: Translation.tr("Wind"), value: `${Weather.data.wind} ${Weather.data.windDir}` },
                { icon: "rainy_light", label: Translation.tr("Precipitation"), value: String(Weather.data.precip) },
                { icon: "wb_sunny", label: Translation.tr("UV index"), value: String(Weather.data.uv) },
                { icon: "visibility", label: Translation.tr("Visibility"), value: String(Weather.data.visib) },
                { icon: "readiness_score", label: Translation.tr("Pressure"), value: String(Weather.data.press) },
                { icon: "wb_twilight", label: Translation.tr("Sunrise"), value: String(Weather.data.sunrise) },
                { icon: "bedtime", label: Translation.tr("Sunset"), value: String(Weather.data.sunset) },
            ] : []
            delegate: StyledPopupValueRow {
                required property var modelData
                Layout.fillWidth: true
                icon: modelData.icon
                label: modelData.label
                value: modelData.value
            }
        }

        StyledText {
            visible: Weather.hasData && !!Weather.data.lastRefresh
            Layout.topMargin: Appearance.spacing.xxs
            text: Translation.tr("Updated %1").arg(Weather.data.lastRefresh)
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Appearance.colors.colSubtext
        }
    }
}
