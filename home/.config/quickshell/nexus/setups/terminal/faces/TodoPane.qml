// From iNiR by snowarch (https://github.com/snowarch/inir), GPL-3.0-only
// (families/ansi/modules/TodoPane.qml).
import QtQuick
import qs.services
import qs.services.dashboard
import ".."

Pane {
    id: root
    readonly property var all: Todo.list.map((t, i) => Object.assign({ at: i }, t))
    readonly property var list: all.filter(t => !t.done).concat(all.filter(t => t.done))
    readonly property int open: all.filter(t => !t.done).length
    title: Tui.say(Translation.tr("To do"))
    status: all.length > 0 ? `${all.length - open}/${all.length}` : ""
    Column {
        width: parent.width
        Repeater {
            model: root.list.slice(0, Math.max(0, root.rows - 2))
            Rectangle {
                id: task
                required property var modelData
                width: parent.width; height: Tui.ch
                color: area.containsMouse ? Tui.hover : "transparent"
                T { text: task.modelData.done ? "[x]" : "[ ]"; color: task.modelData.done ? Tui.dim : Tui.accent }
                T { x: 4 * Tui.cw; width: parent.width - x; text: task.modelData.content; color: task.modelData.done ? Tui.dim : Tui.fg }
                MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: task.modelData.done ? Todo.markUnfinished(task.modelData.at) : Todo.markDone(task.modelData.at) }
                Accessible.role: Accessible.CheckBox
                Accessible.name: modelData.content
                Accessible.checked: modelData.done
                Accessible.onPressAction: task.modelData.done ? Todo.markUnfinished(task.modelData.at) : Todo.markDone(task.modelData.at)
            }
        }
        T { visible: root.all.length === 0; text: Tui.say(Translation.tr("Nothing to do")); color: Tui.dim }
    }
    Do { anchors.bottom: parent.bottom; boxed: false; say: "+ " + Tui.say(Translation.tr("Add a task")); tone: Tui.dim; onPressed: Dashboard.show("", "kanban") }
}
