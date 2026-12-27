pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.services
import qs.services.dashboard
import qs.services.dashboard.notes
import qs.modules.ii.background.widgets.kit
import qs.modules.ii.background.widgets.tile

// The next events and reminders. S: the first; M: the next three; L: the next days, each under its name.
DeskWidget {
    id: root
    type: "agenda"
    icon: "event"
    title: Translation.tr("Agenda")
    trailing: !root.small && root.lines.left > 0 ? Translation.tr("+%1 more").arg(root.lines.left) : ""
    header: !root.small

    readonly property var next: CalendarEvents.upcoming(root.large ? 14 : 30, true)
    readonly property int rowH: 34
    readonly property int dayH: 22
    // what fits: [{ day } | { entry }], and how many are left out
    readonly property var lines: {
        const out = [];
        let room = root.box.h - (root.look.ink ? 48 : 56) + 2, last = "", shown = 0;
        for (const e of root.next) {
            const day = CalendarEvents.dayText(CalendarEvents.dayOf(e)), head = root.large && day !== last;
            const need = root.rowH + (head ? root.dayH : 0);
            if (need > room) break;
            room -= need;
            if (head) out.push({ day: day });
            out.push({ entry: e });
            last = day;
            shown++;
        }
        return { list: out, left: root.next.length - shown };
    }
    Component.onCompleted: Notes.refresh()
    onLiveChanged: if (root.live) Notes.refresh()
    Connections { target: Dashboard; function onOpenChanged() { if (!Dashboard.open) Notes.refresh(); } }

    body: Component {
        Item {
            id: b
            // room for one only: a time today says more than a whole day
            readonly property var first: root.next.find(e => !e.allday && CalendarEvents.dayStart(e.start) === CalendarEvents.dayStart(CalendarEvents.minute)) ?? root.next[0] ?? null
            Item { // nothing there
                anchors.fill: parent
                visible: !b.first
                Column {
                    width: parent.width
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8
                    KitIcon { visible: !root.small; anchors.horizontalCenter: parent.horizontalCenter; text: CalendarEvents.any ? "event_available" : "calendar_add_on"; iconSize: 32; color: root.look.sub }
                    KitText {
                        width: parent.width
                        horizontalAlignment: root.small ? Text.AlignLeft : Text.AlignHCenter
                        wrapMode: Text.Wrap
                        text: CalendarEvents.any ? Translation.tr("Nothing planned") : Translation.tr("Add your calendar in Settings")
                        font.family: root.look.font
                        font.pixelSize: root.look.body
                        color: root.look.sub
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    enabled: !root.preview && !b.first && !CalendarEvents.any
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Quickshell.execDetached(["qs", "-c", "nexus", "ipc", "call", "settings", "open", "Calendars"])
                }
            }
            Item { // S
                anchors.fill: parent
                visible: root.small && b.first !== null
                KitText {
                    id: dayName
                    width: parent.width - 28 // the menu button comes there
                    elide: Text.ElideRight
                    text: b.first ? CalendarEvents.dayText(CalendarEvents.dayOf(b.first)) : ""
                    textFormat: Text.PlainText
                    font.family: root.look.font
                    font.pixelSize: root.look.body
                    font.weight: Font.Medium
                    color: root.look.accent
                }
                Rectangle {
                    id: bar
                    anchors { top: dayName.bottom; topMargin: 8; bottom: clock.top; bottomMargin: 8 }
                    width: 4
                    radius: root.look.ink ? 0 : 2
                    color: root.look.ink || !b.first || b.first.reminder ? root.look.accent : CalendarEvents.colorOf(b.first.cal)
                }
                KitText {
                    anchors { left: bar.right; leftMargin: 10; right: parent.right; verticalCenter: bar.verticalCenter }
                    height: Math.min(implicitHeight, bar.height + 4)
                    wrapMode: Text.Wrap
                    maximumLineCount: 3
                    elide: Text.ElideRight
                    textFormat: Text.PlainText
                    shouldUseNumberFont: false
                    text: b.first?.title ?? ""
                    font.family: root.look.font
                    font.pixelSize: root.look.body + 2
                    font.weight: Font.Medium
                    color: root.look.fg
                }
                KitText {
                    id: clock
                    anchors.bottom: parent.bottom
                    width: parent.width
                    elide: Text.ElideRight
                    text: b.first ? CalendarEvents.timeText(b.first, CalendarEvents.dayOf(b.first)) : ""
                    font.family: root.look.font
                    font.pixelSize: root.look.caption
                    color: root.look.sub
                }
            }
            Column { // M, L
                width: parent.width
                visible: !root.small
                Repeater {
                    model: root.small ? [] : root.lines.list
                    Item {
                        id: line
                        required property var modelData
                        required property int index
                        readonly property var entry: line.modelData.entry ?? null
                        width: parent.width
                        height: line.entry ? root.rowH : root.dayH
                        KitText {
                            visible: !line.entry
                            anchors.verticalCenter: parent.verticalCenter
                            text: line.modelData.day ?? ""
                            font.family: root.look.font
                            font.pixelSize: root.look.caption
                            font.weight: Font.DemiBold
                            color: root.look.accent
                        }
                        Rectangle {
                            visible: line.entry !== null && !line.entry.reminder
                            anchors.verticalCenter: parent.verticalCenter
                            width: 4
                            height: 26
                            radius: root.look.ink ? 0 : 2
                            color: !line.entry || root.look.ink ? root.look.accent : CalendarEvents.colorOf(line.entry.cal)
                        }
                        KitIcon {
                            visible: !!line.entry?.reminder
                            x: -4
                            anchors.verticalCenter: parent.verticalCenter
                            text: "alarm"
                            iconSize: 14
                            color: root.look.sub
                        }
                        Column {
                            visible: line.entry !== null
                            x: 14
                            width: parent.width - x - (call.visible ? 32 : 0)
                            anchors.verticalCenter: parent.verticalCenter
                            KitText {
                                width: parent.width
                                elide: Text.ElideRight
                                textFormat: Text.PlainText
                                shouldUseNumberFont: false
                                text: line.entry?.title ?? ""
                                font.family: root.look.font
                                font.pixelSize: root.look.body
                                color: root.look.fg
                            }
                            KitText {
                                readonly property string time: !line.entry ? "" : root.large ? CalendarEvents.timeText(line.entry, CalendarEvents.dayOf(line.entry)) : CalendarEvents.soonText(line.entry)
                                width: parent.width
                                elide: Text.ElideRight
                                textFormat: Text.PlainText
                                shouldUseNumberFont: false
                                text: line.entry?.place ? `${time} · ${line.entry.place}` : time
                                font.family: root.look.font
                                font.pixelSize: root.look.caption
                                color: root.look.sub
                            }
                        }
                        TileButton {
                            id: call
                            visible: line.entry !== null && !root.preview && CalendarEvents.canJoin(line.entry)
                            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                            look: root.look
                            glyph: "videocam"
                            size: 26
                            onActivated: CalendarEvents.join(line.entry)
                        }
                    }
                }
            }
        }
    }
}
