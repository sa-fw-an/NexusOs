// From caelestia-desktop-hud, modules/background/DesktopTodo.qml (GPL-3.0)
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.common.motion
import "."

// The cards of the dashboard's board; the circle marks one as done.
Block {
    id: root
    heading: Translation.tr("To do")
    readonly property int room: Math.floor((root.body.height + 10) / 32)
    readonly property var tasks: Todo.list.map((t, i) => ({ text: t.content, done: t.done, at: i })).sort((a, b) => a.done - b.done || a.at - b.at) // sort() mixes equal ones
    readonly property bool more: root.tasks.length > root.room
    Component.onCompleted: Todo.refresh()

    Column {
        width: parent.width
        spacing: 10
        Repeater {
            model: ScriptModel { values: root.tasks.slice(0, root.more ? root.room - 1 : root.room).map(t => JSON.stringify(t)) }
            Item {
                id: row
                required property string modelData
                readonly property var task: JSON.parse(row.modelData)
                width: parent.width
                height: 22
                opacity: row.task.done ? 0.75 : 1
                Rectangle {
                    id: ring
                    anchors.verticalCenter: parent.verticalCenter
                    width: 16; height: 16; radius: 8
                    color: row.task.done ? Appearance.m3colors.m3primary : mouse.containsMouse ? Qt.alpha(Appearance.m3colors.m3primary, 0.3) : "transparent"
                    border.width: 2
                    border.color: row.task.done || mouse.containsMouse ? Appearance.m3colors.m3primary : Appearance.m3colors.m3onSurfaceVariant
                    Behavior on color { CAnim {} }
                }
                Words {
                    anchors { left: ring.right; leftMargin: 12; right: parent.right; verticalCenter: parent.verticalCenter }
                    text: row.task.text
                    color: row.task.done ? Appearance.m3colors.m3onSurfaceVariant : Appearance.m3colors.m3onSurface
                    font.strikeout: row.task.done
                }
                MouseArea {
                    id: mouse
                    anchors.verticalCenter: parent.verticalCenter
                    x: -6
                    width: 28; height: 28
                    enabled: !root.preview
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: row.task.done ? Todo.markUnfinished(row.task.at) : Todo.markDone(row.task.at)
                    Accessible.role: Accessible.CheckBox
                    Accessible.name: row.task.text
                    Accessible.checked: row.task.done
                }
            }
        }
        Words { visible: root.more; text: Translation.tr("%1 more").arg(root.tasks.length - root.room + 1); color: Appearance.m3colors.m3onSurfaceVariant; font.pixelSize: Appearance.cardPx(14) }
        Words { visible: root.tasks.length === 0; text: Translation.tr("Nothing to do"); color: Appearance.m3colors.m3onSurfaceVariant }
    }
}
