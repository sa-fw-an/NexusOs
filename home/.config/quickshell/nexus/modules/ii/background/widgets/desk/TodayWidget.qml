import QtQuick
import qs
import qs.services
import qs.modules.common
import qs.modules.ii.background.widgets.kit
import qs.modules.ii.background.widgets.tile
import qs.modules.ii.background.widgets.desk.shapes

// Calendar. S: today; M: today + month; L: month + the next to-dos.
DeskWidget {
    id: root
    type: "today"
    icon: "calendar_month"
    title: root.large ? Qt.locale().toString(root.now, "MMMM yyyy") : Translation.tr("Calendar")
    header: root.large

    readonly property date now: DateTime.clock.date
    readonly property var todos: Todo.list.filter(t => !t.done)
    readonly property string todoText: todos.length === 0 ? Translation.tr("Nothing to do")
        : todos.length === 1 ? Translation.tr("1 to-do") : Translation.tr("%1 to-dos").arg(todos.length)

    cookie: Component { TodayShape {} }
    body: Component {
        Item {
            id: b
            readonly property int todoH: 9 + 24 * Math.max(1, Math.min(3, root.todos.length))
            Item { // today
                visible: !root.large
                width: root.small ? parent.width : 112
                height: parent.height
                KitText {
                    text: Qt.locale().toString(root.now, "dddd")
                    font.family: root.look.font
                    font.pixelSize: root.look.body
                    font.weight: Font.Medium
                    color: root.look.accent
                }
                KitText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.now.getDate()
                    font.family: root.look.num
                    font.pixelSize: root.look.ink ? 48 : 56
                    font.weight: root.look.ink ? Font.Bold : Font.DemiBold
                    color: root.look.fg
                }
                KitText {
                    anchors.bottom: parent.bottom
                    width: parent.width
                    elide: Text.ElideRight
                    text: root.todoText
                    font.family: root.look.font
                    font.pixelSize: root.look.caption
                    color: root.look.sub
                }
            }
            MonthGrid {
                visible: !root.small
                look: root.look
                now: root.now
                compact: !root.large
                x: root.large ? 0 : parent.width - width
                width: root.large ? parent.width : 176
                height: root.large ? parent.height - b.todoH - 8 : parent.height
            }
            Item {
                visible: root.large
                y: parent.height - b.todoH
                width: parent.width
                height: parent.height - y
                Rectangle { width: parent.width; height: 1; color: root.look.track }
                Column {
                    y: 8
                    width: parent.width
                    Repeater {
                        model: root.large ? Math.max(1, Math.min(3, root.todos.length)) : 0
                        TileRow {
                            required property int index
                            readonly property var todo: root.todos[index]
                            look: root.look
                            implicitHeight: 24
                            icon: todo ? "radio_button_unchecked" : "task_alt"
                            label: todo?.content ?? Translation.tr("Nothing to do")
                            value: index === 2 && root.todos.length > 3 ? Translation.tr("+%1 more").arg(root.todos.length - 3) : ""
                        }
                    }
                }
            }
        }
    }
}
