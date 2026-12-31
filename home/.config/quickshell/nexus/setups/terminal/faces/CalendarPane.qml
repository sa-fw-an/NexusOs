// From iNiR by snowarch (https://github.com/snowarch/inir), GPL-3.0-only
// (families/ansi/modules/CalendarPane.qml).
import QtQuick
import qs.services
import qs.modules.common.functions
import ".."

Pane {
    id: root
    property int shift: 0
    readonly property date now: DateTime.now
    readonly property date first: new Date(now.getFullYear(), now.getMonth() + shift, 1)
    readonly property int start: DateTime.calendarLocale.firstDayOfWeek % 7
    readonly property int lead: (first.getDay() - start + 7) % 7
    readonly property int weeks: Math.ceil((lead + new Date(first.getFullYear(), first.getMonth() + 1, 0).getDate()) / 7)
    readonly property int step: Math.min(6, Math.floor(cols / 7))
    readonly property int small: step > 2 ? Tui.size : Math.round(Tui.size * 0.75) // two letters wide: a gap between the numbers
    readonly property var open: Todo.list.filter(t => !t.done)
    // the next events, then what is to do
    readonly property var lines: CalendarEvents.upcoming(14, false).slice(0, 6).map(e => ({ text: `${Tui.say(CalendarEvents.soonText(e))} ${e.title}`, event: true })).concat(root.open.map(t => ({ text: "- " + t.content, event: false })))
    title: Tui.say(Qt.locale().toString(first, "MMMM yyyy"))
    WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: event => root.shift -= ScrollUtils.steps("calendar", "", event)
    }
    Grid {
        id: grid
        x: Math.floor((root.cols - root.step * 7) / 2) * Tui.cw
        columns: 7
        Repeater {
            model: 7
            T { required property int index; width: root.step * Tui.cw; horizontalAlignment: Text.AlignRight; rightPadding: root.step > 3 ? Tui.cw : 0; elide: Text.ElideNone; font.pixelSize: root.small; text: Tui.say(DateTime.dayLetters((root.start + index) % 7, root.step > 4 ? 3 : 2)); color: Tui.dim }
        }
        Repeater {
            model: root.weeks * 7
            Item {
                id: day
                required property int index
                readonly property date date: new Date(root.first.getFullYear(), root.first.getMonth(), index - root.lead + 1, 12) // noon: a day can lack its midnight
                readonly property bool today: date.toDateString() === root.now.toDateString()
                readonly property bool busy: CalendarEvents.any && CalendarEvents.on(day.date).length > 0
                width: root.step * Tui.cw; height: Tui.ch
                Rectangle { visible: day.today; anchors { right: parent.right; rightMargin: root.step > 3 ? Tui.cw / 2 : root.step > 2 ? -Tui.cw / 2 : -2 } width: root.step > 2 ? 3 * Tui.cw : parent.width - 2; height: Tui.ch; color: Tui.accent }
                T { width: parent.width; horizontalAlignment: Text.AlignRight; rightPadding: root.step > 3 ? Tui.cw : 0; font.pixelSize: root.small; text: day.date.getDate(); font.bold: day.today || day.busy; font.underline: day.busy; color: day.today ? Tui.overAccent : day.date.getMonth() !== root.first.getMonth() ? Tui.line : Tui.fg }
            }
        }
    }
    Column {
        y: (root.weeks + 2) * Tui.ch
        width: parent.width
        Repeater {
            model: root.lines.slice(0, Math.max(0, root.rows - root.weeks - 2))
            T { required property var modelData; width: parent.width; text: modelData.text; color: modelData.event ? Tui.fg : Tui.soft }
        }
    }
}
