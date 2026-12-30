pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.widgets.surface
import "guide.js" as Book

// The open book: a search field on top, the chapters at the left, the text at the right.
Item {
    id: root
    property string text: ""       // GUIDE.md
    property var binds: null       // the shortcuts in force (`hyprctl binds -j`), null when they could not be read
    property bool missing: false   // there is no GUIDE.md
    signal closeRequested()
    signal tried(string action)

    readonly property var chapters: Book.parse(root.text)
    readonly property var ring: Book.keyring(root.chapters, root.binds)
    readonly property bool searching: search.text.trim() !== ""
    readonly property var places: root.searching ? Book.places(root.chapters, root.ring) : []
    readonly property var hits: root.searching ? Book.search(root.places, search.text).slice(0, 60) : []
    readonly property bool narrow: root.width < Appearance.room(760)
    property int chapter: 0
    property int hit: 0
    property var mark: ({ topic: -1, block: -1, row: -1 })
    readonly property var now: root.chapters[Math.min(root.chapter, root.chapters.length - 1)] ?? null
    onHitsChanged: { root.hit = 0; results.positionViewAtBeginning(); }

    function start() { search.forceActiveFocus(); }
    function reset() { search.text = ""; root.show(0); }
    function show(i: int) {
        if (i < 0 || i >= root.chapters.length) return;
        search.text = "";
        root.mark = { topic: -1, block: -1, row: -1 };
        root.chapter = i;
        flick.jump(0);
        list.positionViewAtIndex(i, ListView.Contain);
    }
    function go(place: var) {
        root.show(place.chapter);
        root.mark = { topic: place.topic, block: place.block ?? -1, row: place.row ?? -1 };
        settle.restart(); // the rows of the new chapter get their places first
    }
    function page(name: string): bool {
        const p = Book.find(root.chapters, name);
        if (!p) return false;
        root.go(p);
        return true;
    }
    function step(by: int) {
        if (root.searching) {
            root.hit = Math.max(0, Math.min(root.hits.length - 1, root.hit + by));
            results.positionViewAtIndex(root.hit, ListView.Contain);
        } else flick.by(by * 56);
    }
    Timer {
        id: settle
        interval: 40
        onTriggered: {
            const card = topics.itemAt(root.mark.topic);
            if (!card) return;
            const target = card.rowAt(root.mark.block, root.mark.row) ?? card;
            const y = target.mapToItem(page, 0, 0).y;
            flick.jump(target === card ? y - Appearance.spacing.s : y - flick.height / 3);
        }
    }

    Keys.onPressed: event => {
        const k = event.key, ctrl = event.modifiers & Qt.ControlModifier;
        if (k === Qt.Key_Escape) root.closeRequested();
        else if (ctrl && (k === Qt.Key_PageDown || k === Qt.Key_Tab)) root.show((root.chapter + 1) % root.chapters.length);
        else if (ctrl && (k === Qt.Key_PageUp || k === Qt.Key_Backtab)) root.show((root.chapter + root.chapters.length - 1) % root.chapters.length);
        else if (ctrl && k === Qt.Key_F) { search.forceActiveFocus(); search.selectAll(); }
        else if (k === Qt.Key_Down) root.step(1);
        else if (k === Qt.Key_Up) root.step(-1);
        else if (k === Qt.Key_PageDown) { if (root.searching) root.step(6); else flick.by(flick.height - 56); }
        else if (k === Qt.Key_PageUp) { if (root.searching) root.step(-6); else flick.by(56 - flick.height); }
        else if (ctrl && k === Qt.Key_Home) flick.by(-flick.contentHeight);
        else if (ctrl && k === Qt.Key_End) flick.by(flick.contentHeight);
        else return;
        event.accepted = true;
    }

    SurfaceHeader {
        id: header
        x: Appearance.spacing.xl
        y: Appearance.spacing.l
        width: parent.width - 2 * x
        leftPadding: 0
        rightPadding: 0
        icon: "menu_book"
        title: Translation.tr("Guide book")
        SearchField {
            id: search
            Layout.preferredWidth: Math.min(Appearance.room(320), root.width * 0.42)
            placeholderText: Translation.tr("Search the guide")
            focus: true
            Keys.onReturnPressed: if (root.hits[root.hit]) root.go(root.hits[root.hit])
            Keys.onEnterPressed: if (root.hits[root.hit]) root.go(root.hits[root.hit])
            KeyNavigation.tab: root.searching ? null : list
        }
        HeaderIconButton {
            icon: "close"
            tooltip: Translation.tr("Close")
            danger: true
            onClicked: root.closeRequested()
        }
    }

    ListView {
        id: list
        x: Appearance.spacing.m
        y: header.y + header.height + Appearance.spacing.m
        width: root.narrow ? Appearance.sizes.controlHeight + Appearance.spacing.s : Appearance.room(224)
        height: parent.height - y - Appearance.spacing.m
        clip: true
        model: root.chapters
        spacing: Appearance.spacing.xxs
        boundsBehavior: Flickable.StopAtBounds
        activeFocusOnTab: true
        Accessible.role: Accessible.List
        Accessible.name: Translation.tr("Chapters")
        Keys.onPressed: event => {
            if (event.key === Qt.Key_Down) root.show(Math.min(root.chapters.length - 1, root.chapter + 1));
            else if (event.key === Qt.Key_Up) root.show(Math.max(0, root.chapter - 1));
            else if (event.key === Qt.Key_Home) root.show(0);
            else if (event.key === Qt.Key_End) root.show(root.chapters.length - 1);
            else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) list.nextItemInFocusChain(true)?.forceActiveFocus(Qt.TabFocusReason);
            else { event.accepted = false; return; }
            event.accepted = true;
        }
        delegate: GuideChapter {
            width: list.width
            narrow: root.narrow
            current: !root.searching && root.chapter === index
            focused: list.activeFocus && root.chapter === index
            onChosen: root.show(index)
        }
    }

    readonly property real textX: list.x + list.width + Appearance.spacing.l

    StyledFlickable {
        id: flick
        visible: !root.searching && !root.missing
        x: root.textX
        y: list.y
        width: root.width - x - Appearance.spacing.m
        height: list.height
        clip: true
        contentWidth: width
        contentHeight: page.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        function clamp(v: real): real { return Math.max(0, Math.min(Math.max(0, flick.contentHeight - flick.height), v)); }
        function by(d: real) { flick.contentY = flick.clamp((flick.scrollTargetY || flick.contentY) + d); flick.scrollTargetY = flick.clamp(flick.scrollTargetY + d); }
        function jump(v: real) { flick.atOnce = true; flick.contentY = flick.clamp(v); flick.atOnce = false; }

        Column {
            id: page
            width: flick.width - Appearance.spacing.l
            spacing: Appearance.spacing.m
            bottomPadding: Appearance.spacing.s
            Row {
                spacing: Appearance.spacing.m
                visible: root.now !== null
                MaterialCookie {
                    sides: 9
                    implicitSize: 40
                    anchors.verticalCenter: parent.verticalCenter
                    color: Appearance.colors.colSecondaryContainer
                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: root.now?.icon ?? ""
                        iconSize: 22
                        color: Appearance.colors.colOnSecondaryContainer
                    }
                }
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    width: page.width - 40 - parent.spacing
                    text: root.now?.title ?? ""
                    wrapMode: Text.Wrap
                    font.family: Appearance.font.family.title
                    font.pixelSize: Appearance.font.pixelSize.huge
                    font.weight: Font.Medium
                    color: Appearance.colors.colOnLayer0
                }
            }
            Repeater {
                id: topics
                model: root.now?.topics ?? []
                delegate: GuideTopic {
                    width: page.width
                    ring: root.ring
                    marked: root.mark.topic === index && root.mark.row < 0
                    markedBlock: root.mark.topic === index ? root.mark : ({ block: -1, row: -1 })
                    onTried: action => root.tried(action)
                    onReached: item => {
                        const y = item.mapToItem(page, 0, 0).y;
                        if (y < flick.contentY || y + item.height > flick.contentY + flick.height) flick.jump(y - flick.height / 2);
                    }
                }
            }
        }
    }

    ListView {
        id: results
        visible: root.searching && root.hits.length > 0
        x: root.textX
        y: list.y
        width: root.width - x - Appearance.spacing.m
        height: list.height
        clip: true
        model: root.hits
        spacing: Appearance.spacing.xxs
        boundsBehavior: Flickable.StopAtBounds
        Accessible.role: Accessible.List
        Accessible.name: Translation.tr("Results")
        delegate: GuideHit {
            width: results.width
            query: search.text
            current: root.hit === index
            onPointed: root.hit = index
            onChosen: root.go(modelData)
        }
    }

    Column {
        visible: root.missing || (root.searching && root.hits.length === 0)
        x: root.textX
        width: root.width - x - Appearance.spacing.xl
        y: list.y + Math.max(0, (list.height - height) / 2)
        spacing: Appearance.spacing.s
        MaterialSymbol {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.missing ? "menu_book" : "search_off"
            iconSize: 40
            color: Appearance.colors.colSubtext
        }
        StyledText {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            text: root.missing ? Translation.tr("The text of the guide is missing") : Translation.tr("Nothing about “%1”").arg(search.text.trim())
            textFormat: Text.PlainText
            font.pixelSize: Appearance.font.pixelSize.large
            color: Appearance.colors.colOnLayer0
        }
        StyledText {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            text: root.missing ? Translation.tr("It belongs in ~/.config/nexusos/GUIDE.md.") : Translation.tr("Try another word, such as “window”, “sound” or “screenshot”.")
            color: Appearance.colors.colSubtext
        }
    }
}
