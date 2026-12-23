import QtQuick
import QtTest
import qs
import Quickshell.Hyprland
import Quickshell.Services.Pam

// The real LockContext.qml with a fake sensor and a fake password check. No session lock, no PAM, no screen.
// Run with run.sh (next to this file).
TestCase {
    id: tc
    name: "lock"
    property var ctx: null
    property int opened: 0
    property var powered: []
    property bool gone: false // plays the part of LockScreen.qml: old = without grant()/released()
    readonly property bool old: tc.ctx && tc.ctx.beginLock === undefined
    Timer { id: oldRelease; interval: 220; onTriggered: tc.letGo() }
    function letGo() { oldRelease.stop(); GlobalStates.screenLocked = false; GlobalStates.screenUnlocking = false; tc.ctx.reset(); tc.opened++; }
    Connections {
        target: tc.ctx
        ignoreUnknownSignals: true
        function onUnlocked(a) {
            if (a !== 0) { tc.powered = tc.powered.concat([a]); return; }
            if (!tc.old) { tc.ctx.startRelease(tc.exitMs); return; }
            if (GlobalStates.screenUnlocking) return;
            if (!GlobalStates.screenLocked || tc.exitMs === 0) { tc.letGo(); return; }
            GlobalStates.screenUnlocking = true; oldRelease.restart();
        }
        function onReleased() { tc.letGo(); }
    }
    property int exitMs: 220
    function find(pred) { for (const c of tc.ctx.data ? [...tc.ctx.resources] : []) if (pred(c)) return c; return null; }
    function finger() { return find(c => c.config === "fprintd.conf"); }
    function pass() { return find(c => c.config === "" && c.starts !== undefined); }
    function list() { return find(c => c.finish !== undefined); }
    function lock() {
        GlobalStates.screenLocked = true;
        if (tc.old) { tc.ctx.reset(); tc.ctx.resetFinger(); tc.ctx.tryFingerUnlock(); } else tc.ctx.beginLock();
    }
    function relockRequest() { if (tc.old) return; if (GlobalStates.screenUnlocking) tc.ctx.beginLock(); } // LockScreen.lock()
    readonly property string yes: "Fingerprints for user x on y (press):\n - #0: right-thumb"

    function init() {
        GlobalStates.screenLocked = false; GlobalStates.screenUnlocking = false; Hyprland.dpms = true;
        tc.exitMs = 220;
        const c = Qt.createComponent("LockContext.qml");
        if (c.status !== Component.Ready) fail(c.errorString());
        tc.ctx = c.createObject(tc);
        tc.opened = 0; tc.powered = [];
        list().finish(0, tc.yes);
    }
    function cleanup() { GlobalStates.screenLocked = false; oldRelease.stop(); tc.ctx.destroy(); tc.ctx = null; wait(0); }

    function test_finger_opens_fast() {
        lock(); verify(finger().active);
        const t = Date.now(); finger().end(PamResult.Success);
        compare(tc.ctx.fingerState, "success");
        tryCompare(tc, "opened", 1, 1000);
        console.info(`match to release: ${Date.now() - t} ms`);
        verify(Date.now() - t < 330);
    }
    function test_password_opens() {
        lock(); tc.ctx.currentText = "x"; tc.ctx.tryUnlock(); pass().end(PamResult.Success);
        tryCompare(tc, "opened", 1, 1000); verify(!pass().active); verify(!finger().active);
    }
    function test_late_finger_does_not_open_next_lock() {
        tc.exitMs = 0;
        lock(); tc.ctx.currentText = "x"; tc.ctx.tryUnlock();
        finger().end(PamResult.Success); // matched while the password was being checked ...
        pass().lateEnd(PamResult.Success);
        compare(tc.opened, 1);
        lock(); wait(500);               // ... and the screen was locked again at once
        compare(GlobalStates.screenLocked, true); compare(tc.opened, 1);
    }
    function test_late_password_does_not_open_next_lock() {
        lock(); tc.ctx.currentText = "x"; tc.ctx.tryUnlock();
        finger().end(PamResult.Success); tryCompare(tc, "opened", 1, 1000);
        lock();
        const p = pass(); if (p.active) p.end(PamResult.Success); // the old check answers now
        wait(400);
        compare(GlobalStates.screenLocked, true); compare(tc.opened, 1);
    }
    function test_even_an_unstoppable_late_answer_is_refused() {
        if (tc.old) skip("no tickets");
        lock(); tc.ctx.currentText = "x"; tc.ctx.tryUnlock();
        const oldTicket = tc.ctx.passwordTicket;
        finger().end(PamResult.Success); tryCompare(tc, "opened", 1, 1000); lock();
        pass().lateEnd(PamResult.Success); finger().active = false; tc.ctx.fingerTicket = oldTicket; finger().lateEnd(PamResult.Success);
        wait(300); compare(tc.opened, 1); compare(GlobalStates.screenLocked, true);
    }
    function test_success_while_unlocked_does_nothing() {
        lock(); finger().end(PamResult.Success); tryCompare(tc, "opened", 1, 1000);
        finger().lateEnd(PamResult.Success); pass().lateEnd(PamResult.Success); wait(500);
        compare(tc.opened, 1);
    }
    function test_lock_request_during_exit_keeps_it_locked() {
        lock(); finger().end(PamResult.Success);
        if (tc.old) tryCompare(GlobalStates, "screenUnlocking", true, 1000);
        wait(80); relockRequest(); wait(500);
        compare(GlobalStates.screenLocked, true); compare(GlobalStates.screenUnlocking, false); compare(tc.opened, 0);
        verify(finger().active);
    }
    function test_clear_timer_leaves_the_sensor_alone() {
        lock(); tc.ctx.currentText = "abc"; const n = finger().starts;
        find(c => c.interval === 10000).triggered();
        compare(tc.ctx.currentText, ""); verify(finger().active); compare(finger().starts, n);
    }
    function test_five_tries_then_password() {
        lock();
        for (let i = 0; i < 5; i++) { tryVerify(() => finger().active, 1500); finger().end(PamResult.MaxTries); }
        compare(tc.ctx.fingerFailures, 5); compare(tc.ctx.fingerState, "lockedOut");
        wait(2300); verify(!finger().active);
    }
    function test_flapping_list_does_not_give_new_tries() {
        lock();
        for (let i = 0; i < 4; i++) { tryVerify(() => finger().active, 1500); finger().say("Failed to match fingerprint", true); finger().end(PamResult.MaxTries); }
        list().finish(1, ""); list().finish(0, tc.yes);
        compare(tc.ctx.fingerFailures, 4);
    }
    function test_failed_list_keeps_the_sensor_on() {
        lock(); list().finish(1, "ListEnrolledFingers failed"); verify(tc.ctx.fingerprintEnabled); verify(finger().active);
    }
    function test_errors_and_bad_reads_cost_no_try() {
        lock();
        finger().say("Place your finger on the reader again", true); finger().end(PamResult.Error);
        compare(tc.ctx.fingerFailures, 0); verify(!finger().active);
    }
    function test_screen_off_stops_and_wake_starts() {
        lock(); Hyprland.dpms = false; tryVerify(() => !finger().active, 100);
        Hyprland.dpms = true; tryVerify(() => finger().active, 100);
    }
    function test_dead_password_check_frees_the_field() {
        if (tc.old) skip("no guard");
        lock(); tc.ctx.currentText = "x"; tc.ctx.tryUnlock(); find(c => c.interval === 30000).triggered();
        verify(!pass().active); verify(!tc.ctx.unlockInProgress); compare(GlobalStates.screenLocked, true);
    }
    function test_pam_that_cannot_start_stays_locked() {
        lock(); pass().refuses = true; tc.ctx.currentText = "x"; tc.ctx.tryUnlock();
        verify(!tc.ctx.unlockInProgress); compare(GlobalStates.screenLocked, true);
    }
    function test_power_action_never_opens() {
        lock(); tc.ctx.targetAction = 2; finger().end(PamResult.Success); wait(700);
        compare(tc.powered.length, 1); compare(tc.opened, 0); compare(GlobalStates.screenLocked, true);
    }
}
