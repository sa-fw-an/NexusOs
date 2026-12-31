pragma ComponentBehavior: Bound
import qs.modules.common.motion
import QtQuick
import qs.services
import QtQuick.Controls
import QtQuick.Effects
import QtQuick.Layouts
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.common.request

// NexusOS wallpaper picker for Settings: folder chips ("All" = every subfolder) + a dense, virtualised grid of
// cached thumbnails. Thumbnails are Freedesktop "large" PNGs (~/.cache/thumbnails/large) made by
// scripts/thumbnails/wallthumbs.sh (niced vipsthumbnail; the shell pre-warms them after login), so the grid never
// decodes full-size images. The current wallpaper wears a cookie check like the clock's shapes.
ColumnLayout {
    id: root
    property string baseFolder: `${Directories.pictures}/Wallpapers`.replace(/^file:\/\//, "")
    property string folder: "" // "" = All (base folder and its subfolders)
    readonly property bool all: root.folder === ""
    property string current: Config.options.background.wallpaperPath ?? ""
    onCurrentChanged: if (!root.listing && root.current.startsWith((root.all ? root.baseFolder : root.folder) + "/") && !root.files.includes(root.current)) lister.list() // downloaded just now
    signal thumbMade(string path) // a missing one, or a new one of a picture that was replaced
    property var files: []
    property bool listing: true
    readonly property int fileCount: root.files.length
    signal chosen(string path)
    spacing: Appearance.spacing.s

    // Stats for measuring (Settings IPC pageCall): thumbnails shown / visible delegates
    property real folderSetAt: 0
    property real firstPaintMs: -1
    property real allReadyMs: -1
    property int readyCount: 0
    function noteReady() {
        root.readyCount++;
        const t = Date.now() - root.folderSetAt;
        if (root.firstPaintMs < 0) root.firstPaintMs = t;
        if (root.readyCount >= Math.min(grid.count, grid.visibleCells)) { if (root.allReadyMs < 0) root.allReadyMs = t; }
    }
    function setFolder(f) {
        root.folderSetAt = Date.now(); root.firstPaintMs = -1; root.allReadyMs = -1; root.readyCount = 0;
        root.folder = (f === root.baseFolder && root.all) ? "" : f;
        lister.list();
    }

    function thumbFor(path) {
        const enc = path.split("/").map(p => encodeURIComponent(p)).join("/");
        return `${FileUtils.trimFileProtocol(Directories.genericCache)}/thumbnails/large/${Qt.md5("file://" + enc)}.png`;
    }

    Component.onCompleted: { root.folderSetAt = Date.now(); lister.list(); }

    Request { // image list of the folder (All: base + subfolders), then thumbnails for it
        id: lister
        function list() {
            root.listing = true;
            const dir = root.all ? root.baseFolder : root.folder;
            lister.ask(["find", "-L", dir, "-maxdepth", root.all ? "2" : "1", "-type", "f", "(",
                "-iname", "*.jpg", "-o", "-iname", "*.jpeg", "-o", "-iname", "*.png", "-o", "-iname", "*.webp",
                "-o", "-iname", "*.avif", "-o", "-iname", "*.bmp", ")", "-not", "-path", "*/.*", "-print0"]);
        }
        onAnswered: text => {
            root.files = text.split("\0").filter(l => l.length > 0).sort((a, b) => a.localeCompare(b));
            root.listing = false;
            thumbs.generate();
        }
    }

    Process {
        id: thumbs
        function generate() {
            thumbs.running = false;
            thumbs.command = [Quickshell.shellPath("scripts/thumbnails/wallthumbs.sh"), "--size", "large", "--progress"]
                .concat(root.all ? ["--recursive", root.baseFolder] : [root.folder]);
            thumbs.running = true;
        }
        stdout: SplitParser {
            onRead: line => {
                if (line.startsWith("FILE ")) root.thumbMade(line.slice(5));
            }
        }
    }

    FolderListModel {
        id: folders
        folder: `file://${root.baseFolder}`
        showFiles: false
        showDirs: true
        sortField: FolderListModel.Name
    }

    Flow { // folder chips
        Layout.fillWidth: true
        spacing: Appearance.spacing.s
        Repeater {
            model: [{ name: "All", path: "" }].concat(
                Array.from({ length: folders.count }, (_, i) => ({ name: folders.get(i, "fileName"), path: folders.get(i, "filePath") })) // without the folder it lists the home folder
                    .filter(f => f.path.startsWith(root.baseFolder + "/")))
            delegate: Rectangle {
                id: chip
                required property var modelData
                readonly property bool selected: root.folder === modelData.path
                implicitWidth: chipText.width + 24
                implicitHeight: 30
                radius: Appearance.rounding.verysmall // Settings chips are flat boxes, not pills
                color: selected ? Appearance.colors.colSelected : chipMouse.containsMouse ? ColorUtils.over(Appearance.colors.colLayer2, Appearance.colors.colLayer2Hover) : Appearance.colors.colLayer2
                border.width: selected ? 0 : 1 // same outlined chip as the dashboard's scheme chips
                border.color: Appearance.colors.colCardBorder
                Behavior on color {
                    CAnim { baseDuration: Appearance.animation.motion.fastEffects }
                }
                StyledText {
                    id: chipText
                    anchors.centerIn: parent
                    width: Math.min(implicitWidth, 200) // a long folder name elides instead of a page-wide chip
                    elide: Text.ElideMiddle
                    text: chip.modelData.name
                    font.pixelSize: Appearance.font.pixelSize.smallie
                    color: chip.selected ? Appearance.colors.colOnSelected : Appearance.colors.colOnLayer1
                }
                KeyMouseArea {
                    id: chipMouse
                    label: chip.modelData.name
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.setFolder(chip.modelData.path)
                }
            }
        }
    }

    GridView {
        id: grid
        Layout.fillWidth: true
        Layout.leftMargin: -Appearance.spacing.xs // the tiles' own margin: their edges line up with the preview above
        Layout.rightMargin: -Appearance.spacing.xs
        Layout.preferredHeight: root.fileCount === 0 ? 0 : cellHeight * Math.min(4, Math.ceil(root.fileCount / columns))
        visible: root.fileCount > 0
        readonly property int columns: Math.max(3, Math.min(5, Math.floor(width / 112)))
        readonly property int visibleCells: columns * 4
        cellWidth: Math.floor(width / columns)
        cellHeight: Math.round(cellWidth * 0.64)
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        cacheBuffer: cellHeight * 2
        model: root.files
        // one Tab stop; the arrows walk the pictures, Space or Enter uses one
        activeFocusOnTab: true
        keyNavigationEnabled: true
        onActiveFocusChanged: if (activeFocus && root.files.indexOf(root.current) >= 0) currentIndex = root.files.indexOf(root.current)
        Keys.onPressed: event => {
            if (event.key !== Qt.Key_Space && event.key !== Qt.Key_Return && event.key !== Qt.Key_Enter) return;
            if (grid.currentItem) root.chosen(grid.currentItem.filePath);
            event.accepted = true;
        }
        ScrollBar.vertical: StyledScrollBar {}

        delegate: Item {
            id: cell
            required property string modelData
            readonly property string filePath: modelData
            readonly property bool isCurrent: filePath === root.current
            width: grid.cellWidth
            height: grid.cellHeight

            Rectangle { // tile / placeholder while the thumbnail loads or is generated
                id: tile
                anchors.fill: parent
                anchors.margins: Appearance.spacing.xs
                radius: Appearance.rounding.small
                color: Appearance.colors.colLayer2
                border.width: cell.isCurrent ? 2 : (tileMouse.containsMouse ? 2 : 0)
                border.color: cell.isCurrent ? Appearance.colors.colPrimary : Qt.alpha(Appearance.colors.colOnLayer1, 0.25)
                clip: true
                scale: tileMouse.pressed ? 0.97 : 1
                Behavior on scale {
                    Anim { type: Anim.StandardSmall }
                }

                Image {
                    id: img
                    anchors.fill: parent
                    anchors.margins: tile.border.width
                    layer.enabled: true // rounded corners
                    layer.effect: MultiEffect {
                        maskEnabled: true
                        maskSource: tileMask
                        maskThresholdMin: 0.5
                        maskSpreadAtMin: 1.0
                    }
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    cache: true
                    sourceSize.width: 256
                    source: `file://${root.thumbFor(cell.filePath)}`
                    opacity: status === Image.Ready ? 1 : 0
                    Behavior on opacity { Anim { type: Anim.DefaultEffects } }
                    onStatusChanged: if (status === Image.Ready) root.noteReady()
                    Connections { // its thumbnail was just generated: load it
                        target: root
                        function onThumbMade(path) {
                            if (path !== cell.filePath.replace(/\n/g, " ")) return; // as wallthumbs.sh writes it: one line each
                            img.source = "";
                            img.cache = false; // or the picture from before comes back
                            img.source = `file://${root.thumbFor(cell.filePath)}`;
                        }
                    }
                }
                Rectangle {
                    id: tileMask
                    anchors.fill: img
                    radius: Math.max(0, tile.radius - tile.border.width)
                    visible: false
                    layer.enabled: true
                }
                KeyMouseArea {
                    id: tileMouse
                    stop: false
                    label: cell.filePath.split("/").pop()
                    ring: grid.activeFocus && cell.GridView.isCurrentItem
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onPressed: Wallpapers.expect(cell.filePath)
                    onClicked: root.chosen(cell.filePath)
                }
            }
            MaterialShapeWrappedMaterialSymbol { // current wallpaper: cookie check
                visible: cell.isCurrent
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: Appearance.spacing.s
                shape: MaterialShape.Shape.Cookie9Sided
                text: "check"
                iconSize: 14
                padding: Appearance.spacing.xs
                color: Appearance.colors.colPrimary
                colSymbol: Appearance.colors.colOnPrimary
            }
        }
    }

    ColumnLayout { // empty state
        Layout.fillWidth: true
        Layout.topMargin: Appearance.spacing.s
        Layout.bottomMargin: Appearance.spacing.s
        visible: !root.listing && root.fileCount === 0
        spacing: Appearance.spacing.s
        MaterialShapeWrappedMaterialSymbol {
            Layout.alignment: Qt.AlignHCenter
            shape: MaterialShape.Shape.Cookie9Sided
            text: "image_not_supported"
            iconSize: 22
            padding: Appearance.spacing.s
        }
        StyledText {
            Layout.alignment: Qt.AlignHCenter
            text: Translation.tr("No pictures here yet")
            font.pixelSize: Appearance.font.pixelSize.small
            color: Appearance.colors.colOnLayer1
        }
        StyledText {
            Layout.alignment: Qt.AlignHCenter
            text: Translation.tr("Add images to this folder, or use “Other file…”.")
            font.pixelSize: Appearance.font.pixelSize.smallie
            color: Appearance.colors.colSubtext
        }
    }
}
