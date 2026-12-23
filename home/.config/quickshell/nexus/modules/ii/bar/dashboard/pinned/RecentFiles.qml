pragma ComponentBehavior: Bound
import qs.services
import qs.services.dashboard
import qs.services.dashboard.recents
import qs.modules.common.functions
import qs.modules.ii.bar.dashboard
import qs.modules.ii.bar.dashboard.rows
import QtQuick

// Dashboard > Pins: files opened or changed lately (Windows "Recommended", macOS Recents); the pin keeps one.
DashCard {
    id: root
    property var iconFor: null // (pin) => icon path
    signal pinned(string path, string kind)
    title: Translation.tr("Recent files")
    pad: 8
    titleX: 16
    EmptyHint {
        x: 8
        width: parent.width - 16
        visible: Recents.loaded && Recents.files.length === 0
        text: Translation.tr("Files you open or save show up here.")
    }
    RowList {
        model: Recents.files
        delegate: TabRow {
            id: row
            required property var modelData
            readonly property bool isPinned: Dashboard.pins.some(p => p.path === row.modelData.path)
            width: ListView.view.width
            title: row.modelData.name
            detail: row.modelData.dir
            trailing: NotificationUtils.getFriendlyNotifTimeString(row.modelData.at)
            icon: "description"
            picture: /\.(png|jpe?g|webp|gif|bmp)$/i.test(row.modelData.name)
            image: row.picture ? FileUtils.fileUrl(row.modelData.path) : root.iconFor ? root.iconFor({ kind: "file", name: row.modelData.name }) : ""
            actionIcon: "keep"
            actionOn: row.isPinned
            actionTip: row.isPinned ? Translation.tr("Unpin") : Translation.tr("Pin")
            onOpened: Dashboard.openPin({ kind: "file", path: row.modelData.path })
            onActed: row.isPinned ? Dashboard.removePin(row.modelData.path) : root.pinned(row.modelData.path, "file")
        }
    }
}
