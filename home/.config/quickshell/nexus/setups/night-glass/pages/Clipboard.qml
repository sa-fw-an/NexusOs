// From iNiR by snowarch (https://github.com/snowarch/inir), GPL-3.0-only
// (families/nihil/clipboard/NihilClipboard.qml): what was copied, newest first. A press puts it back.
import QtQuick
import Quickshell
import qs.services
import qs.services.dashboard
import qs.modules.common.act
import ".."

Item {
    id: root
    property bool live: false
    onLiveChanged: if (live) { Cliphist.refresh(); search.take(); } else search.text = ""
    readonly property var found: {
        const q = search.text.trim().toLowerCase();
        return Array.from(Cliphist.entries).map(e => ({ id: e.split("\t")[0], text: e.slice(e.indexOf("\t") + 1) })).filter(e => q === "" || e.text.toLowerCase().includes(q));
    }
    // read first, copy then: an entry that is gone from the history must not empty the clipboard
    function copy(e) {
        if (!e) return;
        Act.run(["sh", "-c", 'f=$(mktemp "${XDG_RUNTIME_DIR:-/tmp}/nexus-clip.XXXXXX") || exit 1; trap \'rm -f "$f"\' EXIT; cliphist decode "$1" > "$f" 2>/dev/null && [ -s "$f" ] || exit 1; wl-copy < "$f"', "sh", e.id],
            Translation.tr("Couldn't copy it. The clipboard is unchanged."));
        Dashboard.hide();
    }
    Field { id: search; width: parent.width; hint: Translation.tr("Search what you copied"); onAccepted: root.copy(root.found[0]); onDown: if (list.count > 0) { list.currentIndex = 0; list.forceActiveFocus(); } }
    ListView {
        id: list
        y: 54
        width: parent.width
        height: parent.height - y
        clip: true
        spacing: 4
        boundsBehavior: Flickable.StopAtBounds
        model: ScriptModel { values: root.found.map(e => e.id) } // ids: with new objects ScriptModel gives rows each other's entry
        keyNavigationEnabled: true
        Keys.onReturnPressed: root.copy(root.found[currentIndex])
        Keys.onEnterPressed: root.copy(root.found[currentIndex])
        Keys.onUpPressed: event => { if (currentIndex <= 0) search.take(); else event.accepted = false; }
        Keys.onPressed: event => search.type(event)
        delegate: Item {
            id: row
            required property string modelData
            readonly property var entry: root.found.find(e => e.id === row.modelData) ?? { id: row.modelData, text: "" }
            required property int index
            readonly property bool picture: /^\[\[ binary data .*(png|jpe?g|bmp|webp|gif)/i.test(entry.text)
            readonly property bool link: /^https?:\/\//.test(entry.text)
            width: list.width; height: 44
            Rectangle { anchors.fill: parent; radius: Look.small; color: area.containsMouse || (list.activeFocus && list.currentIndex === row.index) ? Look.fillHover : Look.fill }
            Icon { x: 14; anchors.verticalCenter: parent.verticalCenter; size: 16; color: Look.second; text: row.picture ? "image" : row.link ? "link" : "notes" }
            Words { x: 42; width: parent.width - x - 16; anchors.verticalCenter: parent.verticalCenter; size: 13; text: row.picture ? row.entry.text.replace(/^\[\[ binary data |\]\]$/g, "").trim() : row.entry.text.replace(/\s+/g, " ") }
            MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.copy(row.entry) }
            Accessible.role: Accessible.Button
            Accessible.name: entry.text
            Accessible.onPressAction: root.copy(row.entry)
        }
    }
    Empty { anchors.centerIn: parent; width: 300; visible: root.found.length === 0; icon: "clipboard"; title: search.text === "" ? Translation.tr("Nothing copied yet") : Translation.tr("Nothing found") }
}
