pragma ComponentBehavior: Bound
import qs.services
import qs.services.dashboard
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.widgets.surface
import qs.modules.common.functions
import qs.modules.common.motion
import qs.modules.common.widgets.states
import qs.modules.common.motion
import QtQuick
import QtQuick.Layouts
import qs.modules.common.effects
import qs.modules.common.act
import Quickshell
import Quickshell.Widgets

// Wallpapers: search, folders, light/dark, matugen scheme; thumbnails from the shared Freedesktop cache
// (scripts/thumbnails/wallthumbs.sh via Wallpapers.generateThumbnail); click applies via switchwall.sh.
Item {
    id: root
    readonly property var schemes: [
        // the same sentence-case, translated names as Settings › Theme & colours ("Tonal spot", not "Tonal Spot")
        { id: "scheme-tonal-spot", name: Translation.tr("Tonal spot") }, { id: "scheme-expressive", name: Translation.tr("Expressive") },
        { id: "scheme-fidelity", name: Translation.tr("Fidelity") }, { id: "scheme-content", name: Translation.tr("Content") },
        { id: "scheme-rainbow", name: Translation.tr("Rainbow") }, { id: "scheme-neutral", name: Translation.tr("Neutral") },
        { id: "scheme-monochrome", name: Translation.tr("Monochrome") },
    ]
    readonly property string scheme: Config.options.appearance.palette.type
    readonly property string current: Config.options.background.wallpaperPath ?? ""
    // Win11 Personalisation / our Settings › Wallpaper: open in the current wallpaper's folder,
    // with a breadcrumb row, and scroll the current image into view
    readonly property string wallRoot: FileUtils.trimFileProtocol(`${Directories.pictures}/Wallpapers`)
    readonly property string currentDir: root.current.substring(0, root.current.lastIndexOf("/"))
    readonly property var crumbs: {
        const dir = Wallpapers.effectiveDirectory;
        const out = [{ name: Translation.tr("All"), path: root.wallRoot }];
        if (!dir.startsWith(root.wallRoot + "/")) return out;
        let acc = root.wallRoot;
        for (const part of dir.slice(root.wallRoot.length + 1).split("/").filter(x => x)) {
            acc += "/" + part;
            out.push({ name: part, path: acc });
        }
        return out;
    }
    property bool located: false
    function locateCurrent() {
        if (root.located || !root.current) return;
        for (let i = 0; i < Wallpapers.folderModel.count; i++) {
            if (FileUtils.trimFileProtocol(Wallpapers.folderModel.get(i, "filePath")) === root.current) {
                grid.positionViewAtIndex(i, GridView.Contain);
                root.located = true;
                return;
            }
        }
    }
    Connections { target: Wallpapers.folderModel; function onCountChanged() { Qt.callLater(root.locateCurrent); } }
    Connections { target: Wallpapers; function onDirectoryChanged() { if (root.visited) Wallpapers.generateThumbnail("large"); } }
    // the page is built ahead and kept: each visit starts here, and its end puts the search and the preview away
    readonly property bool visited: Dashboard.open && Dashboard.tab === "wallpapers"
    onVisitedChanged: root.visited ? root.begin() : root.end()
    Component.onCompleted: if (root.visited) root.begin()
    function begin() {
        root.located = false;
        Wallpapers.generateThumbnail("large");
        if (`${root.currentDir}/`.startsWith(root.wallRoot + "/") && Wallpapers.effectiveDirectory !== root.currentDir)
            Wallpapers.setDirectory(root.currentDir);
        else Qt.callLater(root.locateCurrent);
    }
    function end() {
        search.text = "";
        Wallpapers.searchQuery = "";
        if (Dashboard.tab !== "wallpapers") Dashboard.wallPreview = "";
    }
    Component.onDestruction: if (root.visited) { Wallpapers.searchQuery = ""; Dashboard.wallPreview = ""; }
    // where the wipe starts (centre of the clicked thumbnail, in this tab's coordinates)
    property point wipeFrom: Qt.point(width / 2, height / 2)

    ColumnLayout {
        anchors.fill: parent
        spacing: Appearance.spacing.m

        RowLayout { // toolbar
            Layout.fillWidth: true
            spacing: Appearance.spacing.s
            SearchField { // the shared search field (Settings sidebar)
                id: search
                Layout.fillWidth: true
                placeholderText: Translation.tr("Search wallpapers")
                onTextChanged: Wallpapers.searchQuery = text
            }
            HeaderIconButton { // up a folder
                visible: Wallpapers.effectiveDirectory !== FileUtils.trimFileProtocol(`${Directories.pictures}/Wallpapers`)
                icon: "arrow_upward"
                tooltip: Translation.tr("Up a folder")
                onClicked: Wallpapers.navigateUp()
            }
            SettingsSegmented { // light / dark
                options: [{ label: Translation.tr("Light"), value: false }, { label: Translation.tr("Dark"), value: true }]
                currentValue: Dashboard.dark
                onSelected: value => { if (value !== Dashboard.dark) MaterialThemeLoader.setDarkMode(value); }
            }
        }

        Flow { // breadcrumb (where am I), flat chips like the scheme row
            Layout.fillWidth: true
            visible: root.crumbs.length > 1 || Wallpapers.effectiveDirectory !== root.wallRoot
            spacing: Appearance.spacing.xxs
            Repeater {
                model: root.crumbs
                Row {
                    id: crumb
                    required property var modelData
                    required property int index
                    spacing: Appearance.spacing.xxs
                    MaterialSymbol { visible: crumb.index > 0; anchors.verticalCenter: parent.verticalCenter; text: Translation.rightToLeft ? "chevron_left" : "chevron_right"; iconSize: 16; color: Appearance.colors.colSubtext }
                    Rectangle {
                        id: crumbBox
                        readonly property bool last: crumb.index === root.crumbs.length - 1
                        function go() { if (!crumbBox.last) Wallpapers.setDirectory(crumb.modelData.path); }
                        activeFocusOnTab: !crumbBox.last
                        Accessible.role: crumbBox.last ? Accessible.StaticText : Accessible.Button
                        Accessible.name: crumb.modelData.name
                        Accessible.onPressAction: crumbBox.go()
                        Keys.onReturnPressed: crumbBox.go()
                        Keys.onEnterPressed: crumbBox.go()
                        Keys.onSpacePressed: crumbBox.go()
                        FocusRing { show: crumbBox.activeFocus }
                        width: crumbText.width + 16; height: Appearance.room(26); radius: Appearance.rounding.verysmall
                        color: crumbMouse.containsMouse && !last ? Appearance.colors.colLayer1Hover : "transparent"
                        StyledText { id: crumbText; anchors.centerIn: parent; width: Math.min(implicitWidth, 220); elide: Text.ElideMiddle; text: crumb.modelData.name; /* long folder names elide */ color: parent.last ? Appearance.colors.colOnLayer1 : Appearance.colors.colSubtext; font.pixelSize: Appearance.font.pixelSize.smallie; font.weight: parent.last ? Font.Medium : Font.Normal }
                        MouseArea { id: crumbMouse; anchors.fill: parent; hoverEnabled: true; enabled: !parent.last; cursorShape: Qt.PointingHandCursor; onClicked: crumbBox.go() }
                    }
                }
            }
        }

        Flow { // scheme chips
            Layout.fillWidth: true
            spacing: Appearance.spacing.s
            Repeater {
                model: root.schemes
                Rectangle {
                    id: chip
                    required property var modelData
                    readonly property bool active: root.scheme === chip.modelData.id || (root.scheme === "auto" && chip.modelData.id === "scheme-tonal-spot")
                    // flat option, like a SettingsSegmented segment (no pills)
                    width: chipText.implicitWidth + 24; height: Appearance.sizes.controlHeight; radius: Appearance.rounding.verysmall
                    color: chip.active ? Appearance.colors.colSelected : chipMouse.containsMouse ? ColorUtils.over(Appearance.colors.colLayer1, Appearance.colors.colLayer1Hover) : Appearance.colors.colLayer1
                    border.width: chip.active ? 0 : 1
                    border.color: Qt.alpha(Appearance.colors.colOutlineVariant, 0.8)
                    StyledText { id: chipText; anchors.centerIn: parent; text: chip.modelData.name; color: chip.active ? Appearance.colors.colOnSelected : Appearance.colors.colOnLayer1; font.pixelSize: Appearance.font.pixelSize.smallie; font.weight: chip.active ? Font.Medium : Font.Normal }
                    function pick() {
                        if (chip.active) return;
                        Config.options.appearance.palette.type = chip.modelData.id;
                        if (root.current) Wallpapers.apply(root.current); // regenerate colours with the new scheme
                    }
                    MouseArea {
                        id: chipMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: chip.pick()
                    }
                    // keyboard, like SettingsSegmented (Tab, Space / Enter)
                    activeFocusOnTab: true
                    Accessible.role: Accessible.RadioButton
                    Accessible.name: chip.modelData.name
                    Accessible.checkable: true
                    Accessible.checked: chip.active
                    Accessible.onPressAction: chip.pick()
                    Keys.onPressed: event => { if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) { chip.pick(); event.accepted = true; } }
                    FocusRing { show: chip.activeFocus }
                }
            }
        }

        GridView {
            id: grid
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.leftMargin: -Appearance.spacing.s // the cells' own margin: the pictures line up with the search row
            Layout.rightMargin: -Appearance.spacing.s
            clip: true
            cellWidth: Math.floor(width / 4)
            // whole rows only, about 3:2 each: no row is cut at the top or the bottom
            readonly property int fitRows: Math.max(1, Math.round(height / Math.max(1, cellWidth * 0.66)))
            cellHeight: Math.max(1, Math.floor(height / fitRows))
            model: Wallpapers.folderModel
            boundsBehavior: Flickable.StopAtBounds
            // GNOME Background / macOS Wallpaper grids: Tab into the grid, arrows move, Enter previews
            // (or opens a folder), Backspace goes up a folder
            activeFocusOnTab: Dashboard.wallPreview === "" // under the preview it takes no keys
            Accessible.role: Accessible.List
            Accessible.name: Translation.tr("Wallpapers")
            keyNavigationEnabled: true
            highlightFollowsCurrentItem: false
            onActiveFocusChanged: if (activeFocus && currentIndex < 0 && count > 0) currentIndex = 0
            // without the highlight the view does not follow the arrow keys by itself
            onCurrentIndexChanged: if (activeFocus && currentIndex >= 0) { gridWheel.stop(); positionViewAtIndex(currentIndex, GridView.Contain); }
            Keys.onPressed: event => {
                if (Dashboard.wallPreview !== "") { // covered
                    event.accepted = [Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space, Qt.Key_Backspace, Qt.Key_Left, Qt.Key_Right, Qt.Key_Up, Qt.Key_Down].includes(event.key);
                    return;
                }
                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) { grid.currentItem?.activate(); event.accepted = true; }
                else if (event.key === Qt.Key_Backspace && Wallpapers.effectiveDirectory !== root.wallRoot) { Wallpapers.navigateUp(); event.accepted = true; }
            }
            // smooth wheel, like Settings' StyledFlickable / end-4 StyledListView (on the view itself,
            // above its content: takes the wheel only, clicks pass through)
            MouseArea {
                parent: grid
                anchors.fill: parent
                z: 5
                acceptedButtons: Qt.NoButton
                property real target: 0
                onWheel: ev => {
                    const max = Math.max(0, grid.contentHeight - grid.height);
                    const step = ScrollUtils.fromTouchpad(ev) ? ev.pixelDelta.y : ev.angleDelta.y / 120 * grid.cellHeight * 0.75;
                    target = Math.max(0, Math.min(max, (gridWheel.running ? target : grid.contentY) - step));
                    gridWheel.to = target;
                    gridWheel.restart();
                }
                NumberAnimation { id: gridWheel; target: grid; property: "contentY"; duration: Appearance.animation.scroll.duration; easing.type: Appearance.animation.scroll.type; easing.bezierCurve: Appearance.animation.scroll.bezierCurve }
            }
            // empty folder / no match (caelestia launcher ContentList "No wallpapers found" / "No results")
            Column {
                parent: grid
                anchors.centerIn: parent
                spacing: Appearance.spacing.s
                opacity: grid.count === 0 ? 1 : 0
                visible: opacity > 0
                Behavior on opacity { Anim { type: Anim.DefaultEffects } }
                MaterialSymbol { anchors.horizontalCenter: parent.horizontalCenter; text: Wallpapers.searchQuery ? "search_off" : "hide_image"; iconSize: 32; color: Appearance.colors.colOnSurfaceVariant }
                StyledText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: Wallpapers.searchQuery ? Translation.tr("No wallpapers match “%1”").arg(Wallpapers.searchQuery) : Translation.tr("No wallpapers in this folder")
                    color: Appearance.colors.colOnSurfaceVariant
                    font.pixelSize: Appearance.font.pixelSize.small
                }
                // GNOME Background "Add picture…" / macOS "Add folder": an empty folder is a dead end
                // without a way to put pictures in it
                SettingsButton {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: !Wallpapers.searchQuery
                    label: Translation.tr("Open folder")
                    onClicked: {
                        const dir = Wallpapers.effectiveDirectory || root.wallRoot;
                        Act.launch(["sh", "-c", 'mkdir -p "$1" && exec xdg-open "$1"', "sh", dir], Translation.tr("Couldn't open %1").arg(dir));
                        Dashboard.hide();
                    }
                }
                SettingsButton {
                    anchors.horizontalCenter: parent.horizontalCenter
                    visible: !!Wallpapers.searchQuery
                    label: Translation.tr("Clear search")
                    onClicked: search.text = ""
                }
            }
            delegate: Item {
                id: cell
                required property int index
                required property string fileName
                required property string filePath
                required property bool fileIsDir
                width: grid.cellWidth
                height: grid.cellHeight
                Accessible.role: cell.fileIsDir ? Accessible.Button : Accessible.ListItem
                Accessible.name: cell.fileName
                Accessible.selected: cell.isCurrent
                Accessible.onPressAction: cell.activate()
                readonly property bool isCurrent: !cell.fileIsDir && FileUtils.trimFileProtocol(cell.filePath) === root.current
                function activate() {
                    if (cell.fileIsDir) { Wallpapers.select(cell.filePath); return; }
                    root.wipeFrom = frame.mapToItem(root, frame.width / 2, frame.height / 2);
                    Dashboard.wallPreview = FileUtils.trimFileProtocol(cell.filePath);
                }
                FocusRing { anchors.margins: Appearance.spacing.s - 2; show: grid.activeFocus && cell.GridView.isCurrentItem; baseRadius: Appearance.rounding.card; z: 10 }
                ClippingRectangle { // rounded thumbnail
                    id: frame
                    anchors.fill: parent
                    anchors.margins: Appearance.spacing.s
                    radius: Appearance.rounding.card
                    color: Appearance.colors.colCard
                    border.width: 1
                    border.color: Appearance.colors.colCardBorder
                    ThumbnailImage {
                        id: thumb
                        anchors.fill: parent
                        cache: false // a picture that was replaced keeps its thumbnail's name
                        visible: !cell.fileIsDir
                        generateThumbnail: false
                        sourcePath: cell.fileIsDir ? "" : cell.filePath
                        sourceSize.width: 256
                        sourceSize.height: 256
                        fillMode: Image.PreserveAspectCrop
                        function look() { thumb.source = ""; thumb.source = Qt.binding(() => thumb.thumbnailPath); }
                        Connections { // made while the page is open
                            target: Wallpapers
                            enabled: !cell.fileIsDir
                            function onThumbnailGenerated(directory) { if (thumb.status === Image.Error && FileUtils.parentDirectory(thumb.sourcePath) === FileUtils.trimFileProtocol(directory)) thumb.look(); }
                            function onThumbnailGeneratedFile(filePath) { if (FileUtils.trimFileProtocol(thumb.sourcePath) === filePath) thumb.look(); }
                        }
                    }
                    ColumnLayout { // folder tile
                        anchors.centerIn: parent
                        visible: cell.fileIsDir
                        spacing: Appearance.spacing.s
                        MaterialSymbol { Layout.alignment: Qt.AlignHCenter; text: "folder"; fill: 1; iconSize: 30; color: Appearance.colors.colPrimary }
                        StyledText { Layout.alignment: Qt.AlignHCenter; Layout.maximumWidth: frame.width - 16; elide: Text.ElideMiddle; text: cell.fileName; color: Appearance.colors.colOnSurface; font.pixelSize: Appearance.font.pixelSize.smallie }
                    }
                    // the current ring is an overlay that fades in (no 3 px inward jump of the image)
                    Rectangle {
                        anchors.fill: parent
                        radius: frame.radius // children of a ClippingRectangle sit in its content item (no radius)
                        color: "transparent"
                        border.width: 3
                        border.color: Appearance.colors.colPrimary
                        opacity: cell.isCurrent ? 1 : 0
                        visible: opacity > 0
                        Behavior on opacity { Anim { type: Anim.FastEffects } }
                    }
                    HoverLayer { 
                        radius: 0
                        hovered: wMouse.containsMouse
                        pressed: wMouse.pressed
                    }
                    MouseArea {
                        id: wMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: cell.activate()
                    }
                }
            }
        }
    }

    // ---- live preview: the wallpaper wipes in as a growing circle from its thumbnail, with the
    // scheme chips still above it; Apply runs switchwall (colours follow), Back returns to the grid
    Item {
        id: preview
        anchors.fill: parent
        // keeps the toolbar + scheme chips usable on top: follows the grid's top, which moves when the folder
        // breadcrumb row shows
        anchors.topMargin: grid.y
        // the picture and the circle's centre stay until the circle has closed; another picture waits for that
        property string path: ""
        property point from
        readonly property bool shown: preview.path !== "" && preview.path === Dashboard.wallPreview
        function follow() {
            if (wipe.r > 0 || preview.path === Dashboard.wallPreview) return;
            preview.from = root.wipeFrom;
            preview.path = Dashboard.wallPreview;
        }
        Component.onCompleted: preview.follow()
        // the keys go to the buttons once they show (takeKeys) and come back to the grid
        onShownChanged: if (!preview.shown && (applyButton.activeFocus || backButton.activeFocus)) grid.forceActiveFocus(Qt.TabFocusReason)
        function takeKeys() { if (preview.shown && grid.activeFocus) applyButton.forceActiveFocus(Qt.TabFocusReason); }
        Connections { target: Dashboard; function onWallPreviewChanged() { preview.follow(); } }
        visible: Dashboard.wallPreview !== "" || wipe.r > 0
        // the wipe waits for the decoded image, so it never sweeps in an empty grey disc
        property real target: preview.shown && previewImg.status === Image.Ready ? Math.hypot(Math.max(preview.from.x, width - preview.from.x), Math.max(preview.from.y - anchors.topMargin, height - preview.from.y + anchors.topMargin)) : 0
        MouseArea { anchors.fill: parent; enabled: Dashboard.wallPreview !== "" } // the grid underneath stays put
        ClippingRectangle {
            id: outer
            anchors.fill: parent
            radius: Appearance.rounding.card
            color: "transparent"
            Image { // the full preview, revealed through the growing circle below
                id: previewImg
                anchors.fill: parent
                visible: false
                autoTransform: true // a photo held upright, as on the desktop
                source: FileUtils.fileUrl(preview.path)
                sourceSize.width: 1280
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: false
            }
            Item { // mask: one circle, the only thing that animates (its radius)
                id: wipeMask
                anchors.fill: parent
                visible: false
                layer.enabled: true
                Rectangle {
                    id: wipe
                    property real r: preview.target
                    onRChanged: { preview.Window.window?.update(); if (r <= 0) Qt.callLater(preview.follow); } // moving a hidden mask alone redraws nothing: the circle stopped after 3 frames
                    Behavior on r { // closes a little faster than it opens
                        id: wipeMotion
                        Anim { type: wipeMotion.targetValue > 0 ? Anim.StandardLarge : Anim.Standard; curve: wipeMotion.targetValue > 0 ? Appearance.animationCurves.emphasizedDecel : Appearance.animationCurves.standard }
                    }
                    x: preview.from.x - r
                    y: preview.from.y - preview.anchors.topMargin - r
                    width: r * 2
                    height: r * 2
                    radius: r
                    color: "black"
                }
            }
            OpacityMask {
                anchors.fill: parent
                visible: wipe.r > 0
                source: previewImg
                maskSource: wipeMask
            }
        }
        Card { // action bar: a card with Settings buttons
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 12 }
            height: 52
            opacity: preview.shown && (previewImg.status === Image.Error || wipe.r > preview.target * 0.6) ? 1 : 0
            visible: opacity > 0
            onVisibleChanged: if (visible) Qt.callLater(preview.takeKeys)
            Behavior on opacity { Anim { type: Anim.DefaultEffects } }
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: Appearance.spacing.l
                anchors.rightMargin: Appearance.spacing.s
                spacing: Appearance.spacing.s
                StyledText {
                    Layout.fillWidth: true
                    elide: Text.ElideMiddle
                    text: preview.path.split("/").pop()
                    color: Appearance.colors.colOnLayer1
                    font.pixelSize: Appearance.font.pixelSize.small
                }
                SettingsButton {
                    id: backButton
                    label: Translation.tr("Back")
                    onClicked: Dashboard.wallPreview = ""
                }
                SettingsButton {
                    id: applyButton
                    label: Translation.tr("Apply")
                    question: true // the Enter that opened the preview is no answer
                    suggested: true
                    onClicked: {
                        Wallpapers.select(Dashboard.wallPreview);
                        Dashboard.wallPreview = "";
                    }
                }
            }
        }
    }
}
