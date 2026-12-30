pragma ComponentBehavior: Bound
import qs.services
import qs.services.dashboard
import qs.modules.common
import qs.modules.common.act
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.modules.common.widgets.states
import qs.modules.common.widgets.surface
import qs.modules.ii.bar.dashboard.rows
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets

// Clipboard: what was copied, newest first, words at the left and pictures at the right. A click copies it again and closes
// the panel, so it can be pasted at once. The history is the one of Super+V (cliphist), and so are the small pictures.
Item {
    id: root
    readonly property bool live: root.visible && Dashboard.open
    onLiveChanged: if (root.live) { root.read(); Cliphist.refresh(); } else search.text = ""
    Component.onCompleted: if (root.live) { root.read(); Cliphist.refresh(); }
    Connections { target: Cliphist; function onEntriesChanged() { if (root.live) root.read(); } }

    property var all: [] // as last seen on screen: a copy made while the page is hidden costs nothing here
    property var byId: ({})
    function read() {
        const all = Array.from(Cliphist.entries).map(e => ({ id: e.split("\t")[0], text: e.slice(e.indexOf("\t") + 1) }))
            .map(e => Object.assign(e, { picture: /^\[\[ binary data .*(png|jpe?g|bmp|webp|gif)/i.test(e.text) }));
        const byId = {};
        for (const e of all) byId[e.id] = e;
        root.byId = byId;
        root.all = all;
        root.makeThumbs();
    }
    readonly property string query: search.text.trim().toLowerCase()
    readonly property var words: root.all.filter(e => !e.picture && (root.query === "" || e.text.toLowerCase().includes(root.query)))
    readonly property var pictures: root.all.filter(e => e.picture)
    readonly property string thumbs: `${Quickshell.env("HOME")}/.cache/nexus/clip-thumbs-288`
    property var made: ({}) // id -> true: its small picture is there
    readonly property string thumbScript: 'd="$1"; shift; mkdir -p "$d" || exit 1; for i; do [ -s "$d/$i.png" ] && { echo "$i"; continue; }; '
        + 'cliphist decode "$i" 2>/dev/null | nice -n 19 magick "-[0]" -thumbnail "288x288>" "png:$d/$i.new" 2>/dev/null && mv -f "$d/$i.new" "$d/$i.png" && echo "$i"; rm -f "$d/$i.new"; done; '
        + 'for f in "$d"/*.png; do n=${f##*/}; n=${n%.png}; case $n in ""|*[!0-9]*) continue;; esac; [ "$n" -lt "$1" ] || continue; case " $* " in *" $n "*) ;; *) rm -f "$f";; esac; done'
    function makeThumbs() {
        if (root.pictures.length === 0) return;
        if (thumbProc.running) { thumbProc.again = true; return; }
        thumbProc.command = ["sh", "-c", root.thumbScript, "sh", root.thumbs].concat(root.pictures.map(p => p.id));
        thumbProc.running = true;
    }

    Process { // small pictures, as Spotlight makes them; one that is there is kept, one whose entry is gone goes too (a higher number is a newer copy)
        id: thumbProc
        property bool again: false
        property var fresh: ({}) // together: a history can hold hundreds of pictures, and each change of `made` copies it and asks every picture again
        function show() { root.made = Object.assign({}, root.made, thumbProc.fresh); thumbProc.fresh = {}; }
        stdout: SplitParser { onRead: id => { if (!root.made[id]) { thumbProc.fresh[id] = true; Qt.callLater(thumbProc.show); } }}
        onExited: if (thumbProc.again) { thumbProc.again = false; Qt.callLater(root.makeThumbs); }
    }
    // read first, copy then: an entry that is gone from the history must not empty the clipboard
    function copy(entry) {
        if (!entry) return;
        Act.run(["sh", "-c", 'f=$(mktemp "${XDG_RUNTIME_DIR:-/tmp}/nexus-clip.XXXXXX") || exit 1; trap \'rm -f "$f"\' EXIT; cliphist decode "$1" > "$f" 2>/dev/null && [ -s "$f" ] || exit 1; wl-copy < "$f"', "sh", entry.id],
            Translation.tr("Couldn't copy it. The clipboard is unchanged."));
        Dashboard.hide();
    }
    property var leaving: [] // the ids still to be taken out: a second click does not wait for the first
    Process {
        id: dropProc
        onExited: code => {
            if (code !== 0) Act.say(Translation.tr("Couldn't take it out of the history"), "");
            if (root.leaving.length > 0) Qt.callLater(root.dropNext);
            else Cliphist.refresh();
        }
    }
    function dropNext() {
        if (dropProc.running || root.leaving.length === 0) return;
        dropProc.command = ["sh", "-c", 'printf "%s\\t\\n" "$1" | cliphist delete', "sh", root.leaving[0]];
        root.leaving = root.leaving.slice(1);
        dropProc.running = true;
    }
    function drop(entry) {
        root.leaving = root.leaving.concat([entry.id]);
        root.dropNext();
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: Appearance.spacing.m
        SearchField {
            id: search
            Layout.fillWidth: true
            placeholderText: Translation.tr("Search what you copied")
            Keys.onReturnPressed: root.copy(root.words[0])
            Keys.onEnterPressed: root.copy(root.words[0])
        }
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: Appearance.spacing.m
            DashCard {
                Layout.fillWidth: true
                Layout.fillHeight: true
                title: Translation.tr("Text")
                pad: 8
                titleX: 16
                EmptyHint {
                    x: 8
                    width: parent.width - 16
                    visible: root.words.length === 0
                    text: root.query !== "" ? Translation.tr("Nothing found") : Translation.tr("Text you copy shows up here.")
                }
                RowList {
                    model: ScriptModel { values: root.words.map(e => e.id) } // ids: with new objects ScriptModel gives rows each other's entry
                    delegate: TabRow {
                        id: row
                        required property string modelData
                        readonly property var found: root.byId[row.modelData] ?? null
                        property var entry: ({ id: row.modelData, text: "" })
                        onFoundChanged: if (row.found) row.entry = row.found // a row on its way out keeps its words
                        Component.onCompleted: if (row.found) row.entry = row.found
                        width: ListView.view.width
                        icon: /^https?:\/\//.test(row.entry.text) ? "link" : "notes"
                        title: row.entry.text.replace(/\s+/g, " ").trim()
                        titleElide: Text.ElideRight
                        actionIcon: "close"
                        actionTip: Translation.tr("Take out of the history")
                        onOpened: root.copy(row.entry)
                        onActed: root.drop(row.entry)
                    }
                }
            }
            DashCard {
                visible: root.pictures.length > 0 && root.query === ""
                Layout.preferredWidth: Appearance.room(300)
                Layout.fillHeight: true
                title: Translation.tr("Pictures")
                pad: 8
                titleX: 16
                GridView {
                    id: grid
                    anchors.fill: parent
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    cellWidth: width / 2
                    cellHeight: Math.round(cellWidth * 0.75)
                    model: ScriptModel { values: root.pictures.map(e => e.id) }
                    delegate: Item {
                        id: pic
                        required property string modelData
                        width: grid.cellWidth
                        height: grid.cellHeight
                        activeFocusOnTab: true
                        Accessible.role: Accessible.Button
                        Accessible.name: Translation.tr("Copied picture")
                        Accessible.onPressAction: pic.take()
                        Keys.onReturnPressed: pic.take()
                        Keys.onEnterPressed: pic.take()
                        Keys.onSpacePressed: pic.take()
                        function take() { root.copy({ id: pic.modelData }); }
                        onActiveFocusChanged: if (pic.activeFocus) grid.currentIndex = grid.indexAt(pic.x + 1, pic.y + 1) // Tab reached it: into view
                        ClippingRectangle {
                            anchors { fill: parent; margins: Appearance.spacing.xs }
                            radius: Appearance.rounding.verysmall
                            color: Appearance.colors.colLayer2
                            Image {
                                anchors.fill: parent
                                source: root.made[pic.modelData] ? FileUtils.fileUrl(`${root.thumbs}/${pic.modelData}.png`) : ""
                                asynchronous: true
                                cache: false
                                sourceSize: Qt.size(288, 288)
                                fillMode: Image.PreserveAspectCrop
                            }
                            HoverLayer { hovered: over.containsMouse; pressed: over.pressed }
                        }
                        FocusRing { show: pic.activeFocus }
                        MouseArea {
                            id: over
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: pic.take()
                        }
                    }
                }
            }
        }
    }
}
