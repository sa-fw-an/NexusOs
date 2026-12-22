pragma ComponentBehavior: Bound
import qs.services
import qs.services.dashboard
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.widgets.surface
import qs.modules.common.functions
import qs.modules.ii.bar.dashboard.menu
import qs.modules.common.widgets.states
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Widgets

// Pins: drop files, folders or .desktop apps here; click opens, hover x removes. ~/.local/share/nexus/pins.json
Item {
    id: root

    DropArea {
        id: drop
        anchors.fill: parent
        keys: ["text/uri-list"]
        onDropped: ev => {
            for (const u of ev.urls) Dashboard.addPin(u);
            ev.acceptProposedAction();
        }
    }

    property var existing: []
    Process { // which starter folders exist (once, while the empty state shows)
        running: Dashboard.pins.length === 0
        command: ["sh", "-c", 'for d in Downloads Documents Pictures Projects; do [ -d "$HOME/$d" ] && echo "$d"; done; true']
        stdout: StdioCollector { onStreamFinished: root.existing = text.split("\n").filter(x => x !== "") }
    }
    // (GNOME Files / macOS Dock): an app pin shows the app's own icon, a file its type icon
    function iconFor(pin) {
        if (pin.kind === "app") {
            const e = DesktopEntries.byId(pin.name) ?? DesktopEntries.heuristicLookup(pin.name);
            return e?.icon ? Quickshell.iconPath(e.icon, true) : "";
        }
        if (pin.kind !== "file") return "";
        const ext = (pin.name.split(".").pop() ?? "").toLowerCase();
        const by = [[/^(png|jpe?g|gif|webp|svg|bmp|avif|heic)$/, "image-x-generic"], [/^pdf$/, "application-pdf"],
            [/^(mp4|mkv|webm|mov|avi)$/, "video-x-generic"], [/^(mp3|flac|ogg|opus|wav|m4a)$/, "audio-x-generic"],
            [/^(zip|tar|gz|xz|zst|7z|rar|bz2)$/, "package-x-generic"], [/^(txt|md|log|conf|ini|json|toml|ya?ml|qml|js|py|sh|lua|c|h|cpp|rs)$/, "text-x-generic"]];
        for (const [re, nm] of by) if (re.test(ext)) return Quickshell.iconPath(nm, true);
        return "";
    }
    // the store keeps 24 pins (Dashboard.addPin slices to 24) and a 25th drop vanished without a word
    readonly property bool full: Dashboard.pins.length >= 24
    Rectangle { // pins full: says so while something is dragged over
        z: 10
        visible: drop.containsDrag && root.full
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Appearance.spacing.l
        width: fullText.implicitWidth + 32; height: 36
        radius: Appearance.rounding.verysmall
        color: Appearance.colors.colErrorContainer
        StyledText { id: fullText; anchors.centerIn: parent; text: Translation.tr("Pins are full (24). Unpin one to add more."); color: Appearance.colors.colOnErrorContainer; font.pixelSize: Appearance.font.pixelSize.smallie }
    }
    Rectangle { // drop hint / empty state
        anchors.fill: parent
        radius: Appearance.rounding.card
        color: drop.containsDrag && !root.full ? ColorUtils.transparentize(Appearance.colors.colPrimary, 0.88) : Dashboard.pins.length === 0 ? Appearance.colors.colCard : "transparent"
        border.width: Dashboard.pins.length === 0 || drop.containsDrag ? 1 : 0
        border.color: drop.containsDrag ? Appearance.colors.colPrimary : Appearance.colors.colCardBorder
        ColumnLayout {
            anchors.centerIn: parent
            visible: Dashboard.pins.length === 0
            spacing: Appearance.spacing.s
            MaterialSymbol { Layout.alignment: Qt.AlignHCenter; text: "keep"; iconSize: 40; color: Appearance.colors.colOnSurfaceVariant }
            StyledText { Layout.alignment: Qt.AlignHCenter; text: Translation.tr("Drop files, folders or apps here"); color: Appearance.colors.colOnSurface; font.pixelSize: Appearance.font.pixelSize.normal }
            StyledText { Layout.alignment: Qt.AlignHCenter; text: Translation.tr("Drag them from Files or the app launcher, or start with"); color: Appearance.colors.colOnSurfaceVariant; font.pixelSize: Appearance.font.pixelSize.smallie }
            Row { // one-click starters
                Layout.alignment: Qt.AlignHCenter
                Layout.topMargin: Appearance.spacing.s
                spacing: Appearance.spacing.s
                Repeater {
                    // the label is translated, the folder name stays the real one on disk
                    // only folders that exist (a missing ~/Projects was pinned and then opened nothing)
                    model: [["Downloads", Translation.tr("Downloads")], ["Documents", Translation.tr("Documents")], ["Pictures", Translation.tr("Pictures")], ["Projects", Translation.tr("Projects")]]
                        .filter(m => root.existing.includes(m[0]))
                    SettingsButton { // one-click starters (Settings buttons)
                        id: starter
                        required property var modelData
                        label: starter.modelData[1]
                        onClicked: Dashboard.addPin(`${Directories.home}/${starter.modelData[0]}`)
                    }
                }
            }
        }
    }

    GridView {
        id: pinsGrid
        anchors.fill: parent
        anchors.margins: Appearance.spacing.xs
        visible: Dashboard.pins.length > 0
        MouseArea { // smooth wheel (see DashWallpapers)
            parent: pinsGrid
            anchors.fill: parent
            z: 5
            acceptedButtons: Qt.NoButton
            property real target: 0
            onWheel: ev => {
                const max = Math.max(0, pinsGrid.contentHeight - pinsGrid.height);
                const step = ev.pixelDelta.y !== 0 ? ev.pixelDelta.y : ev.angleDelta.y / 120 * pinsGrid.cellHeight * 0.75;
                target = Math.max(0, Math.min(max, (pinsWheel.running ? target : pinsGrid.contentY) - step));
                pinsWheel.to = target;
                pinsWheel.restart();
            }
            NumberAnimation { id: pinsWheel; target: pinsGrid; property: "contentY"; duration: Appearance.animation.scroll.duration; easing.type: Appearance.animation.scroll.type; easing.bezierCurve: Appearance.animation.scroll.bezierCurve }
        }
        cellWidth: Math.floor(width / 6)
        cellHeight: 128
        model: Dashboard.pins
        clip: true
        delegate: Item {
            id: tile
            required property var modelData
            required property int index
            function focusTile() { tileRect.forceActiveFocus(); }
            width: GridView.view.cellWidth
            height: GridView.view.cellHeight
            Rectangle {
                id: tileRect
                anchors.fill: parent
                anchors.margins: Appearance.spacing.s
                radius: Appearance.rounding.card
                // the tile kept its hover while the pointer sits on its x; pressed darkens (Settings rows)
                color: tMouse.pressed ? Appearance.colors.colLayer2Active : (tMouse.containsMouse || xMouse.containsMouse) ? Appearance.colors.colLayer2Hover : Appearance.colors.colCard
                // (GNOME Files / macOS Finder sidebar): pins are keyboard-reachable: Tab, arrows in the grid,
                // Enter opens, Delete unpins, the menu key opens the menu
                function openMenuAt(x, y) {
                    const pin = tile.modelData;
                    const p = tileRect.mapToItem(root, x, y);
                    const entries = [{ icon: "open_in_new", label: Translation.tr("Open"), act: () => Dashboard.openPin(pin) }];
                    if (pin.kind !== "app")
                        entries.push({ icon: "folder_open", label: Translation.tr("Reveal in Files"), act: () => { Quickshell.execDetached(["nautilus", "--select", pin.path]); Dashboard.hide(); } });
                    entries.push({ icon: "content_copy", label: Translation.tr("Copy path"), act: () => Quickshell.clipboardText = pin.path });
                    entries.push({ icon: "keep_off", label: Translation.tr("Unpin"), danger: true, act: () => Dashboard.removePin(pin.path) });
                    ctxMenu.open(entries, p.x, p.y);
                }
                activeFocusOnTab: true
                Accessible.role: Accessible.Button
                Accessible.name: tile.modelData.name
                Keys.onPressed: event => {
                    const g = pinsGrid, i = tile.index, cols = Math.max(1, Math.floor(g.width / g.cellWidth));
                    let to = -1;
                    if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) Dashboard.openPin(tile.modelData);
                    else if (event.key === Qt.Key_Delete) Dashboard.removePin(tile.modelData.path);
                    else if (event.key === Qt.Key_Menu) tileRect.openMenuAt(tileRect.width / 2, tileRect.height / 2);
                    else if (event.key === Qt.Key_Right) to = i + 1;
                    else if (event.key === Qt.Key_Left) to = i - 1;
                    else if (event.key === Qt.Key_Down) to = i + cols;
                    else if (event.key === Qt.Key_Up) to = i - cols;
                    else return;
                    event.accepted = true;
                    if (to >= 0 && to < g.count) { g.positionViewAtIndex(to, GridView.Contain); g.itemAtIndex(to)?.focusTile(); }
                }
                FocusRing { show: tileRect.activeFocus; z: 20 }
                border.width: 1
                border.color: Appearance.colors.colCardBorder
                ColumnLayout {
                    anchors.centerIn: parent
                    width: parent.width - 16
                    spacing: Appearance.spacing.s
                    Item {
                        id: pinIcon
                        readonly property string src: root.iconFor(tile.modelData)
                        Layout.alignment: Qt.AlignHCenter
                        implicitWidth: 52; implicitHeight: 52
                        IconImage {
                            id: realIcon
                            anchors.centerIn: parent
                            implicitSize: 44
                            source: pinIcon.src
                            asynchronous: true
                            visible: pinIcon.src !== "" && status === Image.Ready
                        }
                        MaterialShape {
                            visible: !realIcon.visible
                            anchors.fill: parent
                            implicitSize: 52
                            shape: tile.modelData.kind === "folder" ? MaterialShape.Shape.Cookie9Sided : tile.modelData.kind === "app" ? MaterialShape.Shape.Cookie12Sided : MaterialShape.Shape.Pentagon
                            color: tile.modelData.kind === "folder" ? Appearance.colors.colPrimaryContainer : tile.modelData.kind === "app" ? Appearance.colors.colTertiaryContainer : Appearance.colors.colSecondaryContainer
                        }
                        MaterialSymbol {
                            visible: !realIcon.visible
                            anchors.centerIn: parent
                            text: tile.modelData.kind === "folder" ? "folder" : tile.modelData.kind === "app" ? "apps" : "description"
                            fill: 1; iconSize: 24
                            color: tile.modelData.kind === "folder" ? Appearance.colors.colOnPrimaryContainer : tile.modelData.kind === "app" ? Appearance.colors.colOnTertiaryContainer : Appearance.colors.colOnSecondaryContainer
                        }
                    }
                    StyledText {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideMiddle
                        text: tile.modelData.name
                        color: Appearance.colors.colOnSurface
                        font.pixelSize: Appearance.font.pixelSize.smallie
                    }
                }
                MouseArea {
                    id: tMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: ev => {
                        if (ev.button !== Qt.RightButton) { Dashboard.openPin(tile.modelData); return; }
                        // (GNOME Files bookmarks): Open, Reveal in Files, Copy path, Unpin
                        tileRect.openMenuAt(ev.x, ev.y);
                    }
                }
                Rectangle {
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: Appearance.spacing.s
                    width: 24; height: 24; radius: height / 2
                    visible: tMouse.containsMouse || xMouse.containsMouse
                    color: xMouse.containsMouse ? Appearance.colors.colErrorContainer : Appearance.colors.colLayer1Hover
                    MaterialSymbol { anchors.centerIn: parent; text: "close"; iconSize: 14; color: Appearance.colors.colOnSurface }
                    MouseArea { id: xMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Dashboard.removePin(tile.modelData.path) }
                    PopupToolTip { extraVisibleCondition: xMouse.containsMouse; text: Translation.tr("Unpin") }
                }
            }
        }
    }
    DashContextMenu { id: ctxMenu }
}
