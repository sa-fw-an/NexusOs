pragma ComponentBehavior: Bound
import qs.services
import qs.services.dashboard
import qs.services.media.history
import qs.modules.common
import qs.modules.common.widgets.surface
import qs.modules.common.functions
import qs.modules.ii.bar.dashboard
import qs.modules.ii.bar.dashboard.rows
import QtQuick
import Quickshell
import qs.modules.common.themeicons

// Dashboard > Media: what was played lately; click goes back to it.
DashCard {
    id: root
    title: Translation.tr("Recently played")
    pad: 8
    titleX: 16
    HeaderIconButton {
        parent: root
        anchors { right: parent.right; top: parent.top; margins: Appearance.spacing.xs }
        implicitWidth: 32; implicitHeight: 32; iconSize: 18
        visible: MediaHistory.list.length > 0
        icon: "delete_sweep"
        iconColor: Appearance.colors.colOnSurfaceVariant
        tooltip: Translation.tr("Clear the list")
        onClicked: MediaHistory.clear()
    }
    EmptyHint {
        x: 8
        width: parent.width - 16
        visible: MediaHistory.list.length === 0
        text: Translation.tr("Songs and videos you play show up here, so you can go back to them.")
    }
    RowList {
        // rows by what they say: with a list of new objects it jumped to its top when one was removed
        model: ScriptModel { values: MediaHistory.list.map(e => JSON.stringify(e)) }
        delegate: TabRow {
            id: row
            required property string modelData
            readonly property var it: JSON.parse(row.modelData)
            width: ListView.view.width
            readonly property var entry: DesktopEntries.byId(row.it.entry) ?? DesktopEntries.heuristicLookup(row.it.entry || row.it.app)
            title: row.it.title
            titleElide: Text.ElideRight
            detail: [row.it.artist, row.it.app].filter(x => x).join(" · ")
            trailing: NotificationUtils.getFriendlyNotifTimeString(row.it.at)
            icon: "music_note"
            image: row.entry?.icon ? ThemeIcons.path(row.entry.icon, true) : ""
            actionIcon: "close"
            actionTip: Translation.tr("Remove from the list")
            onOpened: { MediaHistory.open(row.it); Dashboard.hide(); }
            onActed: MediaHistory.remove(row.it)
        }
    }
}
