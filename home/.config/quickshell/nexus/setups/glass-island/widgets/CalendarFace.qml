// From iNiR by snowarch (https://github.com/snowarch/inir), GPL-3.0-only
// (families/iris/widgets/IrisCalendarFace.qml). The next events, then the next to-dos.
import QtQuick
import qs.services
import ".."

Face {
    id: root
    readonly property date now: DateTime.now
    readonly property var open: CalendarEvents.upcoming(7, false).slice(0, 3).map(e => ({ content: root.large ? `${CalendarEvents.soonText(e)}  ${e.title}` : e.title, cal: e.cal })).concat(Todo.list.filter(t => !t.done))
    Component.onCompleted: Todo.refresh()
    component Task: Item {
        id: task
        property string text: ""
        property bool quiet: false
        property string cal: ""
        height: 22
        Rectangle { visible: !task.quiet; width: 3; height: 18; radius: 2; anchors.verticalCenter: parent.verticalCenter; color: task.cal !== "" ? CalendarEvents.colorOf(task.cal) : root.look.accent }
        Label { look: root.look; x: task.quiet ? 0 : 11; width: parent.width - x; anchors.verticalCenter: parent.verticalCenter; text: task.text; size: 12.5; fontSizeMode: task.quiet ? Text.HorizontalFit : Text.FixedSize; minimumPixelSize: 10; color: task.quiet ? root.look.third : root.look.ink }
    }
    Item {
        id: today
        visible: !root.large
        width: root.small ? parent.width : 104
        height: parent.height
        Label { id: name; look: root.look; width: parent.width; text: root.look.cap(Qt.locale().toString(root.now, "dddd")); size: 13; color: root.look.accent; font.weight: Font.DemiBold }
        Label { id: figure; look: root.look; y: name.height - 2; text: root.now.getDate(); size: 44; font.letterSpacing: -1 }
        Column {
            y: figure.y + figure.height + 2
            width: parent.width
            Repeater {
                model: Math.max(1, Math.min(2, root.open.length))
                Task { required property int index; width: parent.width; text: root.open[index]?.content ?? Translation.tr("Nothing to do"); quiet: root.open.length === 0; cal: root.open[index]?.cal ?? "" }
            }
        }
    }
    Month {
        look: root.look
        now: root.now
        visible: !root.small
        x: root.large ? 0 : 122
        width: parent.width - x
        height: root.large ? 206 : parent.height + 4
    }
    Column {
        visible: root.large
        y: 216
        width: parent.width
        spacing: 3
        Rectangle { width: parent.width; height: 1; color: root.look.hairline }
        Item { width: 1; height: 3 }
        Repeater {
            model: root.large ? Math.max(1, Math.min(3, root.open.length)) : 0
            Task { required property int index; width: parent.width; text: root.open[index]?.content ?? Translation.tr("Nothing to do"); quiet: root.open.length === 0; cal: root.open[index]?.cal ?? "" }
        }
    }
}
