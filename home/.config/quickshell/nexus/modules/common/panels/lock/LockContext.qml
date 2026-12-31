import qs
import qs.modules.common
import "logic/lockLogic.js" as Logic
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pam
import Quickshell.Hyprland

Scope {
    id: root

    enum ActionEnum { Unlock, Poweroff, Reboot, RebootFirmware }

    signal shouldReFocus()
    signal unlocked(targetAction: var)
    signal failed()
    signal released()          // the exit has played: LockScreen lets go of the session lock
    signal fingerRetry()       // the sensor could not read that touch: not a try, touch again

    // ---- who may unlock ------------------------------------------------------
    // One number per lock. Each check is stamped with the number it was started under, and grant() refuses an
    // answer for any other lock, so a late success can never open a later lock (Logic.mayGrant).
    property int lockEpoch: 0
    property int fingerTicket: 0
    property int passwordTicket: 0
    property int releaseTicket: 0

    // A new lock (or a lock request while an unlock was playing): nothing from before counts any more
    function beginLock(failures = 0) {
        releaseTimer.stop();
        root.releaseTicket = 0;
        root.lockEpoch += 1;
        GlobalStates.screenUnlocking = false;
        root.reset();
        root.incomplete = false;
        root.resetFinger();
        root.fingerFailures = failures;
        root.tryFingerUnlock();
    }

    // The only way in. ticket: the lock this answer belongs to.
    function grant(ticket, action, how) {
        if (!Logic.mayGrant(ticket, root.lockEpoch, GlobalStates.screenLocked, GlobalStates.screenUnlocking)) {
            console.warn(`[LockContext] ${how} success ignored: for lock ${ticket}, now ${root.lockEpoch} locked=${GlobalStates.screenLocked} unlocking=${GlobalStates.screenUnlocking}`);
            return false;
        }
        const opens = action === LockContext.ActionEnum.Unlock;
        if (opens) root.releaseTicket = root.lockEpoch;
        if (opens && how === "finger") GlobalStates.lastFingerprintUnlock = Date.now(); // NexusOS Dynamic Island says so after the unlock
        root.grantedBy = how;
        root.unlocked(action);
        return true;
    }
    property string grantedBy: "" // finger | password

    // The lock UI leaves for `ms`, then released(); a lock request meanwhile cancels it (beginLock)
    function startRelease(ms) {
        if (!Logic.mayGrant(root.releaseTicket, root.lockEpoch, GlobalStates.screenLocked, GlobalStates.screenUnlocking)) return;
        GlobalStates.screenUnlocking = true;
        root.stopFingerPam();
        pam.abort();
        if (ms > 0) { releaseTimer.interval = ms; releaseTimer.restart(); }
        else root.finishRelease();
    }
    function finishRelease() {
        const ok = GlobalStates.screenLocked && GlobalStates.screenUnlocking && root.releaseTicket > 0 && root.releaseTicket === root.lockEpoch;
        root.releaseTicket = 0;
        if (ok) root.released();
        else GlobalStates.screenUnlocking = false;
    }
    Timer {
        id: releaseTimer
        onTriggered: root.finishRelease()
    }

    // These properties are in the context and not individual lock surfaces
    // so all surfaces can share the same state.
    property string currentText: ""
    property bool unlockInProgress: false
    property bool showFailure: false
    // NexusOS: why the last password try failed. "" = wrong password; "lockedOut" = pam_faillock refused
    // the account after too many failed tries (it then fails even for the right password, so say so).
    property string failureReason: ""
    property int lockoutMinutes: 0
    property string pamLastMessage: ""
    property bool fingerprintsConfigured: false
    // NexusOS: at boot the lock comes up before this check finishes; start the
    // fingerprint as soon as we know one is enrolled (and retry the check if
    // fprintd wasn't ready yet).
    property int fingerprintCheckTries: 0
    property bool fingerprintCheckCached: true // first check after a (re)load may use the cache
    onFingerprintsConfiguredChanged: {
        console.info(`[LockContext] fingerprintsConfigured=${fingerprintsConfigured} locked=${GlobalStates.screenLocked}`);
    }

    // ---- Fingerprint UI state (LockSurface reads these) ----------------------
    // Settings › Fingerprint › "Use fingerprint to unlock the screen"
    readonly property bool fingerprintUnlockAllowed: Config.options?.lock?.fingerprint?.unlock ?? true
    readonly property bool fingerprintEnabled: fingerprintsConfigured && fingerprintUnlockAllowed
    onFingerprintEnabledChanged: if (fingerprintEnabled) tryFingerUnlock(); else stopFingerPam(); // (the tries already used stay used)
    readonly property bool fingerScanning: fingerPam.active   // the sensor is listening
    property bool fingerSucceeded: false    // matched; the check shows while the lock leaves
    readonly property int fingerTriesLeft: Math.max(0, fingerMaxFailures - fingerFailures)
    // idle | scanning | success | lockedOut
    readonly property string fingerState: fingerSucceeded ? "success"
        : !fingerprintEnabled ? "idle"
        : fingerFailures >= fingerMaxFailures ? "lockedOut"
        : fingerScanning ? "scanning" : "idle"
    signal fingerFailed() // a counted try: a finger was read and didn't match
    // Safety net: whenever the screen is locked, make sure a fingerprint scan is
    // running (covers every way the lock can come up: boot, SUPER+L, idle, lid).
    // Only ticks while locked; retries still respect the back-off.
    // the sensor only listens while someone can reach it: some physical output (not a Remote
    // Desktop / headless one) is enabled with DPMS on. Lid closed = the panel is blanked by displays.lua,
    // so fprintd and the 120-150 MB PAM fork stop for the night (DMS Modules/Lock/Pam.qml: fprint.allowed
    // requires !IdleService.monitorsOff). Hyprland sends no DPMS event: HyprlandData refreshes the native
    // monitor list every 15 s; while asleep a 3 s socket refresh (no process) notices the wake quickly.
    readonly property bool physicalAwake: {
        const phys = Hyprland.monitors.values.filter(m => !/^(RDP|HEADLESS)/i.test(m?.name ?? ""));
        if (phys.length === 0) return true; // unknown: never block the sensor
        return phys.some(m => { const o = m.lastIpcObject; return !o || (!o.disabled && o.dpmsStatus !== false); });
    }
    onPhysicalAwakeChanged: {
        console.info(`[LockContext] physical screens ${physicalAwake ? "awake" : "asleep"}: fingerprint ${physicalAwake ? "may listen" : "stops"}`);
        if (!physicalAwake) stopFingerPam();
        else root.fingerErrorStreak = 0; // (the timer below starts it at once)
    }
    // A key, the mouse, the lid or the end of a suspend: someone is here. Don't wait for the next look at the
    // screens, nor for the pause after a sensor error (DMS retries on resume and lid open the same way).
    property real lastScreenLook: 0
    property real lastEarlyRetry: 0
    function someoneIsHere() {
        if (!GlobalStates.screenLocked || !root.fingerprintEnabled) return;
        const now = Date.now();
        if (!root.physicalAwake) {
            if (Math.abs(now - root.lastScreenLook) < 500) return; // (the clock may have been set back)
            root.lastScreenLook = now;
            Hyprland.refreshMonitors();
        } else if (fingerRetryTimer.running && root.fingerErrorStreak > 0 && Math.abs(now - root.lastEarlyRetry) > 30000) {
            root.lastEarlyRetry = now; // once in 30 s (noctalia): a hot sensor must cool down
            root.tryFingerUnlock();
        }
    }
    // displays.lua rewrites this file on every lid switch and lights the panel 250 ms after it opens
    FileView {
        path: `${Quickshell.env("XDG_RUNTIME_DIR")}/nexus-displays-status.json`
        watchChanges: true
        printErrors: false
        onFileChanged: { reload(); if (GlobalStates.screenLocked) lidWake.restart(); }
    }
    Timer {
        id: lidWake
        interval: 400
        onTriggered: root.someoneIsHere()
    }
    Timer {
        interval: 3000
        repeat: true
        running: GlobalStates.screenLocked && root.fingerprintEnabled && !root.physicalAwake
        onTriggered: Hyprland.refreshMonitors()
    }
    Timer {
        interval: 2000
        repeat: true
        running: GlobalStates.screenLocked && root.fingerprintEnabled && root.physicalAwake
        triggeredOnStart: true
        onTriggered: {
            if (!fingerRetryTimer.running) root.tryFingerUnlock();
        }
    }
    // A locked session with fingerprints not yet detected (fprintd still starting
    // at boot): re-check.
    Connections {
        target: GlobalStates
        function onScreenLockedChanged() {
            // (re-check on every lock too: fingers may have been added/removed in Settings)
            if (GlobalStates.screenLocked) { root.fingerprintCheckCached = false; fingerprintCheckProc.running = true; }
        }
    }

    Timer {
        id: fingerprintRecheck
        interval: 3000
        onTriggered: { root.fingerprintCheckTries += 1; root.fingerprintCheckCached = false; fingerprintCheckProc.running = true; }
    }
    property var targetAction: LockContext.ActionEnum.Unlock
    property bool alsoInhibitIdle: false

    function resetTargetAction() {
        root.targetAction = LockContext.ActionEnum.Unlock;
    }

    function clearText() {
        root.currentText = "";
    }

    function resetClearTimer() {
        passwordClearTimer.restart();
    }

    function reset() {
        root.resetTargetAction();
        root.clearText();
        root.nextText = "";
        root.nextEntries = [];
        root.unlockInProgress = false;
        root.failureReason = "";
        root.grantedBy = "";
        pam.abort(); // a password check still running belongs to the lock that is over
        stopFingerPam();
        root.fingerSucceeded = false;
        passwordClearTimer.stop();
    }

    Timer {
        id: passwordClearTimer
        interval: 10000
        // 10 s after the last key: only what was typed goes. The sensor keeps listening and a check keeps running.
        onTriggered: {
            if (pam.active || GlobalStates.screenUnlocking) { restart(); return; }
            root.resetTargetAction();
            root.clearText();
            root.unlockInProgress = false;
            root.failureReason = "";
            stop();
        }
    }

    onCurrentTextChanged: {
        if (currentText.length > 0) {
            showFailure = false;
            GlobalStates.screenUnlockFailed = false;
        }
        GlobalStates.screenLockContainsCharacters = currentText.length > 0;
        passwordClearTimer.restart();
    }

    // Typed while a password is being checked (LockSurface's second input): the next entry, not lost letters. A right password
    // throws it away with everything else (reset).
    property string nextText: ""
    property var nextEntries: [] // finished with Enter, in the order they were typed; nextText is the one still being typed
    function queueNext() {
        if (root.nextText.length > 0) root.nextEntries = [...root.nextEntries, root.nextText];
        root.nextText = "";
    }
    function takeNext() {
        const locked = root.failureReason !== ""; // an account that is locked is not asked: only waiting helps. The newest entry stays in the field
        if (root.nextEntries.length > 0 && !(locked && root.nextText.length > 0)) {
            const entry = root.nextEntries[locked ? root.nextEntries.length - 1 : 0];
            root.nextEntries = locked ? [] : root.nextEntries.slice(1);
            root.currentText = entry;
            if (!locked) root.tryUnlock();
            if (root.unlockInProgress || root.nextText.length === 0) return;
        }
        root.nextEntries = [];
        const text = root.nextText;
        root.nextText = "";
        if (text.length > 0) root.currentText = text;
    }

    // Letters of this entry were lost (typed in the moment of locking): Enter clears it. pam_faillock would count it as wrong.
    property bool incomplete: false
    Timer {
        running: root.incomplete && root.currentText.length === 0
        interval: 2000
        onTriggered: root.incomplete = false
    }

    function tryUnlock(alsoInhibitIdle = false) {
        // NexusOS: Enter on an empty field does nothing (GNOME / macOS). PAM would fail it, and pam_faillock
        // counts that as a wrong password: three stray Enters locked the account for 10 minutes.
        if (root.currentText.length === 0 || root.unlockInProgress) return;
        if (!GlobalStates.screenLocked || GlobalStates.screenUnlocking) return;
        if (root.incomplete) {
            root.incomplete = false;
            root.currentText = "";
            return;
        }
        root.alsoInhibitIdle = alsoInhibitIdle;
        root.pamLastMessage = "";
        root.unlockInProgress = true;
        root.passwordTicket = root.lockEpoch;
        if (!pam.start()) root.unlockInProgress = false;
    }
    Timer { // a password check that never answers must not leave the field dead (DMS passwdActiveTimeout)
        interval: 30000
        running: pam.active
        onTriggered: {
            console.warn("[LockContext] password check gave no answer in 30 s: stopped");
            pam.abort();
            root.unlockInProgress = false;
            root.clearText();
            root.shouldReFocus();
            root.takeNext();
        }
    }

    // NexusOS: fingerprint retries back off and stop after a few failures.
    // The sensor gets hot when it is asked again and again.
    property int fingerFailures: 0
    // 5 wrong fingers per lock, then password only (resets the next time the screen locks)
    readonly property int fingerMaxFailures: 5
    property real fingerStartedAt: 0
    // Only a finger that was read and didn't match counts as a try. With max-tries=1 pam_fprintd returns
    // PAM_MAXTRIES for exactly that (its message "Failed to match fingerprint" is translated, so it is only a
    // second sign); anything else ending the conversation (daemon not ready, device busy/error) is retried
    // with back-off.
    property bool fingerMismatchSeen: false
    property string fingerLastMessage: ""
    property int fingerErrorStreak: 0

    function tryFingerUnlock() {
        if (!Logic.mayListen({ locked: GlobalStates.screenLocked, unlocking: GlobalStates.screenUnlocking,
            enabled: root.fingerprintEnabled, awake: root.physicalAwake, active: fingerPam.active,
            succeeded: root.fingerSucceeded, failures: root.fingerFailures, max: root.fingerMaxFailures })) return;
        fingerRetryTimer.stop();
        root.fingerStartedAt = Date.now();
        root.fingerMismatchSeen = false;
        root.fingerLastMessage = "";
        root.fingerTicket = root.lockEpoch;
        const ok = fingerPam.start();
        console.info(`[LockContext] fingerPam start ok=${ok} failures=${root.fingerFailures} errorStreak=${root.fingerErrorStreak}`);
    }

    function resetFinger() {
        root.fingerFailures = 0;
        root.fingerErrorStreak = 0;
        root.fingerSucceeded = false;
        fingerRetryTimer.stop();
    }

    Timer {
        id: fingerRetryTimer
        repeat: false
        onTriggered: root.tryFingerUnlock()
    }

    function stopFingerPam() {
        fingerRetryTimer.stop();
        if (fingerPam.active) {
            fingerPam.abort();
        }
    }

    Process {
        id: fingerprintCheckProc
        running: true
        // NexusOS: at shell start/reload reuse a positive result younger than 10 min (~/.cache/nexus/fprint-list)
        // instead of waking fprintd on every reload; locking and retries always ask fprintd.
        command: ["bash", "-c", (root.fingerprintCheckCached
            ? "f=\"${XDG_CACHE_HOME:-$HOME/.cache}/nexus/fprint-list\"; if [ -s \"$f\" ] && age=$(( $(date +%s) - $(stat -c %Y \"$f\") )) && [ $age -ge 0 ] && [ $age -lt 600 ]; then cat \"$f\"; exit 0; fi; "
            : "f=\"${XDG_CACHE_HOME:-$HOME/.cache}/nexus/fprint-list\"; ")
            + "o=$(fprintd-list $(whoami)); r=$?; echo \"$o\"; if [ $r = 0 ] && grep -q \"Fingerprints for user\" <<<\"$o\"; then mkdir -p \"${f%/*}\"; echo \"$o\" > \"$f.tmp\" && mv \"$f.tmp\" \"$f\"; else rm -f \"$f\"; fi; exit $r"]
        stdout: StdioCollector {
            id: fingerprintOutputCollector
        }
        stderr: StdioCollector {
            id: fingerprintErrorCollector
        }
        onExited: (exitCode, exitStatus) => {
            const out = fingerprintOutputCollector.text;
            const seen = Logic.enrolled(exitCode, out, root.fingerprintsConfigured);
            const found = seen.enrolled && seen.sure;
            console.info(`[LockContext] fprintd-list exit=${exitCode} enrolled=${found} try=${root.fingerprintCheckTries}`
                + (found ? "" : ` out="${(out + fingerprintErrorCollector.text).trim().replace(/\s+/g, " ").slice(0, 160)}"`));
            root.fingerprintsConfigured = seen.enrolled;
            // Not found: fprintd may still be starting / the sensor not probed yet (boot),
            // or polkit not ready. Re-check a few times, and keep re-checking while locked.
            // No reader or no fprintd at all: five tries are enough.
            const none = exitCode === 127 || /no devices available/i.test(out + fingerprintErrorCollector.text);
            if (!seen.sure && (root.fingerprintCheckTries < 5 || (GlobalStates.screenLocked && !none))) {
                fingerprintRecheck.interval = root.fingerprintCheckTries < 5 ? 3000 : 10000;
                fingerprintRecheck.restart();
            }
        }
    }
    
    PamContext {
        id: pam

        // pam_unix will ask for a response for the password prompt
        onPamMessage: {
            if (this.responseRequired) {
                this.respond(root.currentText);
            } else if (this.message) {
                // pam_faillock: "The account is locked due to 3 failed logins." / "(10 minutes left to unlock)"
                root.pamLastMessage += this.message + " ";
            }
        }

        // pam_unix won't send any important messages so all we need is the completion status.
        onCompleted: result => {
            if (result == PamResult.Success) {
                root.grant(root.passwordTicket, root.targetAction, "password");
                if (!GlobalStates.screenUnlocking) root.unlockInProgress = false; // refused, or a power action
            } else {
                const msg = root.pamLastMessage;
                const mins = msg.match(/(\d+)\s+minutes?\s+left/);
                root.failureReason = /account is locked|locked due to/i.test(msg) ? "lockedOut" : "";
                root.lockoutMinutes = mins ? Number(mins[1]) : 0;
                if (root.failureReason !== "") console.info(`[LockContext] password refused: ${msg.trim()}`);
                root.clearText();
                root.unlockInProgress = false;
                GlobalStates.screenUnlockFailed = false; // edge, so a repeat failure re-triggers the feedback
                GlobalStates.screenUnlockFailed = true;
                root.showFailure = true;
                root.alsoInhibitIdle = false; // it was asked for with this try, not with the finger that may follow
                root.takeNext();
            }
        }
    }

    PamContext {
        id: fingerPam

        configDirectory: "pam"
        config: "fprintd.conf"

        onPamMessage: {
            root.fingerLastMessage = this.message;
            if (this.message.includes("Failed to match")) root.fingerMismatchSeen = true;
            // other errors inside a conversation are "place / remove your finger again": a bad read, not a try
            else if (this.messageIsError) root.fingerRetry();
        }

        onCompleted: result => {
            const took = Date.now() - root.fingerStartedAt;
            if (result == PamResult.Success) {
                console.info(`[LockContext] fingerPam matched after ${took} ms`);
                root.fingerErrorStreak = 0;
                root.fingerSucceeded = true; // the check shows while the lock leaves: no waiting for it
                const opens = root.targetAction === LockContext.ActionEnum.Unlock;
                if (!root.grant(root.fingerTicket, root.targetAction, "finger") || !opens) root.fingerSucceeded = false;
                return;
            }
            const end = Logic.classify({ noMatch: root.fingerMismatchSeen || result == PamResult.MaxTries, took: took,
                timeoutMs: 600000, streak: root.fingerErrorStreak }); // timeout=600 in pam/fprintd.conf
            const reason = end.reason;
            root.fingerErrorStreak = end.streak;
            fingerRetryTimer.interval = end.retryMs;
            if (end.counts) {
                root.fingerFailures += 1;
                root.fingerFailed();
            }
            console.info(`[LockContext] fingerPam ended result=${result} reason=${reason} took=${took} ms failures=${root.fingerFailures}/${root.fingerMaxFailures} msg="${root.fingerLastMessage}" retryIn=${fingerRetryTimer.interval}`);
            if (root.fingerFailures < root.fingerMaxFailures && GlobalStates.screenLocked && root.physicalAwake)
                fingerRetryTimer.restart();
        }
    }
}
