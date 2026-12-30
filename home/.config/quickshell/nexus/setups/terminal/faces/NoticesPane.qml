// From iNiR by snowarch (https://github.com/snowarch/inir), GPL-3.0-only
// (families/ansi/modules/NoticesPane.qml).
import QtQuick
import qs.services
import qs.services.dashboard
import qs.modules.common
import ".."

Pane {
    id: root
    readonly property var list: Array.from(Notifications.list).filter(n => !!n).sort((a, b) => b.time - a.time)
    title: Tui.say(Translation.tr("Notifications"))
    status: Notifications.silent ? Tui.say(Translation.tr("Quiet")) : list.length > 0 ? String(list.length) : ""
    empty: list.length > 0 ? "" : Tui.say(Translation.tr("All caught up"))
    Column {
        width: parent.width
        Repeater {
            model: root.list.slice(0, Math.max(1, Math.floor((root.rows - 1) / 3)))
            Item {
                id: note
                required property var modelData
                readonly property bool grave: parseInt(modelData.urgency ?? "1") >= 2
                width: parent.width; height: 3 * Tui.ch
                Rectangle { width: 2; height: 2 * Tui.ch; color: note.grave ? Tui.red : area.containsMouse ? Tui.accent : Tui.line }
                Row {
                    x: Tui.cw
                    spacing: Tui.cw
                    T { id: time; text: Qt.locale().toString(new Date(note.modelData.time), Config.options?.time.format ?? "hh:mm"); color: Tui.dim }
                    T { id: app; text: note.modelData.appName; color: Tui.accent; width: Math.min(implicitWidth, 14 * Tui.cw) }
                    T { text: note.modelData.summary; font.bold: true; width: note.width - time.width - app.width - 4 * Tui.cw }
                }
                T { x: Tui.cw; y: Tui.ch; width: parent.width - x; text: Notifications.plainBody(note.modelData); color: Tui.soft }
                MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Dashboard.showNotifications("") }
            }
        }
    }
    Do { visible: root.list.length > 0; anchors { bottom: parent.bottom; right: parent.right } boxed: false; say: Tui.say(Translation.tr("Clear all")); tone: Tui.dim; onPressed: Notifications.discardAllNotifications() }
}
