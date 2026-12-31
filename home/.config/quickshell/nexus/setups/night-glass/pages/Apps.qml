// From iNiR by snowarch (https://github.com/snowarch/inir), GPL-3.0-only
// (families/nihil/apps/NihilApps.qml): every app in a grid.
import QtQuick
import Quickshell
import qs.services
import qs.services.dashboard
import qs.modules.common.act
import qs.modules.common.functions
import qs.modules.common.themeicons
import ".."

Item {
    id: root
    property bool live: false
    onLiveChanged: if (live) search.take(); else search.text = ""
    readonly property var found: {
        const q = search.text.trim().toLowerCase(), all = Array.from(AppSearch.list).sort((a, b) => a.name.localeCompare(b.name));
        if (q === "") return all;
        const rank = a => { const n = a.name.toLowerCase(); return n.startsWith(q) ? 0 : n.includes(" " + q) ? 1 : n.includes(q) ? 2 : (a.genericName ?? "").toLowerCase().includes(q) ? 3 : 9; };
        return all.map((a, i) => ({ a: a, r: rank(a), i: i })).filter(x => x.r < 9).sort((x, y) => x.r - y.r || x.i - y.i).map(x => x.a);
    }
    function launch(app) {
        if (!app) return;
        // execute() leaves out "Terminal=true": an app for the terminal (btop, micro) ended at once, unseen
        if (app.runInTerminal) Act.launch(["xdg-terminal-exec"].concat(app.command), Translation.tr("Couldn't open %1").arg(app.name));
        else if (app.workingDirectory || app.command.length === 0) app.execute();
        else Act.launch(app.command, Translation.tr("Couldn't open %1").arg(app.name)); // execute() says nothing when the program is not there
        Dashboard.hide();
    }
    Field { id: search; width: parent.width; hint: Translation.tr("Search apps"); onAccepted: root.launch(root.found[0]); onDown: if (grid.count > 0) { grid.currentIndex = 0; grid.forceActiveFocus(); } }
    GridView {
        id: grid
        y: 54
        width: parent.width
        height: parent.height - y
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        readonly property int columns: 6
        cellWidth: Math.floor(width / columns)
        cellHeight: 106
        cacheBuffer: 220
        model: ScriptModel { values: root.found; objectProp: "id" }
        keyNavigationEnabled: true
        Keys.onReturnPressed: root.launch(root.found[currentIndex])
        Keys.onEnterPressed: root.launch(root.found[currentIndex])
        Keys.onUpPressed: event => { if (currentIndex < columns) search.take(); else event.accepted = false; }
        Keys.onPressed: event => search.type(event)
        delegate: Item {
            id: cell
            required property var modelData
            required property int index
            readonly property bool marked: area.containsMouse || (grid.activeFocus && grid.currentIndex === index) || (search.text !== "" && index === 0 && !grid.activeFocus)
            width: grid.cellWidth; height: grid.cellHeight
            Rectangle { anchors { fill: parent; margins: 3 } radius: Look.card; color: cell.marked ? Look.fillHover : "transparent" }
            Rectangle { visible: picture.status !== Image.Ready; x: (parent.width - 46) / 2; y: 14; width: 46; height: 46; radius: 14; color: Look.fillHover; Words { anchors.centerIn: parent; text: cell.modelData.name.charAt(0).toUpperCase(); size: 20 } }
            Image { id: picture; x: (parent.width - 46) / 2; y: 14; width: 46; height: 46; sourceSize: Qt.size(92, 92); asynchronous: true; source: (cell.modelData.icon ?? "").startsWith("/") ? FileUtils.fileUrl(cell.modelData.icon) : ThemeIcons.path(cell.modelData.icon, true) }
            Words { y: 68; x: 8; width: parent.width - 16; horizontalAlignment: Text.AlignHCenter; text: cell.modelData.name; size: 12.5; color: cell.marked ? Look.ink : Look.second }
            MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.launch(cell.modelData) }
            Accessible.role: Accessible.Button
            Accessible.name: modelData.name
            Accessible.onPressAction: root.launch(cell.modelData)
        }
    }
    Empty { anchors.centerIn: parent; width: 300; visible: root.found.length === 0; icon: "search"; title: Translation.tr("No app by that name") }
}
