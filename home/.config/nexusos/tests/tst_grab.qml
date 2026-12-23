import QtQuick
import QtTest
import "../../quickshell/nexus/modules/ii/background/widgets/place"
import "../../quickshell/nexus/modules/ii/background/widgets/place/place.js" as Place

// Real mouse and key events on the pick-up and move logic, in an offscreen window.
Item {
    id: desk
    width: 1920; height: 1080
    readonly property var frame: Place.frame(1920, 1080, 56, 101)
    property int clicks: 0
    property int menus: 0
    property var saved: null
    focus: true
    Keys.onEscapePressed: grab.cancel()

    MouseArea {
        id: card
        property real homeX: desk.frame.ox
        property real homeY: 56
        x: grab.active ? grab.itemX : homeX
        y: grab.active ? grab.itemY : homeY
        width: 160; height: 160
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: mouse => { if (grab.swallow) return; if (mouse.button === Qt.RightButton) desk.menus++; else desk.clicks++; }
    }
    MoveSession { id: session; pauseMs: 120 }
    Grab {
        id: grab
        area: card
        space: desk
        onStarted: session.begin({ mode: "move", uid: "a", frame: desk.frame, fixed: [], others: [{ uid: "b", x: desk.frame.ox + 352, y: 56, w: 160, h: 160 }], rect: { x: card.homeX, y: card.homeY, w: 160, h: 160 } })
        onMoved: session.moveTo(itemX, itemY)
        onDropped: { desk.saved = { to: session.to, moved: session.moved }; session.end(); }
        onCancelled: { desk.saved = null; session.end(); }
    }

    TestCase {
        name: "Grab"
        when: windowShown
        function init() { desk.clicks = 0; desk.menus = 0; desk.saved = null; desk.forceActiveFocus(); }
        function at(x, y) { mouseMove(desk, x, y, -1, Qt.LeftButton); }

        function test_click_does_not_move() {
            mousePress(desk, 100, 100); at(102, 101); mouseRelease(desk, 102, 101);
            compare(desk.clicks, 1); compare(desk.saved, null); compare(card.x, card.homeX);
        }
        function test_offset_kept() {
            const ox = 100 - card.x, oy = 100 - card.y;
            mousePress(desk, 100, 100);
            for (const p of [[104, 100], [110, 103], [400, 500], [1700, 900]]) {
                at(p[0], p[1]);
                if (grab.active) { compare(p[0] - card.x, ox); compare(p[1] - card.y, oy); }
            }
            verify(grab.active);
            mouseRelease(desk, 1700, 900);
            verify(desk.saved.to.x + 160 <= 1904 && desk.saved.to.y + 160 <= 1080 - 101);
        }
        function test_neighbour_waits_then_moves_then_returns() {
            mousePress(desk, 100, 100); at(200, 100); at(100 + 352, 100);
            verify(session.on);
            compare(Object.keys(session.moved).length, 0);          // not at once
            verify(session.to.x !== desk.frame.ox + 352);           // the outline shows a free place meanwhile
            tryVerify(() => session.moved.b !== undefined, 1000);   // after the pause
            compare(session.to.x, desk.frame.ox + 352);
            compare(session.moved.b.x, desk.frame.ox);              // same size: swap
            at(100 + 352, 700);
            compare(Object.keys(session.moved).length, 0);          // back at once
            compare(session.to.y, 56 + 88 * 7);
            mouseRelease(desk, 100 + 352, 700);
            compare(desk.saved.to.y, 56 + 88 * 7);
        }
        function test_passing_over_moves_nobody() {
            mousePress(desk, 100, 100);
            for (let x = 100; x < 1200; x += 20) { at(x, 100); compare(Object.keys(session.moved).length, 0); }
            wait(200);
            compare(Object.keys(session.moved).length, 0);
            mouseRelease(desk, 1200, 100);
        }
        function test_drop_is_what_is_shown() {
            mousePress(desk, 100, 100); at(200, 100); at(470, 110);
            verify(session.to); const shown = JSON.stringify(session.to);
            mouseRelease(desk, 470, 110);
            compare(JSON.stringify(desk.saved.to), shown);
        }
        function test_esc() {
            mousePress(desk, 100, 100); at(700, 500); verify(grab.active);
            keyClick(Qt.Key_Escape);
            verify(!grab.active); compare(card.x, card.homeX); verify(!session.on);
            at(900, 600); verify(!grab.active);
            mouseRelease(desk, 900, 600);
            compare(desk.saved, null); compare(desk.clicks, 0);
        }
        function test_right_click_cancels_without_menu() {
            mousePress(desk, 100, 100); at(700, 500);
            mousePress(desk, 700, 500, Qt.RightButton);
            verify(!grab.active); compare(card.x, card.homeX);
            mouseRelease(desk, 700, 500, Qt.RightButton);
            mouseRelease(desk, 700, 500);
            compare(desk.menus, 0); compare(desk.clicks, 0); compare(desk.saved, null);
            mouseClick(desk, 100, 100, Qt.RightButton);
            compare(desk.menus, 1);
        }
        function test_keys_step_over_the_clock() {
            const c = { x: desk.frame.ox + 176, y: 56, w: 230, h: 230 };
            session.begin({ mode: "keys", uid: "a", frame: desk.frame, fixed: [c], others: [], rect: { x: desk.frame.ox, y: 56, w: 160, h: 160 } });
            session.step(1, 0);
            verify(session.to.x >= c.x + c.w + 16);
            for (let i = 0; i < 40; i++) session.step(1, 0);
            compare(session.to.x, 1920 - desk.frame.ox - 160);
            session.step(0, -1); compare(session.to.y, 56);
            session.end();
        }
    }
}
