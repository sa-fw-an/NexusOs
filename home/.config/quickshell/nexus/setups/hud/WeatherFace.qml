// From caelestia-desktop-hud, modules/background/DesktopWeather.qml (GPL-3.0)
pragma ComponentBehavior: Bound
import QtQuick
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import "."

Block {
    id: root
    heading: Translation.tr("Weather")
    readonly property bool small: root.size === "s"
    property bool counted: false
    function count(): void {
        if (root.counted === root.live) return;
        root.counted = root.live;
        Weather.users += root.live ? 1 : -1;
    }
    onLiveChanged: root.count()
    Component.onCompleted: root.count()
    Component.onDestruction: if (root.counted) Weather.users--

    Item {
        anchors.fill: parent
        visible: Weather.hasData
        Words {
            id: temp
            y: -10
            text: `${parseInt(Weather.data.temp) || 0}°`
            color: Appearance.m3colors.m3primary
            font { pixelSize: root.small ? 58 : 76; weight: Font.Bold }
        }
        Column {
            x: root.small ? 0 : temp.width + 16
            y: root.small ? 62 : 14
            width: parent.width - x
            spacing: 5
            Words { width: parent.width; text: Weather.conditionText; font.pixelSize: Appearance.cardPx(root.small ? 16 : 19) }
            Words {
                visible: !root.small
                width: parent.width
                text: `${Translation.tr("Feels like %1").arg(Weather.data.tempFeelsLike)} • ${Translation.tr("Humidity %1").arg(Weather.data.humidity)}`
                fontSizeMode: Text.HorizontalFit
                minimumPixelSize: 14
                color: Appearance.m3colors.m3onSurfaceVariant
                font.pixelSize: Appearance.cardPx(14)
            }
        }
        Row {
            y: 92
            visible: !root.small
            spacing: 34
            Repeater {
                model: (Weather.data.days ?? []).filter(d => d.ts >= new Date(DateTime.now).setHours(0, 0, 0, 0)).slice(0, 3) // an old reading starts with a day that is over
                Column {
                    id: day
                    required property var modelData
                    spacing: 3
                    Words { text: DateTime.calendarLocale.toString(new Date(day.modelData.ts), "ddd"); font.pixelSize: Appearance.cardPx(13) }
                    Words { text: `${day.modelData.max} / ${day.modelData.min}`; font { pixelSize: Appearance.cardPx(16); weight: Font.Bold } }
                }
            }
        }
    }
    Words { // no weather: why, and a click for what can be done
        visible: !Weather.hasData
        width: parent.width
        wrapMode: Text.WordWrap
        maximumLineCount: 3
        text: Weather.stateText
        color: Appearance.m3colors.m3onSurfaceVariant
        MouseArea { anchors.fill: parent; enabled: !Weather.hasData && !root.preview; cursorShape: Qt.PointingHandCursor; onClicked: Weather.stateAction() }
    }
}
