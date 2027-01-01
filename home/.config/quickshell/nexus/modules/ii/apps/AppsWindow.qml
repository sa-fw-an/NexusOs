pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import qs.services
import qs.modules.common
import qs.modules.common.request
import qs.modules.common.widgets
import qs.modules.common.widgets.states
import qs.modules.common.widgets.surface
import qs.modules.settings.components as Settings

// The programs of the system with pictures and descriptions. scripts/open/catalog.py answers each question and ends, so only
// the rows on show are kept here; nexus-open installs (the same way as for a file without a program).
FloatingWindow {
    id: root
    property string first: ""
    signal gone()

    readonly property list<string> catalog: ["python3", "-I", Quickshell.shellPath("scripts/open/catalog.py")]
    readonly property string lang: Config.options.language.ui === "auto" ? "" : Config.options.language.ui
    readonly property var groups: [
        { id: "start", icon: "star", name: Translation.tr("To start with") }, { id: "web", icon: "public", name: Translation.tr("Internet") },
        { id: "office", icon: "description", name: Translation.tr("Office") }, { id: "pictures", icon: "palette", name: Translation.tr("Pictures") },
        { id: "media", icon: "music_note", name: Translation.tr("Music and video") }, { id: "games", icon: "sports_esports", name: Translation.tr("Games") },
        { id: "learn", icon: "school", name: Translation.tr("Learning") }, { id: "code", icon: "code", name: Translation.tr("Programming") },
        { id: "tools", icon: "build", name: Translation.tr("Tools") }
    ]
    property string group: "start"
    readonly property string words: search.text.trim()
    property var rows: []
    property var more: []      // packages with that name, without a picture
    property string moreFor: "" // the words they were found with
    property bool missing: false
    property string chosen: "" // the id on show; "" = the list

    title: Translation.tr("Install apps")
    readonly property var mon: Hyprland.focusedMonitor
    implicitWidth: Math.round(Math.min(1000, (root.mon ? root.mon.width / (root.mon.scale || 1) : 1920) * 0.8))
    implicitHeight: Math.round(Math.min(700, (root.mon ? root.mon.height / (root.mon.scale || 1) : 1080) * 0.85))
    minimumSize: Qt.size(Math.min(560, root.implicitWidth), Math.min(440, root.implicitHeight))
    color: Appearance.m3colors.m3background
    onVisibleChanged: if (!root.visible) root.gone()

    Binding { target: root.contentItem; property: "LayoutMirroring.enabled"; value: Translation.rightToLeft }
    Binding { target: root.contentItem; property: "LayoutMirroring.childrenInherit"; value: true }

    function raise(words: string): void {
        if (words) search.text = words;
        Hyprland.dispatch(`hl.dsp.focus({ window = "title:^(${root.title.replace(/[^A-Za-z0-9 ]/g, ".")})$" })`);
        Hyprland.dispatch("hl.dsp.window.bring_to_top()");
    }
    function look(): void {
        root.chosen = "";
        rest.cancel();
        list.ask(root.catalog.concat(root.words ? ["find", root.words, root.lang] : ["list", root.group, root.lang]));
    }
    function back(): void {
        root.chosen = "";
        grid.forceActiveFocus();
        list.ask(list.command); // something may be installed now; the rows stay until the answer is there
    }

    Component.onCompleted: {
        search.text = root.first;
        search.forceActiveFocus();
        if (!root.words) root.look();
    }
    Timer { id: typing; interval: 180; onTriggered: root.look() }
    Request {
        id: list
        onAnswered: text => {
            let got = { rows: [] };
            try { got = JSON.parse(text); } catch (e) { console.warn("[Apps] no list"); }
            const same = JSON.stringify(got.rows) === JSON.stringify(root.rows);
            root.missing = got.missing ?? false;
            if (!same) root.rows = got.rows;
            if (root.moreFor !== root.words) root.more = []; // those of the words before
            if (root.words) rest.ask(root.catalog.concat(["packages", root.words]));
        }
    }
    Request {
        id: rest
        onAnswered: text => {
            let got = [];
            try { got = JSON.parse(text); } catch (e) {}
            root.moreFor = rest.command[rest.command.length - 1];
            const seen = new Set(root.rows.map(r => r.package));
            root.more = got.filter(r => !seen.has(r.package));
        }
    }

    Item {
        anchors.fill: parent
        Keys.onEscapePressed: root.chosen ? root.back() : root.visible = false
        Keys.onPressed: event => {
            if (event.key === Qt.Key_F && event.modifiers & Qt.ControlModifier) { root.chosen = ""; search.forceActiveFocus(); event.accepted = true; }
        }

        RowLayout {
            anchors { fill: parent; margins: Appearance.spacing.l }
            spacing: Appearance.spacing.l

            ListView { // the groups
                id: nav
                Layout.preferredWidth: 190
                Layout.fillHeight: true
                visible: root.width > 760
                activeFocusOnTab: true
                keyNavigationEnabled: true
                boundsBehavior: Flickable.StopAtBounds
                spacing: Appearance.spacing.xxs
                model: root.groups
                currentIndex: 0
                Keys.onPressed: event => {
                    if (event.key !== Qt.Key_Space && event.key !== Qt.Key_Return && event.key !== Qt.Key_Enter) return;
                    currentItem?.press();
                    event.accepted = true;
                }
                delegate: Rectangle {
                    id: tab
                    required property var modelData
                    required property int index
                    readonly property bool current: !root.words && root.group === tab.modelData.id
                    function press() { mouse.press(); }
                    width: nav.width
                    height: 40
                    radius: Appearance.rounding.verysmall
                    color: tab.current ? Appearance.colors.colCurrent : "transparent"
                    HoverLayer { hovered: mouse.containsMouse && !tab.current; pressed: mouse.pressed }
                    RowLayout {
                        anchors { fill: parent; leftMargin: Appearance.spacing.m; rightMargin: Appearance.spacing.m }
                        spacing: Appearance.spacing.m
                        MaterialSymbol { text: tab.modelData.icon; iconSize: 20; fill: tab.current ? 1 : 0; color: tab.current ? Appearance.colors.colOnCurrent : Appearance.colors.colSubtext }
                        StyledText {
                            Layout.fillWidth: true
                            text: tab.modelData.name
                            elide: Text.ElideRight
                            font.pixelSize: Appearance.font.pixelSize.small
                            font.weight: tab.current ? Font.Medium : Font.Normal
                            color: tab.current ? Appearance.colors.colOnCurrent : Appearance.colors.colOnLayer0
                        }
                    }
                    Settings.KeyMouseArea {
                        id: mouse
                        anchors.fill: parent
                        stop: false
                        label: tab.modelData.name
                        ring: nav.activeFocus && tab.ListView.isCurrentItem
                        onClicked: {
                            nav.currentIndex = tab.index;
                            root.group = tab.modelData.id;
                            if (root.words) search.text = ""; // looks again by itself
                            else root.look();
                        }
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: Appearance.spacing.m

                SearchField {
                    id: search
                    Layout.fillWidth: true
                    visible: !root.chosen
                    placeholderText: Translation.tr("Search apps")
                    onTextChanged: typing.restart()
                    onAccepted: if (!typing.running && !list.busy) grid.currentItem?.press() // not one of the list before
                    Keys.onDownPressed: grid.forceActiveFocus()
                }

                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    GridView {
                        id: grid
                        anchors.fill: parent
                        visible: !root.chosen
                        clip: true
                        readonly property int columns: Math.max(1, Math.floor(width / 320))
                        cellWidth: Math.floor(width / columns)
                        cellHeight: 76
                        boundsBehavior: Flickable.StopAtBounds
                        reuseItems: true
                        activeFocusOnTab: true
                        keyNavigationEnabled: true
                        model: root.rows.concat(root.more)
                        onModelChanged: currentIndex = count ? Math.max(0, currentIndex) : -1
                        highlightMoveDuration: 0
                        Keys.onPressed: event => {
                            if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) currentItem?.press();
                            else if (event.key === Qt.Key_Up && currentIndex < columns) search.forceActiveFocus();
                            else if (event.key === Qt.Key_Home) currentIndex = 0;
                            else if (event.key === Qt.Key_End) currentIndex = count - 1;
                            else if (event.key === Qt.Key_PageDown) currentIndex = Math.min(count - 1, currentIndex + columns * Math.floor(height / cellHeight));
                            else if (event.key === Qt.Key_PageUp) currentIndex = Math.max(0, currentIndex - columns * Math.floor(height / cellHeight));
                            else return;
                            event.accepted = true;
                        }
                        delegate: Item {
                            id: cell
                            required property var modelData
                            required property int index
                            function press() { hit.press(); }
                            width: grid.cellWidth
                            height: grid.cellHeight
                            Rectangle {
                                anchors { fill: parent; margins: Appearance.spacing.xxs }
                                radius: Appearance.rounding.card
                                color: Appearance.colors.colLayer1
                                border.width: 1
                                border.color: Appearance.colors.colHairline
                                HoverLayer { hovered: hit.containsMouse; pressed: hit.pressed }
                                RowLayout {
                                    anchors { fill: parent; leftMargin: Appearance.spacing.m; rightMargin: Appearance.spacing.m }
                                    spacing: Appearance.spacing.m
                                    AppPicture { side: 44; file: cell.modelData.icon }
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 0
                                        StyledText {
                                            Layout.fillWidth: true
                                            text: cell.modelData.name
                                            textFormat: Text.PlainText
                                            elide: Text.ElideRight
                                            font.pixelSize: Appearance.font.pixelSize.small
                                            font.weight: Font.Medium
                                            color: Appearance.colors.colOnLayer1
                                        }
                                        StyledText {
                                            Layout.fillWidth: true
                                            text: cell.modelData.text || Translation.tr("Package of the system")
                                            textFormat: Text.PlainText
                                            wrapMode: Text.Wrap
                                            maximumLineCount: 2
                                            elide: Text.ElideRight
                                            font.pixelSize: Appearance.font.pixelSize.smallie
                                            color: Appearance.colors.colSubtext
                                        }
                                    }
                                    MaterialSymbol { visible: cell.modelData.installed; text: "check_circle"; fill: 1; iconSize: 18; color: Appearance.colors.colPrimary }
                                }
                                Settings.KeyMouseArea {
                                    id: hit
                                    anchors.fill: parent
                                    stop: false
                                    label: cell.modelData.installed ? Translation.tr("%1, installed").arg(cell.modelData.name) : cell.modelData.name
                                    ring: grid.activeFocus && cell.GridView.isCurrentItem
                                    onClicked: {
                                        grid.currentIndex = cell.index;
                                        root.chosen = cell.modelData.id;
                                    }
                                }
                            }
                        }
                    }

                    PagePlaceholder { // an empty list says why
                        shown: !root.chosen && grid.count === 0 && !list.busy && !rest.busy && !typing.running
                        icon: root.missing ? "image_not_supported" : "search_off"
                        shape: MaterialShape.Shape.Cookie9Sided
                        title: root.missing && !root.words ? Translation.tr("The list of apps is not here yet") : Translation.tr("No apps match “%1”").arg(root.words)
                        description: root.missing ? Translation.tr("The pictures and descriptions come from packages that are missing here; the installer of NexusOS brings them. You can already search for a program by its name.") : Translation.tr("Try another word, or what the program should do.")
                        descriptionHorizontalAlignment: Text.AlignHCenter
                    }
                    MaterialLoadingIndicator {
                        anchors.centerIn: parent
                        visible: !root.chosen && grid.count === 0 && list.busy
                    }

                    Loader {
                        anchors.fill: parent
                        active: root.chosen !== ""
                        sourceComponent: AppDetails {
                            app: root.chosen
                            row: root.rows.concat(root.more).find(r => r.id === root.chosen) ?? null
                            catalog: root.catalog
                            lang: root.lang
                            onBack: root.back()
                        }
                    }
                }
            }
        }
    }
}
