import QtQuick
import QtTest
import qs
import qs.modules.common
import qs.services
import qs.modules.common.functions
import Quickshell
import Quickshell.Services.Pam

// The real LockScreen.qml (its two window blocks cut out by run.sh) around the real LockContext.qml, all else fake.
TestCase {
    id: tc
    name: "lockscreen"
    property var ls: null
    Component { id: none; Item {} }
    SignalSpy { id: arrived; target: GlobalStates; signalName: "justUnlocked" }
    function kids(o) { return [...o.resources]; }
    function finger() { return kids(ls.context).find(c => c.config === "fprintd.conf"); }
    function pass() { return kids(ls.context).find(c => c.config === "" && c.starts !== undefined); }
    function list() { return kids(ls.context).find(c => c.finish !== undefined); }
    function keyring() { return kids(ls).find(c => c.execs !== undefined); }
    function ask() { return kids(ls).find(c => c.command !== undefined && c.command[1] === "--state"); }
    function wl() { return kids(ls).find(c => c.secure !== undefined); }
    // session: what Hyprland says at the start (open | locked | standin); fresh: a new Hyprland session
    function make(wasLocked, failures, session, fresh) {
        GlobalStates.screenLocked = false; GlobalStates.screenUnlocking = false;
        Persistent.states.screenLocked = wasLocked; Persistent.states.lockFingerFailures = failures;
        Session.done = []; Appearance.reduceMotion = false;
        Config.ready = false; Persistent.ready = false; GlobalStates.desktopGateOpen = false; Quickshell.detached = [];
        const c = Qt.createComponent("LockScreen.qml");
        if (c.status !== Component.Ready) fail(c.errorString());
        ls = c.createObject(tc, { lockSurface: none });
        Config.ready = true; Persistent.ready = true;
        verify(!GlobalStates.desktopGateOpen); // nothing is shown before Hyprland has answered
        Persistent.isNewHyprlandInstance = fresh === true;
        ask().finish(0, session ?? (wasLocked ? "locked" : "open"));
        if (ls.held) tryCompare(GlobalStates, "screenLocked", true, 1500);
        list().finish(0, "Fingerprints for user x on y (press):");
        arrived.clear();
    }
    function cleanup() { ls.destroy(); ls = null; GlobalStates.screenLocked = false; wait(0); }
    function lockNow() { ls.lock(); tryCompare(GlobalStates, "screenLocked", true, 1500); }

    function test_1_finger_and_password_open() {
        make(false, 0); verify(!wl().locked);
        lockNow(); verify(wl().locked); verify(Persistent.states.screenLocked); tryVerify(() => finger().active, 500);
        finger().end(PamResult.Success); verify(wl().locked); verify(GlobalStates.screenUnlocking);
        tryCompare(GlobalStates, "screenLocked", false, 400); verify(!wl().locked); compare(arrived.count, 1);
        compare(keyring().execs.length, 0); verify(!Persistent.states.screenLocked); verify(GlobalStates.lastFingerprintUnlock > 0);
        lockNow(); ls.context.currentText = "pw"; ls.context.tryUnlock(); verify(pass().active);
        pass().end(PamResult.Success); tryCompare(GlobalStates, "screenLocked", false, 400);
        compare(arrived.count, 2); compare(keyring().execs.length, 1); compare(keyring().execs[0].environment.UNLOCK_PASSWORD, "pw"); compare(ls.context.currentText, "");
    }
    function test_2_reduced_motion_opens_at_once() {
        make(false, 0); lockNow(); Appearance.reduceMotion = true; tryVerify(() => finger().active, 500);
        finger().end(PamResult.Success); compare(GlobalStates.screenLocked, false); compare(GlobalStates.screenUnlocking, false); compare(arrived.count, 1);
    }
    function test_3_lock_request_during_exit() {
        make(false, 0); lockNow(); finger().end(PamResult.Success); wait(60); ls.lock(); wait(500);
        verify(wl().locked); verify(Persistent.states.screenLocked); compare(arrived.count, 0); tryVerify(() => finger().active, 500);
        finger().end(PamResult.Success); tryCompare(GlobalStates, "screenLocked", false, 400);
    }
    function test_4_restart_while_locked_keeps_the_tries() {
        make(true, 4); compare(GlobalStates.screenLocked, true); compare(ls.context.fingerFailures, 4); verify(finger().active);
        finger().end(PamResult.MaxTries); compare(ls.context.fingerFailures, 5); compare(Persistent.states.lockFingerFailures, 5); wait(600); verify(!finger().active);
        ls.context.currentText = "pw"; ls.context.tryUnlock(); pass().end(PamResult.Success); tryCompare(GlobalStates, "screenLocked", false, 400);
        lockNow(); compare(ls.context.fingerFailures, 0); compare(Persistent.states.lockFingerFailures, 0);
    }
    function test_5_wrong_password_stays() {
        make(false, 0); lockNow(); ls.context.currentText = "no"; ls.context.tryUnlock(); pass().end(PamResult.Failed); wait(300);
        verify(wl().locked); verify(GlobalStates.screenUnlockFailed); verify(!ls.context.unlockInProgress); verify(finger().active);
        ls.context.currentText = "pw"; ls.context.tryUnlock(); pass().end(PamResult.Success); tryCompare(GlobalStates, "screenLocked", false, 400);
    }
    function test_5b_typed_while_checking_is_the_next_entry() {
        make(false, 0); lockNow(); ls.context.currentText = "wrong"; ls.context.tryUnlock(); verify(pass().active); const n = pass().starts;
        ls.context.nextText = "pw"; ls.context.queueNext(); pass().end(PamResult.Failed);
        verify(pass().active); compare(pass().starts, n + 1); compare(ls.context.currentText, "pw"); compare(ls.context.nextText, "");
        pass().end(PamResult.Success); tryCompare(GlobalStates, "screenLocked", false, 400);
        // without Enter it waits in the field; a locked account is not asked again; a right password throws it away
        lockNow(); ls.context.currentText = "wrong"; ls.context.tryUnlock(); ls.context.nextText = "p"; pass().end(PamResult.Failed); verify(!pass().active); compare(ls.context.currentText, "p");
        ls.context.tryUnlock(); ls.context.nextText = "pw"; ls.context.queueNext(); pass().say("The account is locked due to 3 failed logins.", false); pass().end(PamResult.Failed);
        verify(!pass().active); compare(ls.context.currentText, "pw"); ls.context.tryUnlock(); ls.context.nextText = "x"; ls.context.queueNext();
        pass().end(PamResult.Success); tryCompare(GlobalStates, "screenLocked", false, 400); compare(ls.context.nextText, ""); lockNow(); compare(ls.context.currentText, ""); verify(!pass().active);
    }
    function test_6_power_action() {
        make(false, 0); lockNow(); ls.context.targetAction = 2; ls.context.currentText = "pw"; ls.context.tryUnlock(); pass().end(PamResult.Success); wait(400);
        compare(Session.done.join(), "restart"); verify(wl().locked); verify(!ls.context.unlockInProgress);
    }
    function test_7_bare_signal_does_not_open() { // unlocked() without grant()
        make(false, 0); lockNow(); ls.context.unlocked(0); wait(400); verify(wl().locked);
    }
    function test_9_locked_start_and_finger_reads_the_keyring() {
        KeyringStorage.fetches = 0; make(true, 0); compare(KeyringStorage.fetches, 0); tryVerify(() => finger().active, 500);
        finger().end(PamResult.Success); tryCompare(GlobalStates, "screenLocked", false, 400);
        compare(KeyringStorage.fetches, 1); compare(keyring().execs.length, 0);
    }
    function test_8_ten_locks() {
        make(false, 0);
        for (let i = 0; i < 10; i++) { lockNow(); tryVerify(() => finger().active, 2500); finger().end(PamResult.Success); tryCompare(GlobalStates, "screenLocked", false, 400); }
        compare(arrived.count, 10);
    }
    function surface() { return ls.sessionLockSurface.createObject(tc); }
    function test_a_locked_after_the_curtain() { // and "secure" only with a picture
        make(false, 0); ls.lock(); verify(!GlobalStates.screenLocked); compare(ls.lockState, "holding"); tryCompare(wl(), "locked", true, 1500);
        wl().secure = true; compare(ls.lockState, "holding"); // Hyprland says so after 5 s without a picture too
        ls.drawn = true; compare(ls.lockState, "secure"); tryCompare(GlobalStates, "screenLocked", true, 1500); verify(ls.covered); verify(wl().locked);
    }
    function test_a2_the_field_can_be_seen() { // it is loaded into a surface that is on the screen already
        make(false, 0); const s = surface(); s.width = 400; s.height = 300; s.parent = tc; ls.lock(); tryCompare(GlobalStates, "screenLocked", true, 1500);
        const l = [...s.children].find(c => c.sourceComponent !== undefined); verify(l); tryVerify(() => l.item !== null, 1000);
        wait(600); compare(l.opacity, 1); s.destroy();
    }
    function test_b_typed_before_the_field_is_there() {
        make(false, 0); ls.lock(); ls.earlyText = "pw"; tryCompare(GlobalStates, "screenLocked", true, 1500);
        compare(ls.context.currentText, "pw"); compare(ls.earlyText, ""); verify(!pass().active);
        ls.context.currentText = ""; finger().end(PamResult.Success); tryCompare(GlobalStates, "screenLocked", false, 400);
        ls.lock(); ls.earlyText = "pw"; ls.earlyEnter = true; tryCompare(GlobalStates, "screenLocked", true, 1500);
        verify(pass().active); pass().end(PamResult.Success); tryCompare(GlobalStates, "screenLocked", false, 400); verify(!wl().locked);
        ls.lock(); tryCompare(GlobalStates, "screenLocked", true, 1500); compare(ls.context.currentText, ""); verify(!pass().active); // nothing left over
    }
    function test_b2_letters_lost_is_no_wrong_try() { // the first letters fell into the moment of locking
        make(false, 0); ls.lock(); ls.keyLost = true; ls.earlyText = "ssword"; ls.earlyEnter = true; tryCompare(GlobalStates, "screenLocked", true, 1500);
        verify(!pass().active); compare(ls.context.currentText, "");
        ls.context.currentText = "password"; ls.context.tryUnlock(); verify(pass().active); pass().end(PamResult.Success); tryCompare(GlobalStates, "screenLocked", false, 400);
        ls.lock(); ls.earlyText = "password"; ls.earlyEnter = true; tryCompare(GlobalStates, "screenLocked", true, 1500); verify(pass().active); // nothing lost: goes on at once
    }
    function test_c_start_data() { return [
        { tag: "open", was: false, session: "open", fresh: false, locked: false, gate: true },
        { tag: "our notes say locked, Hyprland says open", was: true, session: "open", fresh: false, locked: false, gate: true },
        { tag: "new session, was locked", was: true, session: "open", fresh: true, locked: true },
        { tag: "locked, our notes say open", was: false, session: "locked", fresh: false, locked: true },
        { tag: "no answer", was: false, session: "", fresh: false, locked: true },
        { tag: "nonsense", was: false, session: "opened?", fresh: false, locked: true }]; }
    function test_c_start(d) {
        make(d.was, 0, d.session, d.fresh); compare(wl().locked, d.locked); compare(GlobalStates.screenLocked, d.locked); compare(GlobalStates.desktopGateOpen, d.gate === true); if (d.locked) tryCompare(GlobalStates, "desktopGateOpen", true, 1000);
    }
    function test_d_stand_in_is_up() {
        make(true, 2, "standin", false); verify(!wl().locked); compare(ls.lockState, "waiting"); verify(!GlobalStates.desktopGateOpen);
        ls.relock(); verify(wl().locked); verify(!ls.covered); compare(ls.lockState, "holding"); ls.drawn = true; verify(ls.covered);
        tryCompare(GlobalStates, "screenLocked", true, 500); verify(wl().locked);
    }
    function test_e_stand_in_was_opened() {
        make(true, 0, "standin", false); ls.recheck(); ask().finish(0, "open"); compare(ls.lockState, "open"); verify(!wl().locked); verify(GlobalStates.desktopGateOpen);
    }
    function test_e2_opened_after_hyprland_died() { // a second password was asked for, and again at the next login
        make(true, 0, "standin", true); ls.recheck(); ask().finish(0, "standin"); compare(ls.lockState, "waiting");
        ls.recheck(); ask().finish(0, "open"); compare(ls.lockState, "open"); verify(!wl().locked); verify(!Persistent.states.screenLocked);
    }
    function test_e3_doubt_locks() { // the stand-in was started, but nobody saw Hyprland locked with it: it may have died before it locked
        make(true, 0, "standin-unsure", true); compare(ls.lockState, "waiting"); verify(!ls.standinHeld);
        ls.recheck(); ask().finish(0, "open"); verify(wl().locked); tryCompare(GlobalStates, "screenLocked", true, 1500); verify(Persistent.states.screenLocked);
    }
}
