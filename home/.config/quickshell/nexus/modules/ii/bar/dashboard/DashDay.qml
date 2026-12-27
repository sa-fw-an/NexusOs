pragma ComponentBehavior: Bound
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.widgets.events
import qs.modules.common.widgets.surface
import qs.modules.ii.bar.dashboard.rows
import QtQuick

// The events of the day chosen in the month above it.
DashCard {
    id: root
    property date date
    readonly property var entries: root.visible ? CalendarEvents.on(root.date) : []
    signal closed()
    title: CalendarEvents.dayText(root.date)
    pad: 12
    titleX: 16

    HeaderIconButton {
        parent: root
        anchors { top: parent.top; right: parent.right; margins: Appearance.spacing.s }
        implicitWidth: 28; implicitHeight: 28
        iconSize: 18
        icon: "close"
        tooltip: Translation.tr("Close")
        onClicked: root.closed()
    }
    EmptyHint {
        x: Appearance.spacing.xs
        visible: root.entries.length === 0
        text: Translation.tr("No events")
    }
    StyledListView {
        anchors.fill: parent
        clip: true
        spacing: 0
        model: root.entries
        delegate: EventLine {
            required property var modelData
            entry: modelData
            date: root.date
            width: ListView.view.width
        }
    }
}
