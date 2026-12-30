import QtQuick

// Opening a panel from the bar, as a menu bar button: it acts when the pointer is let go on it, so dragging off takes it back.
// A press outside an open panel can already have closed it by then: what counts is whether it was open when the press began.
// No Quickshell types, so tests/tst_panelpress.qml can run it offscreen.
QtObject {
    id: root
    required property bool open // the panel shows now
    property var was: null // null: no press came before the click (keyboard, screen reader)
    signal show()
    signal hide()
    function press(): void { root.was = root.open; }
    function click(): void {
        const was = root.was ?? root.open;
        root.was = null;
        if (was) root.hide();
        else if (!root.open) root.show();
    }
}
