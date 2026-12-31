// From iNiR by snowarch (https://github.com/snowarch/inir), GPL-3.0-only
// (families/iris/widgets/IrisCalendarFace.qml): the month, sized by the room it has.
import QtQuick
import qs.services
import qs.modules.common.functions
import qs.modules.common.widgets.events

Item {
    id: root
    required property Look look
    property date now: DateTime.now
    property int shift: 0 // months away from this one
    property bool title: true
    readonly property date shown: new Date(now.getFullYear(), now.getMonth() + shift, 1)
    readonly property int first: DateTime.calendarLocale.firstDayOfWeek % 7
    readonly property int lead: (shown.getDay() - first + 7) % 7
    readonly property int rows: Math.ceil((lead + new Date(shown.getFullYear(), shown.getMonth() + 1, 0).getDate()) / 7)
    readonly property real head: title ? 20 : 0
    readonly property real cellW: width / 7
    readonly property real cellH: (height - head - 16) / rows
    readonly property real disc: Math.min(cellW, cellH + 3, 30)
    WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: event => root.shift -= ScrollUtils.steps("calendar", "", event)
    }
    Label {
        visible: root.title
        look: root.look
        x: (root.cellW - 14) / 2
        text: root.look.cap(Qt.locale().standaloneMonthName(root.shown.getMonth())) + (root.shown.getFullYear() !== root.now.getFullYear() ? " " + root.shown.getFullYear() : "")
        size: 13
        color: root.look.accent
        font.weight: Font.DemiBold
    }
    Repeater {
        model: 7
        Label {
            required property int index
            look: root.look
            x: index * root.cellW; y: root.head; width: root.cellW
            horizontalAlignment: Text.AlignHCenter
            text: Qt.locale().dayName((index + root.first) % 7, Locale.NarrowFormat)
            size: 10
            color: root.look.third
            font.weight: Font.DemiBold
        }
    }
    Repeater {
        model: root.rows * 7
        Item {
            id: cell
            required property int index
            readonly property date day: new Date(root.shown.getFullYear(), root.shown.getMonth(), index - root.lead + 1, 12) // noon: a day can lack its midnight
            readonly property bool here: day.getMonth() === root.shown.getMonth()
            readonly property bool today: day.toDateString() === root.now.toDateString()
            x: index % 7 * root.cellW
            y: root.head + 16 + Math.floor(index / 7) * root.cellH
            width: root.cellW; height: root.cellH
            Rectangle { anchors.centerIn: parent; width: root.disc; height: width; radius: width / 2; visible: cell.today; color: root.look.accent }
            Label {
                look: root.look
                anchors.centerIn: parent
                text: cell.day.getDate()
                size: Math.max(11, Math.min(14, root.cellH * 0.56))
                color: cell.today ? root.look.overAccent : cell.here ? root.look.ink : Qt.alpha(root.look.ink, 0.42)
                font.weight: cell.today ? Font.Bold : Font.Medium
            }
            EventDots { anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: parent.verticalCenter; verticalCenterOffset: root.disc * 0.36 } date: cell.day; shown: root.visible; dot: 3; ink: cell.today ? root.look.overAccent : "transparent" }
        }
    }
}
