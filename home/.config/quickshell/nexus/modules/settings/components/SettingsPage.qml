import qs.modules.common.motion
import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// Page scaffold: title + optional one-line description, then groups.
ContentPage {
    id: root
    property string title: ""
    property string subtitle: ""
    property string backTo: ""   // parent page name for subpages (shows a back link)
    forceWidth: true
    baseWidth: root.width > 0 ? Math.min(640, root.width - 2 * Appearance.spacing.m) : 640 // a narrow window: the page follows it
    bottomContentPadding: 48

    // lower groups (LaterGroup) are still being built: everything below them will move
    function filling() { return Array.from(root.contentData).some(k => k?.group !== undefined && k.status === Loader.Loading); }

    // Sticky section header: the title of the group scrolled past stays pinned at the top of the page.
    property string stickyTitle: ""
    function updateSticky() {
        let t = "";
        const kids = Array.from(root.contentData);
        for (const k of kids) {
            if (!k || !k.visible || k.title === undefined || !k.title || k.y === undefined) continue;
            // 20 = column top margin, 40 = sticky bar height. Only while part of its own group is still below the bar:
            // the next group's heading then takes over (iOS / GNOME list headers)
            if (k.y + 20 + 8 < root.contentY + 40) t = k.y + 20 + k.height > root.contentY + 40 + 16 ? k.title : "";
        }
        if (t !== root.stickyTitle) root.stickyTitle = t;
    }
    onContentYChanged: {
        if (!root.holding) root.heldRow = null; // the user scrolls: let go
        root.updateSticky();
    }

    // The window is in front again: something may have been changed elsewhere meanwhile, so pages read their state again.
    signal lookedAgain()
    readonly property bool inFront: root.visible && root.Window.visibility !== Window.Hidden && (root.Window.window?.active ?? false) // a closed window stays "active"
    readonly property bool onScreen: root.visible && (root.Window.window?.visible ?? false) // a closed window lives on for a minute
    property bool wasInFront: false
    onInFrontChanged: if (inFront) { if (root.wasInFront) root.lookedAgain(); root.wasInFront = true; }

    // Tab / Shift+Tab walk the rows, but the page never scrolled, so the focus ring went off screen on long
    // pages. Keep the focused control in view, below the sticky header (GNOME / macOS scroll to the focused control).
    readonly property Item kbFocusItem: root.Window.activeFocusItem
    onKbFocusItemChanged: Qt.callLater(root.revealFocus)
    function revealFocus() {
        const it = root.kbFocusItem;
        if (!it || !root.visible) return;
        let p = it;
        while (p && p !== root.contentItem) p = p.parent;
        if (!p) return;
        const pos = it.mapToItem(root.contentItem, 0, 0);
        const maxY = Math.max(0, root.contentHeight - root.height);
        let y = root.contentY;
        if (pos.y < y + 48) y = pos.y - 48;                                     // 40 px sticky header + margin
        else if (pos.y + it.height > y + root.height - 16) y = pos.y + it.height - root.height + 16;
        y = Math.max(0, Math.min(maxY, y));
        if (Math.abs(y - root.contentY) > 0.5) root.contentY = y;
    }
    // The row that was clicked stays under the pointer when its setting changes the layout (larger text, another style, rows that
    // come or go above it): the next click would hit another switch. Browsers call it scroll anchoring.
    property Item heldRow: null
    property real heldAt: 0 // the row's centre in the window
    property double heldSince: 0
    property bool holding: false
    readonly property Item pressWatch: Item { // lies on top, only looks: below a row's MouseArea it would see nothing
        parent: root
        anchors.fill: parent
        z: 60
        PointHandler { onActiveChanged: if (active) root.holdRow(point.scenePosition) }
    }
    function rowCentre(row) { return row.mapToItem(null, 0, row.height / 2).y; }
    function holdRow(at) {
        let row = null;
        for (let it = root.contentItem; it; ) {
            const p = it.mapFromItem(null, at.x, at.y);
            it = it.childAt(p.x, p.y);
            if (it && it.subtitle !== undefined && it.clickable !== undefined) row = it; // SettingsRow and its kin
        }
        root.heldRow = row;
        root.heldSince = Date.now();
        if (row) root.heldAt = root.rowCentre(row);
    }
    function keepRow() {
        if (!root.heldRow || !root.heldRow.visible || Date.now() - root.heldSince > 4000) { root.heldRow = null; return; }
        const off = root.rowCentre(root.heldRow) - root.heldAt;
        if (Math.abs(off) < 1) return;
        root.holding = root.atOnce = true;
        root.contentY = Math.max(0, Math.min(Math.max(0, root.contentHeight - root.height), root.contentY + off));
        root.holding = root.atOnce = false;
    }
    onContentHeightChanged: if (root.heldRow) { root.keepRow(); settle.ticks = 0; settle.running = true; }
    readonly property FrameAnimation settleFrames: FrameAnimation { // the layout needs a few frames to come to rest
        id: settle
        property int ticks: 0
        running: false
        onTriggered: { root.keepRow(); if (++ticks > 12 || !root.heldRow) running = false; }
    }
    property Item stickyBar: null
    // a Component, not Qt.createQmlObject: that compiles the text again for every page and the engine keeps each result
    readonly property Component stickyMaker: Component {
        Rectangle {
            id: bar
            z: 50
            x: 0; y: 0
            width: root.width
            height: Appearance.style.glass ? 56 : 40
            color: Appearance.m3colors.m3surfaceContainerLow
            // on glass that colour lets the rows below the title shine through: a dark (or light) veil that fades out covers them
            readonly property color veil: Qt.alpha(Appearance.m3colors.m3background, 1)
            gradient: Appearance.style.glass ? fade : null
            Gradient {
                id: fade
                GradientStop { position: 0; color: Qt.alpha(bar.veil, 0.94) }
                GradientStop { position: 0.68; color: Qt.alpha(bar.veil, 0.88) }
                GradientStop { position: 1; color: Qt.alpha(bar.veil, 0) }
            }
            opacity: root.stickyTitle.length > 0 ? 1 : 0
            visible: opacity > 0
            Behavior on opacity { Anim { type: Anim.FastEffects } }
            StyledText {
                anchors { left: parent.left; leftMargin: Math.round((parent.width - root.baseWidth) / 2) + 4; verticalCenter: parent.top; verticalCenterOffset: 20 }
                text: root.stickyTitle
                font.pixelSize: Appearance.font.pixelSize.small
                font.weight: Font.DemiBold
                color: Appearance.colors.colOnLayer1
            }
            Rectangle {
                visible: !Appearance.style.glass
                anchors.bottom: parent.bottom
                width: parent.width
                height: 1
                color: Qt.alpha(Appearance.colors.colOnLayer1, 0.08)
            }
        }
    }

    Component.onCompleted: root.stickyBar = root.stickyMaker.createObject(root)

    ColumnLayout {
        Layout.fillWidth: true
        Layout.topMargin: Appearance.spacing.s
        Layout.bottomMargin: -6
        spacing: Appearance.spacing.xs
        Item {
            visible: root.backTo.length > 0
            Layout.leftMargin: -4
            Layout.bottomMargin: Appearance.spacing.xs
            implicitWidth: backRow.implicitWidth
            implicitHeight: backRow.implicitHeight
            // Tab reaches it, Space / Enter go back (Alt+Left / Esc too: SettingsApp)
            activeFocusOnTab: visible
            Accessible.role: Accessible.Button
            Accessible.name: Translation.tr("Back") + ", " + Translation.tr(root.backTo)
            Accessible.onPressAction: HyprSettings.navigateTo(root.backTo)
            Keys.onPressed: event => {
                if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    HyprSettings.navigateTo(root.backTo);
                    event.accepted = true;
                }
            }
            Rectangle {
                anchors.fill: parent
                anchors.margins: -4
                visible: parent.activeFocus
                color: "transparent"
                radius: Appearance.rounding.verysmall
                border.width: 2
                border.color: Appearance.colors.colFocus
            }
            RowLayout {
                id: backRow
                spacing: Appearance.spacing.xxs
                MaterialSymbol {
                    text: Translation.rightToLeft ? "chevron_right" : "chevron_left"
                    iconSize: 20
                    color: backMouse.containsMouse ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
                }
                StyledText {
                    text: Translation.tr(root.backTo)
                    font.pixelSize: Appearance.font.pixelSize.smallie
                    color: backMouse.containsMouse ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
                }
            }
            MouseArea {
                id: backMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: HyprSettings.navigateTo(root.backTo)
            }
        }
        StyledText {
            Layout.fillWidth: true
            text: root.title
            font.family: Appearance.font.family.title
            font.pixelSize: Appearance.font.pixelSize.title
            font.variableAxes: Appearance.font.variableAxes.title
            color: Appearance.colors.colOnLayer0
        }
        StyledText {
            Layout.fillWidth: true
            visible: root.subtitle.length > 0
            text: root.subtitle
            wrapMode: Text.Wrap
            font.pixelSize: Appearance.font.pixelSize.smallie
            color: Appearance.colors.colSubtext
        }
    }
}
