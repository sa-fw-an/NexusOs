// From iNiR by snowarch (https://github.com/snowarch/inir), GPL-3.0-only
// (families/nihil/today/NihilToday.qml): the month, what is to do, and the notifications.
import QtQuick
import Quickshell
import qs.services
import ".."
import "../../shared"

Item {
    id: root
    property bool live: false
    readonly property var open: Todo.list.map((t, i) => Object.assign({ at: i }, t)).filter(t => !t.done)
    readonly property var news: Array.from(Notifications.list).filter(n => !!n).sort((a, b) => b.time - a.time)
    readonly property var next: root.live ? CalendarEvents.upcoming(7, false) : []
    readonly property real half: Math.min(330, width * 0.45)
    onLiveChanged: if (live) Notifications.markAllRead()
    Month { id: month; width: root.half; height: implicitHeight }
    Rectangle { // the next hours outside
        visible: sky.ready
        y: month.height + 14
        width: root.half; height: 52; radius: Look.small
        color: Look.fill
        Sky { id: sky; live: root.live }
        Rectangle { x: 13; anchors.verticalCenter: parent.verticalCenter; width: 3; height: 28; radius: 2; color: Look.ink }
        Column {
            x: 26
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - x - 50
            Words { width: parent.width; text: `${sky.temp}  ${sky.words}`; size: 13; font.weight: Font.Medium }
            Words { width: parent.width; text: [sky.range, sky.rain !== "" ? Translation.tr("Rain %1").arg(sky.rain) : ""].filter(x => x !== "").join("   "); size: 12; color: Look.second }
        }
        Icon { anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter } text: sky.icon; size: 22 }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Desk.show("", "weather") }
    }
    Item {
        x: root.half + 28
        width: parent.width - x
        height: parent.height
        Column {
            id: todo
            width: parent.width
            spacing: 4
            Head { visible: root.next.length > 0; title: Translation.tr("Next"); count: root.next.length }
            Repeater {
                model: root.next.slice(0, 3)
                Item {
                    id: event
                    required property var modelData
                    width: todo.width; height: 38
                    Rectangle { x: 2; anchors.verticalCenter: parent.verticalCenter; width: 3; height: 28; radius: 2; color: CalendarEvents.colorOf(event.modelData.cal) }
                    Words { x: 16; y: 1; width: parent.width - x - 32; text: event.modelData.title }
                    Words { x: 16; y: 20; width: parent.width - x - 32; text: event.modelData.place ? `${CalendarEvents.soonText(event.modelData)} · ${event.modelData.place}` : CalendarEvents.soonText(event.modelData); size: 12; color: Look.second }
                    Key { visible: CalendarEvents.canJoin(event.modelData); anchors { right: parent.right; verticalCenter: parent.verticalCenter } bare: true; icon: "videocam"; iconSize: 16; name: Translation.tr("Join the video call"); onPressed: CalendarEvents.join(event.modelData) }
                }
            }
            Item { visible: root.next.length > 0; width: 1; height: 4 }
            Head { title: Translation.tr("To do"); count: root.open.length; Key { bare: true; icon: "add"; iconSize: 16; name: Translation.tr("Open the board"); onPressed: Desk.show("", "board") } }
            Repeater {
                model: root.open.slice(0, root.next.length > 0 ? 3 : 4)
                Item {
                    id: task
                    required property var modelData
                    width: todo.width; height: 32
                    Key { width: 26; height: 26; x: -4; anchors.verticalCenter: parent.verticalCenter; bare: true; name: Translation.tr("Done"); onPressed: Todo.markDone(task.modelData.at); Rectangle { anchors.centerIn: parent; width: 14; height: 14; radius: 7; color: parent.hovered ? Look.ink : "transparent"; border.width: 1.5; border.color: Look.second } }
                    Words { x: 30; width: parent.width - x; anchors.verticalCenter: parent.verticalCenter; text: task.modelData.content }
                }
            }
            Words { visible: root.open.length === 0; height: 28; text: Translation.tr("Nothing to do"); color: Look.third; size: 13 }
        }
        Head {
            id: newsHead
            y: todo.height + 12
            title: Translation.tr("Notifications")
            count: root.news.length
            Key { bare: true; icon: Notifications.silent ? "bell_off" : "bell"; iconSize: 16; on: Notifications.silent; name: Translation.tr("Do not disturb"); onPressed: Notifications.silent = !Notifications.silent }
            Key { bare: true; icon: "delete"; iconSize: 16; enabled: root.news.length > 0; name: Translation.tr("Clear all"); onPressed: Notifications.discardAllNotifications() }
        }
        ListView {
            y: newsHead.y + newsHead.height + 8
            width: parent.width
            height: parent.height - y
            clip: true
            spacing: 8
            boundsBehavior: Flickable.StopAtBounds
            model: ScriptModel { values: root.news; objectProp: "notificationId" }
            delegate: Note { required property var modelData; entry: modelData; width: ListView.view.width }
        }
        Empty { visible: root.news.length === 0; y: newsHead.y + 90; width: parent.width; icon: "bell"; title: Translation.tr("All caught up"); note: "" }
    }
}
