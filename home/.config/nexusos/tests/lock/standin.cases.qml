import QtQuick
import QtTest
import Quickshell
import Quickshell.Services.Pam

// The real stand-in lock screen (lock-standin/shell.qml) with real key presses; the lock and the password check are fake.
TestCase {
    id: tc
    name: "standin"
    width: 400; height: 300; visible: true
    when: windowShown
    property var s: null
    property var face: null
    function part(f) { return [...s.resources].find(f); }
    function pam() { return part(c => c.starts !== undefined); }
    function lock() { return part(c => c.secure !== undefined); }
    function init() {
        const c = Qt.createComponent("Standin.qml"); if (c.status !== Component.Ready) fail(c.errorString());
        s = c.createObject(tc); verify(lock().locked); face = lock().surface.createObject(tc, { width: 400, height: 300 }); verify(face);
        s.drawn = true; s.drawnAt = Date.now() - 60000; // (on screen for a while: the rule for the first letters after a crash is not meant here)
    }
    function cleanup() { face.destroy(); s.destroy(); wait(0); }
    function type(t) { for (const c of t) keyClick(c); }
    function asked() { pam().responseRequired = true; pam().say("Password: ", false); pam().responseRequired = false; return pam().answered; }
    function end(r, said) { if (said) pam().say(said, true); pam().end(r); }

    function test_right_password_opens() {
        type("pw"); compare(s.text, "pw"); keyClick(Qt.Key_Return); verify(pam().active); compare(asked(), "pw"); end(PamResult.Success); verify(!lock().locked);
    }
    function test_typed_while_checking_is_the_next_entry() {
        type("wrong"); keyClick(Qt.Key_Return); type("pw"); keyClick(Qt.Key_Return); compare(asked(), "wrong"); compare(pam().starts, 1);
        end(PamResult.Failed); verify(lock().locked); compare(pam().starts, 2); compare(asked(), "pw"); end(PamResult.Success); verify(!lock().locked);
    }
    function test_wrong_wrong_right_in_one_go() { // two entries must not become one, and none may get lost
        type("wrong"); keyClick(Qt.Key_Return); type("bad"); keyClick(Qt.Key_Return); type("p"); compare(asked(), "wrong"); end(PamResult.Failed);
        compare(asked(), "bad"); type("w"); keyClick(Qt.Key_Return); end(PamResult.Failed); compare(asked(), "pw"); compare(pam().starts, 3); end(PamResult.Success); verify(!lock().locked);
    }
    function test_without_enter_it_waits() {
        type("wrong"); keyClick(Qt.Key_Return); type("p"); end(PamResult.Failed); verify(!pam().active); compare(s.text, "p");
        type("w"); keyClick(Qt.Key_Return); compare(asked(), "pw"); end(PamResult.Success); verify(!lock().locked);
    }
    function test_locked_account_is_not_asked_again() {
        type("wrong"); keyClick(Qt.Key_Return); type("pw"); keyClick(Qt.Key_Return);
        end(PamResult.Failed, "The account is locked due to 3 failed logins."); verify(!pam().active); compare(pam().starts, 1); verify(lock().locked);
    }
    function test_right_password_drops_the_rest() {
        type("pw"); keyClick(Qt.Key_Return); type("more"); keyClick(Qt.Key_Return); end(PamResult.Success); verify(!lock().locked); compare(pam().starts, 1);
    }
    function test_enter_alone_is_no_try() {
        keyClick(Qt.Key_Return); compare(pam().starts, 0); type("wrong"); keyClick(Qt.Key_Return); keyClick(Qt.Key_Return); end(PamResult.Failed); compare(pam().starts, 1); verify(lock().locked);
    }
    function clocks(o) { let r = []; for (const c of [...(o.resources ?? []), ...(o.children ?? [])]) { if (c.precision !== undefined) r.push(c); r = r.concat(clocks(c)); } return r; }
    function test_clock_is_right_after_sleep() {
        const c = clocks(face)[0]; verify(c); c.date = new Date(Date.now() - 300000);     // what a sleep of 5 minutes leaves behind
        tryVerify(() => Math.abs(c.date - new Date()) < 60000, 4000);
    }
}
