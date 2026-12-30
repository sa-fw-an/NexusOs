import QtQuick
import QtTest
import "../../quickshell/nexus/modules/ii/bar"

// Real mouse events: a panel of the bar opens when the pointer is let go on its button (PanelPress.qml).
Item {
    id: desk
    width: 400; height: 300
    property bool open: false
    property bool grabbed: false // a press beside an open panel closes it before the button hears of it
    PanelPress { id: press; open: desk.open; onShow: desk.open = true; onHide: desk.open = false }
    MouseArea {
        width: 100; height: 40
        onPressed: { press.press(); if (desk.grabbed) desk.open = false; }
        onClicked: press.click()
    }
    TestCase {
        name: "PanelPress"
        when: windowShown
        function init() { desk.open = false; desk.grabbed = false; }
        function test_a_click_opens_and_closes() {
            mousePress(desk, 50, 20); verify(!desk.open); mouseRelease(desk, 50, 20); verify(desk.open);
            mouseClick(desk, 50, 20); verify(!desk.open);
        }
        function test_dragging_off_takes_it_back() {
            mousePress(desk, 50, 20); mouseMove(desk, 300, 200, -1, Qt.LeftButton); mouseRelease(desk, 300, 200); verify(!desk.open);
        }
        function test_a_panel_the_press_has_closed_stays_closed() { desk.open = true; desk.grabbed = true; mouseClick(desk, 50, 20); verify(!desk.open); }
        function test_a_click_without_a_press() { press.click(); verify(desk.open); press.click(); verify(!desk.open); }
    }
}
