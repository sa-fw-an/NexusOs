// From iNiR by snowarch (https://github.com/snowarch/inir), GPL-3.0-only
// (families/nihil/clipboard/NihilClipboard.qml): what was copied, newest first. A press puts it back.
import QtQuick
import Quickshell
import qs.services
import qs.services.dashboard
import ".."

Item {
    id: root
    property bool live: false
    onLiveChanged: if (live) { Cliphist.refresh(); search.take(); } else search.text = ""
    readonly property var found: {
        const q = search.text.trim().toLowerCase();
        return Array.from(Cliphist.entries).map(e => ({ raw: e, id: e.split("\t")[0], text: e.slice(e.indexOf("\t") + 1) })).filter(e => q === "" || e.text.toLowerCase().includes(q));
    }
    function copy(e) { if (!e) return; Quickshell.execDetached(["sh", "-c", 'printf %s "$1" | cliphist decode | wl-copy', "sh", e.raw]); Dashboard.hide(); }
    Field { id: search; width: parent.width; hint: Translation.tr("Search what you copied"); onAccepted: root.copy(root.found[0]); onDown: if (list.count > 0) { list.currentIndex = 0; list.forceActiveFocus(); } }
    ListView {
        id: list
        y: 54
        width: parent.width
        height: parent.height - y
        clip: true
        spacing: 4
        boundsBehavior: Flickable.StopAtBounds
        model: ScriptModel { values: root.found; objectProp: "id" }
        keyNavigationEnabled: true
        Keys.onReturnPressed: root.copy(root.found[currentIndex])
        Keys.onEnterPressed: root.copy(root.found[currentIndex])
        Keys.onUpPressed: event => { if (currentIndex <= 0) search.take(); else event.accepted = false; }
        Keys.onPressed: event => search.type(event)
        delegate: Item {
            id: row
            required property var modelData
            required property int index
            readonly property bool picture: /^\[\[ binary data .*(png|jpe?g|bmp|webp|gif)/i.test(modelData.text)
            readonly property bool link: /^https?:\/\//.test(modelData.text)
            width: list.width; height: 44
            Rectangle { anchors.fill: parent; radius: Look.small; color: area.containsMouse || (list.activeFocus && list.currentIndex === row.index) ? Look.fillHover : Look.fill }
            Icon { x: 14; anchors.verticalCenter: parent.verticalCenter; size: 16; color: Look.second; text: row.picture ? "image" : row.link ? "link" : "notes" }
            Words { x: 42; width: parent.width - x - 16; anchors.verticalCenter: parent.verticalCenter; size: 13; text: row.picture ? row.modelData.text.replace(/^\[\[ binary data |\]\]$/g, "").trim() : row.modelData.text.replace(/\s+/g, " ") }
            MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.copy(row.modelData) }
            Accessible.role: Accessible.Button
            Accessible.name: modelData.text
            Accessible.onPressAction: root.copy(row.modelData)
        }
    }
    Empty { anchors.centerIn: parent; width: 300; visible: root.found.length === 0; icon: "clipboard"; title: search.text === "" ? Translation.tr("Nothing copied yet") : Translation.tr("Nothing found") }
}
