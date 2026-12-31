pragma Singleton
pragma ComponentBehavior: Bound

import qs.services.dashboard
import QtQuick
import Quickshell

/**
 * The to-do list of the right sidebar and the Calendar widget: the same tasks as the Dashboard's Board
 * (Dashboard.kanban). "Done" is the Board's last column, everything before it is still to do.
 * Each item is an object with "content" and "done" properties, and the id of its card.
 */
Singleton {
    id: root
    readonly property var list: [].concat(...Dashboard.kanban.map((col, c) => col.items.map(i => ({ content: i.text, done: c === root.doneColumn, id: i.id }))))
    readonly property int doneColumn: 2

    Component.onCompleted: Dashboard.loadData() // the Board file is read on first use

    function addItem(item) { Dashboard.addCard(item.done ? root.doneColumn : 0, item.content); }
    function addTask(desc) { root.addItem({ content: desc, done: false }); }
    property real goneAt: 0
    // a done or deleted task leaves the list and the next one takes its place: the second press of a double click is not for that one
    function again() {
        if (Math.abs(Date.now() - root.goneAt) < Application.styleHints.mouseDoubleClickInterval) return true;
        root.goneAt = Date.now();
        return false;
    }
    function markDone(index) { if (root.list[index] && !root.again()) Dashboard.moveCard(root.list[index].id, root.doneColumn); }
    function markUnfinished(index) { if (root.list[index]) Dashboard.moveCard(root.list[index].id, 0); }
    function deleteItem(index) { if (root.list[index] && !root.again()) Dashboard.removeCard(root.list[index].id); }
    function refresh() { Dashboard.loadData(); }
}
