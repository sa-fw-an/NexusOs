import QtQuick

// Picks something up with the left button of a MouseArea and carries it 1:1.
// It moves after `threshold` px, keeps the exact point it was taken at, and gives up on a right click,
// on Esc (when its window gets the keys) or when the pointer is lost. Only a release of the left button drops.
// One rule for every drag of the shell: giving up puts everything back as it was (onCancelled does that),
// and so does letting go where nothing takes it. Icons, cards, widgets, sliders and swipes all use this file.
// (MouseArea's own drag loses the first pixels and can't be cancelled.)
// No Quickshell types, so tests/tst_grab.qml can run it offscreen.
Item {
    id: grab
    required property MouseArea area
    required property Item space          // px / py / itemX / itemY are in its coordinates
    property Item item: area              // what is carried (its place at the press gives the offset)
    property int threshold: 5
    property bool armed: true             // false: nothing can be picked up
    property int along: 0                 // Qt.Horizontal / Qt.Vertical: only a movement that way picks it up

    property bool active: false
    property bool swallow: false          // cancelled, but a button is still down: no click, no menu
    property bool down: false
    property real px: 0
    property real py: 0
    property real offX: 0
    property real offY: 0
    property real startX: 0
    property real startY: 0
    readonly property real itemX: px - offX
    readonly property real itemY: py - offY

    signal started()
    signal moved()
    signal dropped()
    signal cancelled()

    function press(x, y) {
        if (!armed || active) return;
        const at = item.parent.mapToItem(space, item.x, item.y);
        startX = x; startY = y;
        offX = x - at.x; offY = y - at.y;
        px = x; py = y;
        swallow = false;
        down = true;
    }
    function move(x, y) {
        if (!down) return;
        if (!active && (along === Qt.Horizontal ? Math.abs(x - startX) : along === Qt.Vertical ? Math.abs(y - startY) : Math.hypot(x - startX, y - startY)) < threshold) return;
        px = x; py = y;
        if (!active) { active = true; started(); }
        moved();
    }
    function release() {
        down = false;
        if (!active) return;
        active = false;
        dropped();
    }
    function cancel() {
        down = false;
        if (!active) return;
        active = false;
        swallow = true;
        cancelled();
    }
    onArmedChanged: if (!armed) cancel()
    WhileHeld { of: grab.space; on: grab.active; cursorShape: grab.area.cursorShape; onGiveUp: grab.cancel() }
    Connections {
        target: grab.area
        function onPressed(mouse) {
            if (mouse.button === Qt.RightButton) {
                if (grab.active) grab.cancel();
                else if (!(grab.area.pressedButtons & Qt.LeftButton)) grab.swallow = false; // a click of its own
                return;
            }
            if (mouse.button !== Qt.LeftButton || !grab.area.pressed) return; // the area's own handler hid it: already canceled
            const p = grab.area.mapToItem(grab.space, mouse.x, mouse.y);
            grab.press(p.x, p.y);
        }
        function onPositionChanged(mouse) {
            if (!grab.down) return;
            const p = grab.area.mapToItem(grab.space, mouse.x, mouse.y);
            grab.move(p.x, p.y);
        }
        function onReleased(mouse) { if (mouse.button === Qt.LeftButton) grab.release(); }
        function onCanceled() { grab.cancel(); }
    }
}
