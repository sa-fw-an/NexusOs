// From iNiR by snowarch (https://github.com/snowarch/inir), GPL-3.0-only
// (families/nihil/today/TodayCalendar.qml): the day, the month round it, and the ways to other months.
import QtQuick
import qs.services
import qs.modules.common.functions
import qs.modules.common.widgets.events
import ".."

Item {
    id: root
    readonly property date now: DateTime.now
    property int shift: 0 // months from this one
    readonly property date first: new Date(now.getFullYear(), now.getMonth() + shift, 1)
    readonly property bool here: shift === 0
    readonly property int start: DateTime.calendarLocale.firstDayOfWeek % 7
    readonly property int lead: (first.getDay() - start + 7) % 7
    readonly property real cell: 40
    readonly property real headTall: Math.max(60, day.y + day.height) // a large text needs more
    implicitHeight: headTall + 24 + cell * 6
    function month(by) { shift += by; }
    WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: event => {
            const n = ScrollUtils.steps("calendar", "", event);
            if (n !== 0) root.month(-n);
        }
    }
    Words { id: day; y: -4; text: root.now.getDate(); size: 46; font.weight: Font.Light; figures: true }
    Column {
        anchors { left: day.right; leftMargin: 12; verticalCenter: day.verticalCenter }
        Words { text: Look.cap(Qt.locale().toString(root.now, "dddd")); size: 13; font.weight: Font.Medium }
        Words { text: Look.cap(Qt.locale().toString(root.first, "MMMM yyyy")); size: 13; color: Look.second }
    }
    Row {
        anchors { right: parent.right; verticalCenter: day.verticalCenter }
        spacing: 2
        Key { visible: !root.here; bare: true; icon: "today"; iconSize: 16; name: Translation.tr("Back to today"); onPressed: root.shift = 0 }
        Key { bare: true; icon: "chevron_left"; iconSize: 16; name: Translation.tr("Previous"); onPressed: root.month(-1) }
        Key { bare: true; icon: "chevron_right"; iconSize: 16; name: Translation.tr("Next"); onPressed: root.month(1) }
    }
    Grid {
        y: root.headTall
        columns: 7
        Repeater {
            model: 7
            Words { required property int index; width: root.width / 7; height: 24; horizontalAlignment: Text.AlignHCenter; text: DateTime.dayLetters((root.start + index) % 7, 2); size: 12; color: Look.third }
        }
        Repeater {
            model: 42
            Item {
                id: step
                required property int index
                readonly property date day: new Date(root.first.getFullYear(), root.first.getMonth(), index - root.lead + 1, 12) // noon: a day can lack its midnight
                readonly property bool inside: day.getMonth() === root.first.getMonth()
                readonly property bool today: day.toDateString() === root.now.toDateString()
                readonly property bool rest: !Qt.locale().weekDays.includes(day.getDay())
                width: root.width / 7; height: root.cell
                Rectangle { anchors.centerIn: parent; visible: step.today; width: 36; height: 36; radius: 18; color: Look.accent }
                Words { anchors.centerIn: parent; figures: true; size: 13; text: step.day.getDate(); font.weight: step.today ? Font.DemiBold : Font.Normal; color: step.today ? Look.overAccent : !step.inside ? Qt.alpha(Look.ink, 0.35) : step.rest ? Look.second : Look.ink }
                EventDots { anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: parent.verticalCenter; verticalCenterOffset: 12 } date: step.day; shown: root.visible; dot: 3; ink: step.today ? Look.overAccent : Look.ink }
            }
        }
    }
}
