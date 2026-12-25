import QtQuick
import QtTest
import Quickshell.Services.Pam
import qs

// Real key presses on the password surface's own key handling (cut out of LockSurface.qml by run.sh), with the real LockContext
TestCase {
    id: tc
    name: "keys"
    width: 400; height: 300; visible: true
    when: windowShown
    Component { id: ctxC; LockContext {} }
    Component { id: keysC; KeyField { width: 400; height: 300 } }
    property var c: null; property var k: null; property var granted: []
    function pass() { return [...c.resources].find(x => x.starts !== undefined && x.config !== "fprintd.conf"); }
    function init() {
        GlobalStates.screenLocked = true; GlobalStates.screenUnlocking = false; c = ctxC.createObject(tc); c.beginLock(); granted = [];
        c.unlocked.connect(a => tc.granted.push(a)); k = keysC.createObject(tc, { context: c }); verify(k); tryVerify(() => k.box.activeFocus);
    }
    function cleanup() { k.destroy(); c.destroy(); GlobalStates.screenLocked = false; wait(0); }
    function type(t) { for (const x of t) keyClick(x); }
    function test_wrong_then_right_without_a_pause() { // the release of Enter took the keys away: every letter of the right one was lost
        type("wrong"); keyClick(Qt.Key_Return); verify(pass().active); type("pw"); keyClick(Qt.Key_Return); compare(c.nextEntries.length, 1); compare(c.nextText, "");
        pass().end(PamResult.Failed); verify(pass().active); compare(c.currentText, "pw"); pass().end(PamResult.Success); compare(granted.length, 1);
    }
    function test_half_typed_goes_on_in_the_field() {
        type("wrong"); keyClick(Qt.Key_Return); type("p"); pass().end(PamResult.Failed); verify(!pass().active); type("w"); compare(c.currentText, "pw");
        keyClick(Qt.Key_Return); verify(pass().active);
    }
    function test_overlapping_keys() { // a quick typist: the next key goes down before the last one is up
        type("wrong"); keyPress(Qt.Key_Return); keyPress("p"); keyRelease(Qt.Key_Return); keyPress("w"); keyRelease("p"); keyRelease("w"); keyClick(Qt.Key_Return);
        pass().end(PamResult.Failed); verify(pass().active); compare(c.currentText, "pw");
    }
    function test_wrong_wrong_right_in_one_go() { // the start of the right one was lost, its end counted as a third wrong try = 10 minutes
        type("wrong"); keyClick(Qt.Key_Return); type("bad"); keyClick(Qt.Key_Return); type("p"); pass().end(PamResult.Failed);
        verify(pass().active); compare(c.currentText, "bad"); type("w"); compare(c.nextText, "pw"); keyClick(Qt.Key_Return);
        pass().end(PamResult.Failed); verify(pass().active); compare(c.currentText, "pw"); pass().end(PamResult.Success); compare(granted.length, 1);
    }
    function test_three_waiting_entries_keep_their_order() {
        type("a"); keyClick(Qt.Key_Return); type("b"); keyClick(Qt.Key_Return); type("c"); keyClick(Qt.Key_Return); type("d"); const n = pass().starts;
        pass().end(PamResult.Failed); compare(c.currentText, "b"); pass().end(PamResult.Failed); compare(c.currentText, "c"); compare(pass().starts, n + 2);
        pass().end(PamResult.Failed); verify(!pass().active); compare(c.currentText, "d");
    }
    function test_nothing_is_sent_into_a_locked_account() {
        type("a"); keyClick(Qt.Key_Return); type("b"); keyClick(Qt.Key_Return); type("c"); keyClick(Qt.Key_Return); const n = pass().starts;
        pass().say("The account is locked due to 3 failed logins.", false); pass().end(PamResult.Failed);
        verify(!pass().active); compare(pass().starts, n); compare(c.currentText, "c"); compare(c.nextEntries.length, 0);
    }
    function test_escape_clears_it() {
        type("wrong"); keyClick(Qt.Key_Return); type("p"); keyClick(Qt.Key_Escape); pass().end(PamResult.Failed); compare(c.currentText, ""); verify(!pass().active);
    }
}
