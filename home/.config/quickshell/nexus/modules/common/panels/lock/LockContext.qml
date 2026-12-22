import qs
import qs.modules.common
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
        if (fingerprintsConfigured && GlobalStates.screenLocked) { resetFinger(); tryFingerUnlock(); }
    }

    // ---- Fingerprint UI state (LockSurface reads these) ----------------------
    // Settings › Fingerprint › "Use fingerprint to unlock the screen"
    readonly property bool fingerprintUnlockAllowed: Config.options?.lock?.fingerprint?.unlock ?? true
    readonly property bool fingerprintEnabled: fingerprintsConfigured && fingerprintUnlockAllowed
    onFingerprintEnabledChanged: if (!fingerprintEnabled) stopFingerPam();
    readonly property bool fingerScanning: fingerPam.active   // the sensor is listening
    property bool fingerSucceeded: false    // matched; the unlock follows a short beat later
    readonly property int fingerTriesLeft: Math.max(0, fingerMaxFailures - fingerFailures)
    // idle | scanning | success | lockedOut
    readonly property string fingerState: fingerSucceeded ? "success"
        : !fingerprintEnabled ? "idle"
        : fingerFailures >= fingerMaxFailures ? "lockedOut"
        : fingerScanning ? "scanning" : "idle"
    // A counted failed try. realTouch: a finger was read but didn't match (vs. a sensor error).
    signal fingerFailed(bool realTouch)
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
            if (!fingerPam.active && !fingerRetryTimer.running && root.fingerFailures < root.fingerMaxFailures)
                root.tryFingerUnlock();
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
        root.unlockInProgress = false;
        root.failureReason = "";
        stopFingerPam();
    }

    Timer {
        id: passwordClearTimer
        interval: 10000
        onTriggered: {
            root.reset();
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

    function tryUnlock(alsoInhibitIdle = false) {
        // NexusOS: Enter on an empty field does nothing (GNOME / macOS). PAM would fail it, and pam_faillock
        // counts that as a wrong password: three stray Enters locked the account for 10 minutes.
        if (root.currentText.length === 0 || root.unlockInProgress) return;
        root.alsoInhibitIdle = alsoInhibitIdle;
        root.pamLastMessage = "";
        root.unlockInProgress = true;
        pam.start();
    }

    // NexusOS: fingerprint retries back off and stop after a few failures.
    // The sensor gets hot when it is asked again and again.
    property int fingerFailures: 0
    // 5 wrong fingers per lock, then password only (resets the next time the screen locks)
    readonly property int fingerMaxFailures: 5
    property real fingerStartedAt: 0
    // Only a finger that was read and didn't match counts as a try. pam_fprintd says
    // "Failed to match fingerprint" for exactly that; anything else ending the
    // conversation (daemon not ready, device busy/error) is retried with back-off.
    property bool fingerMismatchSeen: false
    property string fingerLastMessage: ""
    property int fingerErrorStreak: 0

    function tryFingerUnlock() {
        if (!root.fingerprintEnabled || fingerPam.active || root.fingerSucceeded || !root.physicalAwake) return;
        if (root.fingerFailures >= root.fingerMaxFailures) return; // password only now
        root.fingerStartedAt = Date.now();
        root.fingerMismatchSeen = false;
        root.fingerLastMessage = "";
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

    // Matched: let the lock show the check for a beat, then unlock.
    Timer {
        id: fingerUnlockBeat
        interval: 380
        onTriggered: {
            if (GlobalStates.screenLocked) root.unlocked(root.targetAction);
            stopFingerPam();
            root.fingerSucceeded = false;
        }
    }

    Process {
        id: fingerprintCheckProc
        running: true
        // NexusOS: at shell start/reload reuse a positive result younger than 10 min (~/.cache/nexus/fprint-list)
        // instead of waking fprintd on every reload; locking and retries always ask fprintd.
        command: ["bash", "-c", (root.fingerprintCheckCached
            ? "f=\"${XDG_CACHE_HOME:-$HOME/.cache}/nexus/fprint-list\"; if [ -s \"$f\" ] && [ $(( $(date +%s) - $(stat -c %Y \"$f\") )) -lt 600 ]; then cat \"$f\"; exit 0; fi; "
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
            const found = exitCode === 0 && out.includes("Fingerprints for user");
            console.info(`[LockContext] fprintd-list exit=${exitCode} enrolled=${found} try=${root.fingerprintCheckTries}`
                + (found ? "" : ` out="${(out + fingerprintErrorCollector.text).trim().replace(/\s+/g, " ").slice(0, 160)}"`));
            root.fingerprintsConfigured = found;
            // Not found: fprintd may still be starting / the sensor not probed yet (boot),
            // or polkit not ready. Re-check a few times, and keep re-checking while locked.
            if (!found && (root.fingerprintCheckTries < 5 || GlobalStates.screenLocked)) {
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
                root.unlocked(root.targetAction);
                stopFingerPam();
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
        }

        onCompleted: result => {
            const took = Date.now() - root.fingerStartedAt;
            if (result == PamResult.Success) {
                console.info(`[LockContext] fingerPam matched after ${took} ms`);
                root.fingerErrorStreak = 0;
                root.fingerSucceeded = true;
                fingerUnlockBeat.restart();
                GlobalStates.lastFingerprintUnlock = Date.now(); // NexusOS Dynamic Island (after the unlock is on its way)
                return;
            }
            let reason;
            if (root.fingerMismatchSeen) {
                // a real wrong finger: count it and listen again right away
                reason = "no-match";
                root.fingerErrorStreak = 0;
                root.fingerFailures += 1;
                fingerRetryTimer.interval = 400;
                root.fingerFailed(true);
            } else if (took > 590000) {
                // nobody touched the sensor for 10 min: not a failed try, just listen again
                reason = "timeout";
                root.fingerErrorStreak = 0;
                fingerRetryTimer.interval = 500;
            } else {
                // daemon/device error or not ready: doesn't count; growing pause (max 30 s) so it can't spin
                reason = "error";
                root.fingerErrorStreak += 1;
                fingerRetryTimer.interval = Math.min(30000, 1000 * Math.pow(2, root.fingerErrorStreak));
            }
            console.info(`[LockContext] fingerPam ended result=${result} reason=${reason} took=${took} ms failures=${root.fingerFailures}/${root.fingerMaxFailures} msg="${root.fingerLastMessage}" retryIn=${fingerRetryTimer.interval}`);
            if (root.fingerFailures < root.fingerMaxFailures && GlobalStates.screenLocked && root.physicalAwake)
                fingerRetryTimer.restart();
        }
    }
}
