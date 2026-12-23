import QtQuick
import QtTest
import qs
import qs.modules.common
import qs.services
import qs.modules.common.functions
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
    function wl() { return kids(ls).find(c => c.secure !== undefined); }
    function make(wasLocked, failures) {
        GlobalStates.screenLocked = false; GlobalStates.screenUnlocking = false;
        Persistent.states.screenLocked = wasLocked; Persistent.states.lockFingerFailures = failures;
        Session.done = []; Appearance.reduceMotion = false;
        Config.ready = false; Persistent.ready = false;
        const c = Qt.createComponent("LockScreen.qml");
        if (c.status !== Component.Ready) fail(c.errorString());
        ls = c.createObject(tc, { lockSurface: none });
        Config.ready = true; Persistent.ready = true;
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
}
