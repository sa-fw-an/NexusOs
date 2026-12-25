import QtQuick
import QtTest
import QtQuick.Controls.Basic
import "../../quickshell/nexus/modules/ii/background/widgets/place"

// Real mouse and key events: giving a drag up, for a Slider (GiveUp.qml) and for one direction only (Grab.along).
Item {
    id: desk
    width: 600; height: 400
    property real source: 0.5   // what the slider shows and sets, as a volume
    property int closed: 0      // the window's own Esc
    focus: true
    Slider {
        id: slider
        x: 50; y: 100; width: 500; height: 40
        value: desk.source
        onMoved: desk.source = value
        GiveUp { id: up; slider: slider }
    }
    property var sought: []     // a seek bar: takes the place on release
    Slider {
        id: seek
        x: 50; y: 300; width: 500; height: 40
        live: false
        value: 0.5
        onPressedChanged: if (!pressed) desk.sought.push(position)
        GiveUp { slider: seek }
    }
    MouseArea {
        id: strip
        cursorShape: side.active ? Qt.ClosedHandCursor : Qt.OpenHandCursor
        x: 50; y: 200; width: 500; height: 60
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        Grab { id: side; area: strip; space: desk; along: Qt.Horizontal; threshold: 8 }
    }
    Shortcut { sequences: [StandardKey.Cancel]; onActivated: desk.closed++ }
    TestCase {
        name: "GiveUp"
        when: windowShown
        function init() { desk.source = 0.5; desk.closed = 0; desk.forceActiveFocus(); }
        function at(x, y) { mouseMove(desk, x, y, -1, Qt.LeftButton); }
        function take() { mousePress(desk, 300, 120); for (let x = 300; x <= 450; x += 15) at(x, 120); verify(slider.pressed); verify(desk.source > 0.7); }
        function over() { verify(!slider.pressed); compare(desk.source, 0.5); compare(slider.value, 0.5); verify(slider.enabled); at(500, 120); compare(desk.source, 0.5); mouseRelease(desk, 500, 120); compare(desk.source, 0.5); desk.source = 0.25; compare(slider.value, 0.25); }
        function shape(x, y) { // of the topmost thing there that has one, as Qt chooses the pointer
            const look = it => {
                if (!it.visible || !it.enabled) return -1;
                for (const c of [...it.children].map((c, i) => ({ c, i })).sort((a, b) => b.c.z - a.c.z || b.i - a.i)) { const s = look(c.c); if (s >= 0) return s; }
                return it.cursorShape !== undefined && it.contains(it.mapFromItem(desk, x, y)) ? it.cursorShape : -1;
            };
            return look(desk.Window.contentItem);
        }
        function test_the_pointer_shows_a_closed_hand() {
            compare(shape(100, 230), Qt.OpenHandCursor);
            mousePress(desk, 100, 230); at(120, 230); at(300, 60); compare(shape(300, 60), Qt.ClosedHandCursor); mouseRelease(desk, 300, 60); compare(shape(100, 230), Qt.OpenHandCursor);
            take(); compare(shape(450, 120), Qt.ClosedHandCursor); mouseRelease(desk, 450, 120);
        }
        function test_normal_drag() { take(); mouseRelease(desk, 450, 120); verify(desk.source > 0.7); compare(slider.value, desk.source); }
        function test_esc() { take(); keyClick(Qt.Key_Escape); compare(desk.closed, 0); over(); }
        function test_right_click() { take(); mousePress(desk, 450, 120, Qt.RightButton); mouseRelease(desk, 450, 120, Qt.RightButton); over(); }
        function test_right_click_beside_the_slider() { take(); at(450, 30); mousePress(desk, 450, 30, Qt.RightButton); mouseRelease(desk, 450, 30, Qt.RightButton); over(); }
        function test_right_click_away_from_the_item() { // a resize corner, a card out of the gallery: the pointer has left what was taken
            mousePress(desk, 100, 230); at(120, 230); at(300, 60); verify(side.active);
            mousePress(desk, 300, 60, Qt.RightButton); verify(!side.active); mouseRelease(desk, 300, 60, Qt.RightButton); mouseRelease(desk, 300, 60);
            mousePress(desk, 100, 230); at(120, 230); verify(side.active); mouseRelease(desk, 120, 230); verify(!side.active);
        }
        function test_again_afterwards() { take(); keyClick(Qt.Key_Escape); mouseRelease(desk, 450, 120); take(); mouseRelease(desk, 450, 120); verify(desk.source > 0.7); }
        function test_esc_without_a_drag_is_the_windows() { keyClick(Qt.Key_Escape); compare(desk.closed, 1); }
        function test_seek_bar() {
            desk.sought = []; mousePress(desk, 300, 320); for (let x = 300; x <= 450; x += 15) at(x, 320); verify(seek.position > 0.7);
            keyClick(Qt.Key_Escape); verify(!seek.pressed); fuzzyCompare(seek.position, 0.5, 1e-9); compare(desk.sought.length, 1); fuzzyCompare(desk.sought[0], 0.5, 1e-9);
            mouseRelease(desk, 450, 320); compare(desk.sought.length, 1);
        }
        function test_esc_every_time() { // two Shortcuts for Esc would get it in turn
            for (let i = 1; i <= 5; i++) {
                take(); keyClick(Qt.Key_Escape); verify(!slider.pressed, "slider " + i); mouseRelease(desk, 450, 120); compare(desk.source, 0.5);
                const had = desk.Window.activeFocusItem;
                mousePress(desk, 100, 230); at(120, 230); at(150, 230); verify(side.active); verify(desk.Window.activeFocusItem !== had); keyClick(Qt.Key_Escape); verify(!side.active, "grab " + i); mouseRelease(desk, 150, 230);
                compare(desk.closed, 0); verify(desk.Window.activeFocusItem === had, "focus given back");
            }
            keyClick(Qt.Key_Escape); compare(desk.closed, 1);
        }
        function test_only_sideways() {
            mousePress(desk, 300, 230); at(300, 250); at(303, 290); verify(!side.active); at(320, 290); verify(side.active);
            keyClick(Qt.Key_Escape); verify(!side.active); compare(desk.closed, 0); mouseRelease(desk, 320, 290);
        }
    }
}
