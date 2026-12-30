import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.widgets.states
import qs.modules.common.motion
import QtQuick
import QtQuick.Layouts

// a small right-click menu for Dashboard items (GNOME Files bookmarks / macOS Reminders: right-click
// gives Edit, Move, Delete). Put one in a tab filling it; open(entries, x, y) in its coordinates.
// entry: { icon, label, act: () => {}, danger: bool } or { header: "Text" } (a title line, never picked). Esc, a click outside or a choice closes it.
Item {
    id: root
    anchors.fill: parent
    z: 100
    visible: root.shown || menu.opacity > 0 // at once: only what is visible can hold the keys
    property var entries: []
    property bool shown: false
    property int sel: -1 // Up / Down / Home / End move, Enter picks (GTK menu); the pointer moves it too
    property Item back: null // focus returns to the row that opened the menu
    function open(entries, x, y) {
        root.entries = entries;
        root.sel = -1;
        if (!root.shown) root.back = root.Window.activeFocusItem;
        menu.askedX = x;
        menu.y = Math.max(4, Math.min(root.height - (entries.reduce((h, e) => h + root.rowHeight(e), 0) + 8) - 4, y)); // the new rows are not laid out yet: count them
        root.shown = true;
        menu.forceActiveFocus();
    }
    function close() {
        root.shown = false;
        if (menu.activeFocus) root.back?.forceActiveFocus();
        root.back = null;
    }
    function rowHeight(e) { return Appearance.room(e.header !== undefined ? 28 : 34); }
    function step(d) { // the next entry that can be picked
        const n = root.entries.length;
        let i = root.sel < 0 && d < 0 ? 0 : root.sel;
        for (let k = 0; k < n; k++) {
            i = (i + d + n) % n;
            if (root.entries[i].header === undefined) { root.sel = i; return; }
        }
    }
    function run(entry) { root.close(); entry?.act(); }

    MouseArea { // click outside closes
        anchors.fill: parent
        enabled: root.shown
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onPressed: root.close()
    }
    Rectangle {
        id: menu
        property real askedX: 0
        x: Math.max(4, Math.min(root.width - width - 4, askedX))
        width: Math.min(root.width - 8, Math.max(200, col.implicitWidth + 8)) // a long word in another language fits too
        implicitHeight: col.implicitHeight + 8
        height: implicitHeight
        radius: Appearance.rounding.small
        color: Appearance.m3colors.m3surfaceContainerHigh
        border.width: 1
        border.color: Appearance.colors.colCardBorder
        opacity: root.shown ? 1 : 0
        scale: root.shown || Appearance.reduceMotion ? 1 : 0.96
        transformOrigin: Item.TopLeft
        Behavior on opacity { Anim { type: Anim.FastEffects } }
        Behavior on scale { Anim { type: Anim.FastSpatial } }
        Keys.onEscapePressed: root.close()
        Keys.onPressed: event => {
            const k = event.key;
            if (k === Qt.Key_Down || k === Qt.Key_Tab) root.step(1);
            else if (k === Qt.Key_Up || k === Qt.Key_Backtab) root.step(-1);
            else if (k === Qt.Key_Home) { root.sel = -1; root.step(1); }
            else if (k === Qt.Key_End) { root.sel = -1; root.step(-1); }
            else if (k === Qt.Key_Return || k === Qt.Key_Enter || k === Qt.Key_Space) { if (root.sel >= 0) root.run(root.entries[root.sel]); }
            else return;
            event.accepted = true;
        }
        ColumnLayout {
            id: col
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 4
            spacing: 0
            Repeater {
                model: root.entries
                Item {
                    id: entry
                    required property var modelData
                    required property int index
                    Layout.fillWidth: true
                    implicitWidth: entryRow.implicitWidth + 20
                    Accessible.onPressAction: if (!entry.isHeader) root.run(entry.modelData)
                    readonly property bool isHeader: entry.modelData.header !== undefined
                    Accessible.role: entry.isHeader ? Accessible.Heading : Accessible.MenuItem
                    Accessible.name: entry.modelData.header ?? entry.modelData.label
                    implicitHeight: root.rowHeight(entry.modelData)
                    StyledText {
                        visible: entry.isHeader
                        anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                        verticalAlignment: Text.AlignVCenter
                        elide: Text.ElideRight
                        text: entry.modelData.header ?? ""
                        color: Appearance.colors.colSubtext
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        font.weight: Font.Medium
                    }
                    HoverLayer { visible: !entry.isHeader;  hovered: eMouse.containsMouse || root.sel === entry.index; pressed: eMouse.pressed; radius: Appearance.rounding.verysmall }
                    RowLayout {
                        id: entryRow
                        visible: !entry.isHeader
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: Appearance.spacing.s
                        MaterialSymbol {
                            text: entry.modelData.icon ?? ""
                            iconSize: 18
                            color: entry.modelData.danger ? Appearance.m3colors.m3error : Appearance.colors.colOnSurfaceVariant
                        }
                        StyledText {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: entry.modelData.label ?? ""
                            color: entry.modelData.danger ? Appearance.m3colors.m3error : Appearance.colors.colOnSurface
                            font.pixelSize: Appearance.font.pixelSize.smallie
                        }
                    }
                    MouseArea {
                        id: eMouse
                        anchors.fill: parent
                        enabled: !entry.isHeader
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onContainsMouseChanged: if (containsMouse) root.sel = entry.index
                        onClicked: root.run(entry.modelData)
                    }
                }
            }
        }
    }
}
