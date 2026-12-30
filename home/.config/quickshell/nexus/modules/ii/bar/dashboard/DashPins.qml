pragma ComponentBehavior: Bound
import qs.services
import qs.services.dashboard
import qs.services.dashboard.recents
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.ii.bar.dashboard
import qs.modules.ii.bar.dashboard.menu
import qs.modules.ii.bar.dashboard.pinned
import qs.modules.ii.bar.dashboard.rows
import qs.modules.common.widgets.states
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import qs.modules.common.act
import qs.modules.common.themeicons

// Pins: files, folders and apps kept at hand, over recent files and places to pin from. Drop also pins; click opens,
// hover x removes. ~/.local/share/nexus/pins.json
Item {
    id: root

    DropArea {
        id: drop
        anchors.fill: parent
        keys: ["text/uri-list"]
        onDropped: ev => {
            let left = 0;
            for (const u of ev.urls) if (!Dashboard.addPin(u)) left++;
            if (left > 0) root.sayFull(left);
            ev.acceptProposedAction();
        }
    }

    Component.onCompleted: Recents.refresh()
    Connections { // read again each time the tab comes up
        target: Dashboard
        function onOpenChanged() { if (Dashboard.open && Dashboard.tab === "pins") Recents.refresh(); }
        function onTabChanged() { if (Dashboard.open && Dashboard.tab === "pins") Recents.refresh(); }
    }
    function pin(path, kind) { if (!Dashboard.addPin(FileUtils.fileUrl(path), kind)) root.sayFull(1); }
    property int leftOut: 0 // how many of the last drop found no room
    function sayFull(n) { root.leftOut = n; fullNote.restart(); }
    Timer { id: fullNote; interval: 4000; onTriggered: root.leftOut = 0 }
    // GNOME Files / macOS Dock: an app pin shows the app's own icon, a file its type icon
    function iconFor(pin) {
        if (pin.kind === "app") {
            const e = DesktopEntries.byId(pin.name) ?? DesktopEntries.heuristicLookup(pin.name);
            return e?.icon ? ThemeIcons.path(e.icon, true) : "";
        }
        if (pin.kind !== "file") return "";
        const ext = (pin.name.split(".").pop() ?? "").toLowerCase();
        const by = [[/^(png|jpe?g|gif|webp|svg|bmp|avif|heic)$/, "image-x-generic"], [/^pdf$/, "application-pdf"],
            [/^(mp4|mkv|webm|mov|avi)$/, "video-x-generic"], [/^(mp3|flac|ogg|opus|wav|m4a)$/, "audio-x-generic"],
            [/^(zip|tar|gz|xz|zst|7z|rar|bz2)$/, "package-x-generic"], [/^(txt|md|log|conf|ini|json|toml|ya?ml|qml|js|py|sh|lua|c|h|cpp|rs)$/, "text-x-generic"]];
        for (const [re, nm] of by) if (re.test(ext)) return ThemeIcons.path(nm, true);
        return "";
    }
    readonly property bool full: Dashboard.pins.length >= Dashboard.maxPins
    Rectangle { // pins full: says so when one more is added
        z: 10
        visible: root.full && (drop.containsDrag || fullNote.running)
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Appearance.spacing.l
        width: fullText.implicitWidth + 32; height: Appearance.room(36)
        radius: Appearance.rounding.verysmall
        color: Appearance.colors.colErrorContainer
        StyledText { id: fullText; anchors.centerIn: parent; text: root.leftOut > 1 ? Translation.tr("Pins are full (24). %1 were not added. Unpin some to add more.").arg(root.leftOut) : Translation.tr("Pins are full (24). Unpin one to add more."); color: Appearance.colors.colOnErrorContainer; font.pixelSize: Appearance.font.pixelSize.smallie }
    }
    readonly property int cols: 6
    readonly property int cellH: Appearance.room(116)
    ColumnLayout {
        anchors.fill: parent
        spacing: Appearance.spacing.m
        DashCard { // as high as its rows, two at most; more scroll
            id: pinsCard
            Layout.fillWidth: true
            Layout.preferredHeight: pinsCard.contentTop + pinsCard.pad + (Dashboard.pins.length === 0 ? Math.max(40, noPins.implicitHeight) : root.cellH * Math.min(2, Math.ceil(Dashboard.pins.length / root.cols)))
            title: Dashboard.pins.length > 0 ? Translation.tr("Pinned · %1").arg(Dashboard.pins.length) : Translation.tr("Pinned")
            pad: 8
            titleX: 16
            color: drop.containsDrag && !root.full ? ColorUtils.mix(Appearance.colors.colCard, Appearance.colors.colPrimary, 0.88) : Appearance.colors.colCard
            border.color: drop.containsDrag ? Appearance.colors.colPrimary : Appearance.colors.colCardBorder
            EmptyHint {
                id: noPins
                x: 8
                width: parent.width - 16
                visible: Dashboard.pins.length === 0
                text: Translation.tr("Keep what you use most up here: press the pin beside a file or folder below, or drop files, folders or apps anywhere on this page.")
            }
            GridView {
                id: pinsGrid
                anchors.fill: parent
                    visible: Dashboard.pins.length > 0
                MouseArea { // smooth wheel (see DashWallpapers)
                    parent: pinsGrid
                    anchors.fill: parent
                    z: 5
                    acceptedButtons: Qt.NoButton
                    property real target: 0
                    onWheel: ev => {
                        const max = Math.max(0, pinsGrid.contentHeight - pinsGrid.height);
                        const step = ScrollUtils.fromTouchpad(ev) ? ev.pixelDelta.y : ev.angleDelta.y / 120 * pinsGrid.cellHeight * 0.75;
                        target = Math.max(0, Math.min(max, (pinsWheel.running ? target : pinsGrid.contentY) - step));
                        pinsWheel.to = target;
                        pinsWheel.restart();
                    }
                    NumberAnimation { id: pinsWheel; target: pinsGrid; property: "contentY"; duration: Appearance.animation.scroll.duration; easing.type: Appearance.animation.scroll.type; easing.bezierCurve: Appearance.animation.scroll.bezierCurve }
                }
                cellWidth: Math.floor(width / 6)
                cellHeight: root.cellH
                // rows by what they say: a list of new objects jumped to its top and lost the keys after every change
                model: ScriptModel { values: Dashboard.pins.map(p => JSON.stringify(p)) }
                clip: true
                delegate: Item {
                    id: tile
                    required property string modelData
                    required property int index
                    readonly property var pin: JSON.parse(tile.modelData)
                    function focusTile() { tileRect.forceActiveFocus(Qt.TabFocusReason); }
                    width: GridView.view.cellWidth
                    height: GridView.view.cellHeight
                    Rectangle {
                        id: tileRect
                        anchors.fill: parent
                        anchors.margins: Appearance.spacing.s
                        radius: Appearance.rounding.card
                        // the tile kept its hover while the pointer sits on its x; pressed darkens (Settings rows)
                        color: tMouse.containsPress ? ColorUtils.over(Appearance.colors.colCard, Appearance.colors.colLayer2Active) : (tMouse.containsMouse || xMouse.containsMouse) ? ColorUtils.over(Appearance.colors.colCard, Appearance.colors.colLayer2Hover) : Appearance.colors.colCard
                        // GNOME Files / macOS Finder sidebar: pins are keyboard-reachable: Tab, arrows in the grid,
                        // Enter opens, Delete unpins, the menu key opens the menu
                        function openMenuAt(x, y) {
                            const pin = tile.pin;
                            const p = tileRect.mapToItem(root, x, y);
                            const entries = [{ icon: "open_in_new", label: Translation.tr("Open"), act: () => Dashboard.openPin(pin) }];
                            if (pin.kind !== "app")
                                entries.push({ icon: "folder_open", label: Translation.tr("Reveal in Files"), act: () => { Act.launch(["nautilus", "--select", pin.path], Translation.tr("Couldn't show the file")); Dashboard.hide(); } });
                            entries.push({ icon: "content_copy", label: Translation.tr("Copy path"), act: () => Quickshell.clipboardText = pin.path });
                            entries.push({ icon: "keep_off", label: Translation.tr("Unpin"), danger: true, act: () => Dashboard.removePin(pin.path) });
                            ctxMenu.open(entries, p.x, p.y);
                        }
                        activeFocusOnTab: true
                        Accessible.role: Accessible.Button
                        Accessible.name: tile.pin.name
                        Accessible.onPressAction: Dashboard.openPin(tile.pin)
                        onActiveFocusChanged: if (activeFocus) { pinsWheel.stop(); pinsGrid.positionViewAtIndex(tile.index, GridView.Contain); }
                        Keys.onPressed: event => {
                            const g = pinsGrid, i = tile.index, cols = Math.max(1, Math.floor(g.width / g.cellWidth));
                            let to = -1;
                            if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) Dashboard.openPin(tile.pin);
                            else if (event.key === Qt.Key_Delete) {
                                const next = g.itemAtIndex(i + 1) ?? g.itemAtIndex(i - 1);
                                Dashboard.removePin(tile.pin.path);
                                next?.focusTile();
                            }
                            else if (event.key === Qt.Key_Menu) tileRect.openMenuAt(tileRect.width / 2, tileRect.height / 2);
                            else if (event.key === Qt.Key_Right) to = Translation.rightToLeft ? i - 1 : i + 1;
                            else if (event.key === Qt.Key_Left) to = Translation.rightToLeft ? i + 1 : i - 1;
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
                                readonly property string src: root.iconFor(tile.pin)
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
                                    shape: tile.pin.kind === "folder" ? MaterialShape.Shape.Cookie9Sided : tile.pin.kind === "app" ? MaterialShape.Shape.Cookie12Sided : MaterialShape.Shape.Pentagon
                                    color: tile.pin.kind === "folder" ? Appearance.colors.colPrimaryContainer : tile.pin.kind === "app" ? Appearance.colors.colTertiaryContainer : Appearance.colors.colSecondaryContainer
                                }
                                MaterialSymbol {
                                    visible: !realIcon.visible
                                    anchors.centerIn: parent
                                    text: tile.pin.kind === "folder" ? "folder" : tile.pin.kind === "app" ? "apps" : "description"
                                    fill: 1; iconSize: 24
                                    color: tile.pin.kind === "folder" ? Appearance.colors.colOnPrimaryContainer : tile.pin.kind === "app" ? Appearance.colors.colOnTertiaryContainer : Appearance.colors.colOnSecondaryContainer
                                }
                            }
                            StyledText {
                                Layout.fillWidth: true
                                horizontalAlignment: Text.AlignHCenter
                                elide: Text.ElideMiddle
                                text: tile.pin.name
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
                                if (ev.button !== Qt.RightButton) { Dashboard.openPin(tile.pin); return; }
                                // GNOME Files bookmarks: Open, Reveal in Files, Copy path, Unpin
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
                            MouseArea { id: xMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Dashboard.removePin(tile.pin.path) }
                            PopupToolTip { extraVisibleCondition: xMouse.containsMouse; text: Translation.tr("Unpin") }
                        }
                    }
                }
            }
        }
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: Appearance.spacing.m
            RecentFiles {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: 3
                iconFor: p => root.iconFor(p)
                onPinned: (path, kind) => root.pin(path, kind)
            }
            PlacesCard {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredWidth: 2
                onPinned: (path, kind) => root.pin(path, kind)
            }
        }
    }
    DashContextMenu { id: ctxMenu }
}
