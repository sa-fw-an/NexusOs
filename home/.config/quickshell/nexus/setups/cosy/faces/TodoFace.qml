import QtQuick
import qs.services

// The to-dos of the Dashboard's Board
ListCard {
    property string size: "m"
    property bool live: true
    title: Translation.tr("To-Do")
    hint: Translation.tr("Add a task")
    emptyText: Translation.tr("Nothing to do")
    emptyIcon: "check"
    ticks: true
    rows: Todo.list.map(t => ({ text: t.content, done: t.done }))
    onAdded: text => Todo.addTask(text)
    onTicked: i => Todo.list[i]?.done ? Todo.markUnfinished(i) : Todo.markDone(i)
    onRemoved: i => Todo.deleteItem(i)
}
