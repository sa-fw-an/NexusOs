import QtQuick
import qs.modules.common

// Rows of a shell menu, with the one highlighted row and the keyboard (GTK / Qt menus: arrows and Tab move over
// the enabled rows and wrap, Home / End, Return / Enter / Space run the row). Children: MenuRow, or a Repeater of them.
Item {
    id: root
    default property alias rows: column.data
    property Item current: null
    property real minWidth: Appearance.room(200)
    property real maxWidth: Appearance.room(360)

    readonly property var shownRows: Array.from(column.children).filter(c => c.isMenuRow === true && c.shown)
    readonly property bool iconColumn: root.shownRows.some(r => r.hasIcon) // every label starts at the same x
    implicitWidth: Math.min(root.maxWidth, root.shownRows.reduce((w, r) => Math.max(w, r.implicitWidth), root.minWidth))
    implicitHeight: column.implicitHeight

    function step(dir: int) {
        const list = root.shownRows.filter(r => r.selectable);
        if (list.length === 0) { root.current = null; return; }
        const i = list.indexOf(root.current);
        root.current = i < 0 ? list[dir > 0 ? 0 : list.length - 1] : list[(i + dir + list.length) % list.length];
    }
    function activateCurrent() { if (root.current?.selectable) root.current.activated(); }

    Keys.onPressed: event => {
        switch (event.key) {
        case Qt.Key_Down: case Qt.Key_Tab: root.step(1); break;
        case Qt.Key_Up: case Qt.Key_Backtab: root.step(-1); break;
        case Qt.Key_Home: root.current = null; root.step(1); break;
        case Qt.Key_End: root.current = null; root.step(-1); break;
        case Qt.Key_Return: case Qt.Key_Enter: case Qt.Key_Space: if (!event.isAutoRepeat) root.activateCurrent(); break;
        default: return;
        }
        event.accepted = true;
    }

    Column {
        id: column
        readonly property Item menuColumn: root
        width: root.width
    }
}
