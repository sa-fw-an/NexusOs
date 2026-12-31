// From iNiR by snowarch (https://github.com/snowarch/inir), GPL-3.0-only
// (families/nihil/today/NihilWeather.qml): now, the next hours, and the days.
import QtQuick
import qs.services as Services
import qs.services
import ".."
import "../../shared"

Item {
    id: root
    property bool live: false
    Sky { id: sky; live: root.live }
    Head { id: head; title: sky.ready ? sky.city : Translation.tr("Weather"); Key { bare: true; icon: "restart"; iconSize: 16; name: Translation.tr("Refresh"); onPressed: Services.Weather.retry() } }
    Empty { anchors.centerIn: parent; width: 300; visible: !sky.ready; icon: "cloud"; title: Translation.tr("No weather yet"); note: Translation.tr("It comes back with the network") }
    Column {
        visible: sky.ready
        y: 60
        width: parent.width
        spacing: 34
        Item {
            width: parent.width; height: 72
            Icon { id: big; anchors.verticalCenter: parent.verticalCenter; text: sky.icon; size: 58 }
            Words { id: temp; anchors { left: big.right; leftMargin: 20; verticalCenter: parent.verticalCenter } text: sky.temp; size: 62; font.weight: Font.Light; figures: true }
            Column {
                anchors { left: temp.right; leftMargin: 22; verticalCenter: parent.verticalCenter }
                spacing: 2
                Words { text: sky.words; size: 16; font.weight: Font.Medium }
                Words { text: Translation.tr("Feels like %1").arg(sky.feels); size: 13; color: Look.second }
            }
            Column {
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                spacing: 4
                Words { anchors.right: parent.right; text: `${Translation.tr("Humidity")}  ${sky.humidity}`; size: 13; color: Look.second }
                Words { anchors.right: parent.right; text: `${Translation.tr("Wind")}  ${sky.wind}`; size: 13; color: Look.second }
            }
        }
        Row {
            id: hours
            width: parent.width
            readonly property var list: sky.hours.slice(0, 8)
            Repeater {
                model: hours.list
                Column {
                    id: hour
                    required property var modelData
                    width: hours.width / Math.max(1, hours.list.length)
                    spacing: 9
                    Words { anchors.horizontalCenter: parent.horizontalCenter; text: hour.modelData.when; size: 12; figures: true; color: Look.second }
                    Icon { anchors.horizontalCenter: parent.horizontalCenter; text: hour.modelData.icon; size: 24 }
                    Words { anchors.horizontalCenter: parent.horizontalCenter; text: hour.modelData.temp; size: 15; figures: true }
                    Words { anchors.horizontalCenter: parent.horizontalCenter; text: hour.modelData.rain + "%"; size: 12; figures: true; color: Look.third }
                }
            }
        }
        Column {
            id: days
            width: parent.width
            readonly property real lo: Math.min(...sky.days.map(d => d.lo))
            readonly property real hi: Math.max(...sky.days.map(d => d.hi))
            Repeater {
                model: sky.days
                Item {
                    id: day
                    required property var modelData
                    width: days.width; height: 46
                    Rectangle { width: parent.width; height: 1; color: Look.line }
                    Words { anchors.verticalCenter: parent.verticalCenter; text: Look.cap(day.modelData.name); size: 14; font.weight: Font.Medium }
                    Icon { x: 90; anchors.verticalCenter: parent.verticalCenter; text: day.modelData.icon; size: 20 }
                    Words { x: 130; anchors.verticalCenter: parent.verticalCenter; text: day.modelData.rain + "%"; size: 12; figures: true; color: Look.third }
                    Words { x: 200; width: 40; horizontalAlignment: Text.AlignRight; anchors.verticalCenter: parent.verticalCenter; text: day.modelData.min; figures: true; color: Look.second }
                    Rectangle {
                        x: 256; width: parent.width - x - 60; height: 5; radius: 3
                        anchors.verticalCenter: parent.verticalCenter
                        color: Look.fill
                        Rectangle { readonly property real span: Math.max(1, days.hi - days.lo); x: parent.width * (day.modelData.lo - days.lo) / span; width: Math.max(5, parent.width * (day.modelData.hi - day.modelData.lo) / span); height: 5; radius: 3; color: Look.second }
                    }
                    Words { anchors { right: parent.right; verticalCenter: parent.verticalCenter } text: day.modelData.max; figures: true; font.weight: Font.DemiBold }
                }
            }
        }
    }
}
