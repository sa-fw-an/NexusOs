pragma Singleton
import QtQuick
import qs.services.dashboard
import "../theme"

// The Dashboard's board. Its cards have no dates, so what is open counts for today.
QtObject {
    id: root
    readonly property var open: [].concat(...Dashboard.kanban.slice(0, -1).map((column, index) => column.items.map(card => ({ id: card.id, text: card.text, doing: index > 0 }))))
    readonly property int pending: root.open.length
    readonly property string line: root.pending === 0 ? Tr.t("nothing to do") : Tr.t("%1 to do").arg(root.pending)
    function finish(id: string): void { Dashboard.moveCard(id, Dashboard.kanban.length - 1) }
    function show(): void { Dashboard.show("", "kanban") }
    Component.onCompleted: Dashboard.loadData()
}
