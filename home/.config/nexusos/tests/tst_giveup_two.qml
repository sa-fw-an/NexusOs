import QtQuick
import QtTest
import QtQuick.Controls.Basic
import "../../quickshell/nexus/modules/ii/background/widgets/place"

// Real mouse and key events. 1: a seek bar as MediaCardContent's (a Behavior on value as StyledSlider, live: false, a Binding while
// it is not held). 2: a panel carried by a DragHandler, as StyledOverlayWidget: given up, it must not be taken again by the same press.
Item {
    id: desk
    width: 600; height: 400
    property real source: 0.5
    property var sought: []
    Slider {
        id: seek
        x: 50; y: 300; width: 500; height: 40
        live: false
        GiveUp { id: up; slider: seek }
        Behavior on value { enabled: !up.on; SmoothedAnimation { velocity: 850 } }
        Binding on value { when: !seek.pressed; value: desk.source; restoreMode: Binding.RestoreNone }
        onMoved: if (!pressed) desk.sought.push(position)
        onPressedChanged: if (!pressed) desk.sought.push(position)
    }
    MouseArea {
        id: box
        width: 100; height: 100
        property bool gaveUp: false
        DragHandler { id: hand; acceptedButtons: Qt.LeftButton | Qt.RightButton; target: box.gaveUp ? null : box; onActiveChanged: if (!active) box.gaveUp = false }
        WhileHeld { of: box; on: hand.active && !box.gaveUp; cursorShape: Qt.ArrowCursor; onGiveUp: if (hand.active) { box.gaveUp = true; box.x = 20; box.y = 20; } }
    }
    TestCase {
        name: "GiveUpTwo"
        when: windowShown
        function init() { box.x = 20; box.y = 20; box.gaveUp = false; desk.sought = []; }
        function at(x, y) { mouseMove(desk, x, y, -1, Qt.LeftButton); }
        function test_seek() {
            wait(700); mousePress(desk, 300, 320); for (let x = 300; x <= 450; x += 15) at(x, 320); verify(seek.position > 0.7);
            keyClick(Qt.Key_Escape); verify(!seek.pressed); for (const s of desk.sought) fuzzyCompare(s, 0.5, 1e-3); verify(desk.sought.length > 0);
            wait(300); fuzzyCompare(seek.position, 0.5, 1e-3); mouseRelease(desk, 450, 320); for (const s of desk.sought) fuzzyCompare(s, 0.5, 1e-3);
        }
        function carry() { mousePress(desk, 60, 60); for (let i = 0; i <= 10; i++) at(60 + 12 * i, 60 + 10 * i); verify(hand.active); verify(box.x > 100); }
        function still() { compare(box.x, 20); compare(box.y, 20); }
        function test_esc() {
            carry(); keyClick(Qt.Key_Escape); verify(box.gaveUp); still(); for (let i = 0; i < 6; i++) at(180 + 9 * i, 160 + 9 * i); still(); mouseRelease(desk, 240, 220); still();
            carry(); mouseRelease(desk, 180, 160); verify(box.x > 100); // and the next one works
        }
        function test_right_click_leaves_the_next_drag_alone() { // this handler carries with both buttons: the second one ends the drag, as before
            carry(); mousePress(desk, 180, 160, Qt.RightButton); mouseRelease(desk, 180, 160, Qt.RightButton); mouseRelease(desk, 180, 160); verify(!box.gaveUp);
            box.x = 20; box.y = 20; carry(); mouseRelease(desk, 180, 160); verify(box.x > 100);
        }
    }
}
