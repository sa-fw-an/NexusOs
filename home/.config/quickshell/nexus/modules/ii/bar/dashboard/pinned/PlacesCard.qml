pragma ComponentBehavior: Bound
import qs.services
import qs.services.dashboard
import qs.services.dashboard.recents
import qs.modules.ii.bar.dashboard
import qs.modules.ii.bar.dashboard.rows
import QtQuick

// Dashboard > Pins: the home folders and the trash, as in the Files sidebar.
DashCard {
    id: root
    signal pinned(string path, string kind)
    title: Translation.tr("Places")
    pad: 8
    titleX: 16
    readonly property var icons: ({ Home: "home", Desktop: "desktop_windows", Documents: "docs", Downloads: "download", Music: "music_note",
        Pictures: "image", Projects: "code", Videos: "movie", Trash: "delete" })
    RowList {
        model: Recents.places
        delegate: TabRow {
            id: row
            required property var modelData
            readonly property bool isPinned: Dashboard.pins.some(p => p.path === row.modelData.path)
            width: ListView.view.width
            title: Translation.tr(row.modelData.name)
            detail: row.modelData.count === 0 ? Translation.tr("Empty") : row.modelData.count === 1 ? Translation.tr("1 item") : Translation.tr("%1 items").arg(row.modelData.count)
            icon: root.icons[row.modelData.name] ?? "folder"
            actionIcon: row.modelData.name === "Trash" ? "" : "keep"
            actionOn: row.isPinned
            actionTip: row.isPinned ? Translation.tr("Unpin") : Translation.tr("Pin")
            onOpened: Dashboard.openPin({ kind: "folder", path: row.modelData.path })
            onActed: row.isPinned ? Dashboard.removePin(row.modelData.path) : root.pinned(row.modelData.path, "folder")
        }
    }
}
