// From caelestia-desktop-hud, modules/background/DesktopAgenda.qml (GPL-3.0)
pragma ComponentBehavior: Bound
import QtQuick
import qs.services
import qs.services.dashboard
import qs.services.dashboard.notes
import qs.modules.common
import "."

// The next reminders (Dashboard > Board, or "remind" in Spotlight).
Block {
    id: root
    heading: Translation.tr("Agenda")
    readonly property int room: Math.floor((root.body.height + 12) / 53)
    readonly property var next: Notes.reminders.filter(r => r.at * 1000 > DateTime.now.getTime())
    Component.onCompleted: Notes.refresh()
    TextMetrics { id: widest; font { family: Appearance.font.family.main; pixelSize: 16; weight: Font.Bold } text: root.clock(new Date(2000, 0, 1, 22, 0)) }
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
                readonly property real indent: Math.ceil(widest.advanceWidth) + 16
                Words { text: root.clock(new Date(row.modelData.at * 1000)); color: Appearance.m3colors.m3primary; font.weight: Font.Bold }
                Words { x: row.indent; width: parent.width - x; text: row.modelData.text }
                Words { x: row.indent; y: 23; width: parent.width - x; text: root.day(row.modelData.at * 1000); font.pixelSize: 13 }
            }
        }
        Words { visible: root.next.length === 0; text: Translation.tr("Nothing planned"); color: Appearance.m3colors.m3onSurfaceVariant }
    }
}
