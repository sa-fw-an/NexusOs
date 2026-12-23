pragma ComponentBehavior: Bound
import qs.services
import qs.services.dashboard
import qs.services.media
import qs.modules.ii.bar.dashboard
import qs.modules.ii.bar.dashboard.rows
import QtQuick

// Dashboard > Media while nothing makes a sound: the players that can be started, by name.
DashCard {
    id: root
    title: Translation.tr("Start a player")
    pad: 8
    titleX: 16
    EmptyHint {
        x: 8
        width: parent.width - 16
        visible: MediaIsland.apps.length === 0
        text: Translation.tr("No music app is installed.")
    }
    RowList {
        model: MediaIsland.apps
        delegate: TabRow {
            id: row
            required property var modelData
            width: ListView.view.width
            title: row.modelData.name
            icon: row.modelData.icon
            onOpened: { MediaIsland.launch(row.modelData); Dashboard.hide(); }
        }
    }
}
