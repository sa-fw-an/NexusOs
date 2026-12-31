// From iNiR by snowarch (https://github.com/snowarch/inir), GPL-3.0-only
// (families/iris/widgets/IrisWeatherFace.qml).
import QtQuick
import qs.services
import ".."
import "../../shared"

Face {
    id: root
    Sky { id: sky; live: root.live && !root.preview }
    readonly property var hours: sky.hours.slice(0, 6)
    Column {
        visible: !sky.ready
        anchors.centerIn: parent
        spacing: 6
        Symbol { look: root.look; anchors.horizontalCenter: parent.horizontalCenter; text: "cloud_off"; size: 28; color: root.look.third }
        Label { look: root.look; anchors.horizontalCenter: parent.horizontalCenter; text: Translation.tr("No weather yet"); color: root.look.second }
    }
    Item {
        id: head
        visible: sky.ready
        width: parent.width
        height: 66
        Label { id: city; look: root.look; width: root.small ? parent.width : parent.width * 0.5; text: sky.city; size: 14; font.weight: Font.DemiBold }
        Label { look: root.look; y: city.height - 3; text: sky.temp; size: 44; font.letterSpacing: -1 }
    }
    Column {
        visible: sky.ready
        x: root.small ? 0 : parent.width - width
        y: root.small ? parent.height - height : 0
        width: root.small ? parent.width : parent.width * 0.48
        Row {
            x: root.small ? 0 : parent.width - width
            spacing: 5
            Symbol { look: root.look; text: sky.icon; size: 18; fill: 1; color: root.look.accent }
            Label { look: root.look; anchors.verticalCenter: parent.verticalCenter; text: sky.rain; size: 12.5; font.weight: Font.DemiBold; Accessible.name: Translation.tr("Rain") + " " + text }
        }
        Label { look: root.look; width: parent.width; horizontalAlignment: root.small ? Text.AlignLeft : Text.AlignRight; text: sky.words; size: 13; font.weight: Font.DemiBold }
        Label { look: root.look; width: parent.width; horizontalAlignment: root.small ? Text.AlignLeft : Text.AlignRight; text: sky.range; size: 12; color: root.look.second }
    }
    Item {
        id: curve
        visible: sky.ready && !root.small && root.hours.length > 1
        y: head.height + 2
        width: parent.width
        height: root.large ? 84 : parent.height - y
        readonly property real lo: Math.min(...root.hours.map(h => h.t))
        readonly property real hi: Math.max(...root.hours.map(h => h.t))
        Area {
            id: line
            look: root.look
            width: parent.width
            height: parent.height - 18
            centred: true
            tint: root.look.warm
            levels: root.hours.map(h => 0.14 + 0.4 * (curve.hi > curve.lo ? (h.t - curve.lo) / (curve.hi - curve.lo) : 0.5))
        }
        Repeater {
            model: root.hours
            Item {
                id: hour
                required property var modelData
                required property int index
                x: index * curve.width / root.hours.length
                width: curve.width / root.hours.length
                height: curve.height
                Label { look: root.look; anchors.horizontalCenter: parent.horizontalCenter; y: Math.round(line.yOf(hour.index) - height - 1); text: hour.modelData.temp; size: 12.5; font.weight: Font.DemiBold; color: hour.index === 0 ? root.look.ink : root.look.second }
                Label { look: root.look; anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: -3 } text: hour.modelData.when; size: 11; color: hour.index === 0 ? root.look.ink : root.look.third }
            }
        }
    }
    Column {
        visible: sky.ready && root.large
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        spacing: 9
        Row {
            width: parent.width
            Repeater {
                model: [["thermostat", Translation.tr("Feels %1").arg(sky.feels)], ["water_drop", sky.humidity], ["air", sky.wind]]
                Row {
                    id: fact
                    required property var modelData
                    width: parent.width / 3
                    spacing: 5
                    Symbol { look: root.look; text: fact.modelData[0]; size: 15; color: root.look.accent }
                    Label { look: root.look; anchors.verticalCenter: parent.verticalCenter; text: fact.modelData[1]; size: 12; color: root.look.second }
                }
            }
        }
        Rectangle { width: parent.width; height: 1; color: root.look.hairline }
        Repeater {
            model: root.large ? sky.days : []
            Item {
                id: day
                required property var modelData
                readonly property real lo: Math.min(...sky.days.map(d => d.lo))
                readonly property real hi: Math.max(...sky.days.map(d => d.hi))
                width: parent.width; height: 20
                Label { look: root.look; width: 54; anchors.verticalCenter: parent.verticalCenter; text: root.look.cap(day.modelData.name); font.weight: Font.DemiBold }
                Symbol { look: root.look; x: 58; anchors.verticalCenter: parent.verticalCenter; text: day.modelData.icon; size: 17; fill: 1; color: root.look.accent }
                Label { look: root.look; x: 88; width: 34; horizontalAlignment: Text.AlignRight; anchors.verticalCenter: parent.verticalCenter; text: day.modelData.min; color: root.look.second }
                Rectangle {
                    id: rail
                    x: 132; width: parent.width - x - 40; height: 5; radius: 3
                    anchors.verticalCenter: parent.verticalCenter
                    color: root.look.fill
                    Rectangle {
                        readonly property real span: Math.max(1, day.hi - day.lo)
                        x: rail.width * (day.modelData.lo - day.lo) / span
                        width: Math.max(5, rail.width * (day.modelData.hi - day.modelData.lo) / span)
                        height: 5; radius: 3
                        gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: root.look.accent } GradientStop { position: 1; color: root.look.warm } }
                    }
                }
                Label { look: root.look; anchors { right: parent.right; verticalCenter: parent.verticalCenter } text: day.modelData.max; font.weight: Font.DemiBold }
            }
        }
    }
}
