import QtQuick
import qs.services
import qs.services.dashboard
import "../.."

// The month, the next events and what is still to do.
Page {
    id: root
    implicitHeight: 226
    readonly property var open: Todo.list.map((t, i) => Object.assign({ at: i }, t)).filter(t => !t.done)
    readonly property var next: root.live ? CalendarEvents.upcoming(7, false).slice(0, root.open.length > 1 ? 3 : 4) : []
    Component.onCompleted: Todo.refresh()
    Month { look: root.look; width: 220; height: 226 }
    Item {
        x: 240
        width: parent.width - x
        height: parent.height
        Label { look: root.look; text: root.next.length > 0 ? Translation.tr("Next") : Translation.tr("To do"); color: root.look.accent; font.weight: Font.DemiBold }
        Label { look: root.look; anchors.right: parent.right; visible: root.open.length > 0 && root.next.length === 0; text: root.open.length; color: root.look.third }
        Column {
            y: 24
            width: parent.width
            spacing: 2
            Repeater {
                model: root.next
                Item {
                    id: event
                    required property var modelData
                    width: parent.width; height: 36
                    Rectangle { x: 11; anchors.verticalCenter: parent.verticalCenter; width: 3; height: 26; radius: 2; color: CalendarEvents.colorOf(event.modelData.cal) }
                    Label { look: root.look; x: 24; y: 2; width: parent.width - x - (call.visible ? 30 : 0); text: event.modelData.title }
                    Label { look: root.look; x: 24; y: 18; width: parent.width - x - (call.visible ? 30 : 0); text: CalendarEvents.soonText(event.modelData); size: 11; color: root.look.second }
                    Press { id: call; look: root.look; bare: true; visible: CalendarEvents.canJoin(event.modelData); width: 26; height: 26; anchors { right: parent.right; verticalCenter: parent.verticalCenter } symbol: "videocam"; symbolSize: 17; name: Translation.tr("Join the video call"); onActivated: CalendarEvents.join(event.modelData) }
                }
            }
            Repeater {
                model: root.open.slice(0, Math.floor((162 - 38 * root.next.length) / 32))
                Item {
                    id: row
                    required property var modelData
                    width: parent.width; height: 30
                    Press { id: box; look: root.look; bare: true; width: 26; height: 26; anchors.verticalCenter: parent.verticalCenter; symbol: hovered ? "check_circle" : "radio_button_unchecked"; symbolSize: 17; name: Translation.tr("Done"); onActivated: Todo.markDone(row.modelData.at) }
                    Label { look: root.look; x: 30; width: parent.width - x; anchors.verticalCenter: parent.verticalCenter; text: row.modelData.content }
                }
            }
            Label { visible: root.open.length === 0 && root.next.length === 0; look: root.look; width: parent.width; text: Translation.tr("Nothing to do"); color: root.look.second }
        }
        Press {
            look: root.look
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: 30
            name: Translation.tr("Open the board")
            onActivated: Dashboard.show(root.screen?.name ?? "", "kanban")
            Label { look: root.look; anchors.centerIn: parent; text: Translation.tr("Open the board"); size: 12.5; font.weight: Font.DemiBold }
        }
    }
}
