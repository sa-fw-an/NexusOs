// From iNiR by snowarch (https://github.com/snowarch/inir), GPL-3.0-only
// (families/iris/bar/island): the weather now and the next hours.
import QtQuick
import qs.services
import "../.."
import "../../../shared"

Page {
    id: root
    implicitHeight: sky.ready ? 232 : 90
    Sky { id: sky; live: root.live }
    readonly property var hours: sky.hours.slice(0, Math.min(8, Math.floor(width / look.px(39)))) // fewer when "12 PM" gets wider with the text size
    Label { visible: !sky.ready; look: root.look; anchors.centerIn: parent; text: Translation.tr("No weather yet"); color: root.look.second }
    Item {
        anchors.fill: parent
        visible: sky.ready
        Row {
            spacing: 9
            Symbol { look: root.look; text: sky.icon; size: 19; fill: 1; color: root.look.warm; anchors.verticalCenter: parent.verticalCenter }
            Label { look: root.look; text: sky.city; size: 14.5; font.weight: Font.DemiBold; anchors.verticalCenter: parent.verticalCenter }
        }
        Press { look: root.look; bare: true; anchors.right: parent.right; y: -5; symbol: "refresh"; name: Translation.tr("Refresh"); onActivated: Weather.retry() }
        Label { id: temp; look: root.look; y: 26; text: sky.temp; size: 46; font.weight: Font.Bold; font.letterSpacing: -1 }
        Symbol { look: root.look; anchors { right: parent.right; verticalCenter: temp.verticalCenter } text: sky.icon; size: 38; fill: 1; color: root.look.warm }
        Label { id: words; look: root.look; y: 86; text: sky.rain !== "" ? Translation.tr("%1 · Rain %2").arg(sky.words).arg(sky.rain) : sky.words; size: 14.5; font.weight: Font.DemiBold }
        Label { id: feels; look: root.look; y: words.y + words.height + 1; text: Translation.tr("Feels like %1").arg(sky.feels); size: 12.5; color: root.look.second }
        Label { look: root.look; anchors { right: parent.right; baseline: feels.baseline } text: `${sky.range}   ${sky.humidity}`; size: 12.5; color: root.look.second }
        Row {
            y: 134
            width: parent.width
            Repeater {
                model: root.hours
                Column {
                    id: hour
                    required property var modelData
                    required property int index
                    width: parent.width / Math.max(1, root.hours.length)
                    spacing: 4
                    Label { look: root.look; anchors.horizontalCenter: parent.horizontalCenter; text: hour.modelData.when; size: 11.5; color: hour.index === 0 ? root.look.ink : root.look.second }
                    Symbol { look: root.look; anchors.horizontalCenter: parent.horizontalCenter; text: hour.modelData.icon; size: 19; color: root.look.warm }
                    Label { look: root.look; anchors.horizontalCenter: parent.horizontalCenter; text: hour.modelData.rain + "%"; size: 11.5; color: root.look.third }
                    Label { look: root.look; anchors.horizontalCenter: parent.horizontalCenter; text: hour.modelData.temp; size: 13.5; font.weight: Font.DemiBold }
                }
            }
        }
    }
}
