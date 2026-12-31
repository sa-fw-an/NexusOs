import QtQuick
import qs.services
import qs.services.dashboard.notes

// The note pad of the Dashboard's Board, a card for each line that has text
ListCard {
    id: root
    property string size: "m"
    property bool live: true
    readonly property var lines: Notes.text.split("\n").map((t, i) => ({ at: i, line: t, text: t.replace(/^\s*(#+|[-*+]( \[[ xX]\])?)\s+/, "").trim() })).filter(l => l.text !== "")
    function replace(index: int, text: var): void {
        const l = root.lines[index], all = Notes.text.split("\n");
        if (!l || all[l.at] !== l.line) return;
        if (text === null) all.splice(l.at, 1); else all[l.at] = l.line.slice(0, l.line.replace(/\s+$/, "").length - l.text.length) + text;
        Notes.edit(all.join("\n"));
    }
    title: Translation.tr("Notes")
    hint: Translation.tr("Write a note")
    emptyText: Translation.tr("No notes yet")
    emptyIcon: "edit_note"
    firstColor: 2
    rows: root.lines
    onAdded: text => Notes.edit(Notes.text.trim() === "" ? text : `${text}\n${Notes.text}`)
    onEdited: (i, text) => root.replace(i, text)
    onRemoved: i => root.replace(i, null)
    Component.onCompleted: Notes.load()
}
