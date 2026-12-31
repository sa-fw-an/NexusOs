// From caelestia-desktop-hud, modules/background/DesktopAgenda.qml (GPL-3.0)
pragma ComponentBehavior: Bound
import QtQuick
import qs.services
import qs.services.dashboard
import qs.services.dashboard.notes
import qs.modules.common
import "."

// The next events and reminders (Settings > Calendars, Dashboard > Board, or "remind" in Spotlight).
Block {
    id: root
    heading: Translation.tr("Agenda")
    readonly property int room: Math.floor((root.body.height + 12) / 53)
    readonly property var next: CalendarEvents.upcoming(30, true)
    Component.onCompleted: Notes.refresh()
    TextMetrics { id: widest; font { family: Appearance.font.family.main; pixelSize: Appearance.cardPx(16); weight: Font.Bold } text: root.clock(new Date(2000, 0, 1, 22, 0)) }
    function clock(at: var): string { return Qt.locale().toString(at, Config.options.time.format); }
    onLiveChanged: if (root.live) Notes.refresh()
    Connections { target: Dashboard; function onOpenChanged() { if (!Dashboard.open) Notes.refresh(); } }
    function day(ms: real): string {
        const at = new Date(ms), then = new Date(at.getFullYear(), at.getMonth(), at.getDate()), now = DateTime.now;
        const days = Math.round((then - new Date(now.getFullYear(), now.getMonth(), now.getDate())) / 86400000);
        return days === 0 ? Translation.tr("Today") : days === 1 ? Translation.tr("Tomorrow") : DateTime.calendarLocale.toString(at, "dddd d MMMM");
    }

    Column {
        width: parent.width
        spacing: 12
        Repeater {
            model: root.next.slice(0, root.room)
            Item {
                id: row
                required property var modelData
                width: parent.width
                height: 41
                readonly property bool earlier: !row.modelData.allday && row.modelData.start < CalendarEvents.dayOf(row.modelData).getTime() // began on an earlier day
                readonly property real indent: Math.ceil(widest.advanceWidth) + 16
                Words { text: row.modelData.allday || row.earlier ? Qt.locale().toString(CalendarEvents.dayOf(row.modelData), "ddd") : root.clock(new Date(row.modelData.start)); color: Appearance.m3colors.m3primary; font.weight: Font.Bold }
                Words { x: row.indent; width: parent.width - x; text: row.modelData.title }
                Words { x: row.indent; y: Appearance.cardPx(23); width: parent.width - x; text: root.day(CalendarEvents.dayOf(row.modelData).getTime()) + (row.earlier ? " • " + CalendarEvents.timeText(row.modelData, CalendarEvents.dayOf(row.modelData)) : ""); font.pixelSize: Appearance.cardPx(13) }
            }
        }
        Words { visible: root.next.length === 0; text: Translation.tr("Nothing planned"); color: Appearance.m3colors.m3onSurfaceVariant }
    }
}
