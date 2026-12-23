pragma ComponentBehavior: Bound
import qs
import qs.services
import qs.services.core
import qs.modules.common
import qs.modules.common.functions
import "logic/lockLogic.js" as Logic
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

Scope {
    id: root

    required property Component lockSurface
    property alias context: lockContext
    property Component sessionLockSurface: WlSessionLockSurface {
        id: sessionLockSurface
        color: "transparent"
        Loader {
            active: GlobalStates.screenLocked
            anchors.fill: parent
            opacity: active ? 1 : 0
            Behavior on opacity {
                animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
            }
            sourceComponent: root.lockSurface
            // NexusOS: each surface knows its output (the password UI goes where the keyboard is)
            onLoaded: if (item && item.hasOwnProperty("screenName")) item.screenName = Qt.binding(() => sessionLockSurface.screen?.name ?? "")
        }
    }

    Process {
        id: unlockKeyringProc
        onExited: (exitCode, exitStatus) => {
            KeyringStorage.fetchKeyringData();
        }
    }
    function unlockKeyring() {
        unlockKeyringProc.exec({
            environment: ({
                "UNLOCK_PASSWORD": lockContext.currentText
            }),
            command: ["bash", "-c", Quickshell.shellPath("scripts/keyring/unlock.sh")]
        })
    }

    // This stores all the information shared between the lock surfaces on each screen.
    // https://github.com/quickshell-mirror/quickshell-examples/tree/master/lockscreen
    LockContext {
        id: lockContext

        Connections {
            target: GlobalStates
            function onScreenLockedChanged() {
                if (Persistent.ready) Persistent.states.screenLocked = GlobalStates.screenLocked;
                if (GlobalStates.screenLocked) {
                    root.everLocked = true;
                    lockContext.beginLock(root.restoredFailures);
                    root.restoredFailures = 0;
                    if (Persistent.ready) Persistent.states.lockFingerFailures = lockContext.fingerFailures;
                }
            }
        }
        onFingerFailuresChanged: if (Persistent.ready && GlobalStates.screenLocked) Persistent.states.lockFingerFailures = lockContext.fingerFailures

        onUnlocked: (targetAction) => {
            // Perform the target action if it's not just unlocking
            if (targetAction == LockContext.ActionEnum.Poweroff) {
                Session.powerAction("shutdown");
                return;
            } else if (targetAction == LockContext.ActionEnum.Reboot) {
                Session.powerAction("restart");
                return;
            } else if (targetAction == LockContext.ActionEnum.RebootFirmware) {
                Session.powerAction("firmware");
                return;
            }

            // Unlock the keyring if configured to do so. Only with a typed password: a finger has none to give, and
            // unlock.sh would restart the keyring daemon for nothing. Its data is read again either way.
            if (Config.options.lock.security.unlockKeyring) {
                if (lockContext.grantedBy === "password") root.unlockKeyring(); // Async
                else KeyringStorage.fetchKeyringData();
            }

            // NexusOS: the lock UI plays its exit (scale/fade up and away, LockSurface) for exitMs, then the lock is
            // released and the desktop layer's own unlock motion (blur zooming out, the cookie clock flying home)
            // plays as before.
            lockContext.startRelease(root.exitMs);
        }
        onReleased: root.finishUnlock()
    }

    // Same time as LockSurface's exit; no exit to wait for without animations
    readonly property int exitMs: (Config.options.lock.animations ?? true) && !Appearance.reduceMotion
        ? Math.max(60, Appearance.animation.motion.scaled(220)) : 0
    property int restoredFailures: 0 // wrong fingers before a shell restart on a locked screen
    function finishUnlock() {
        GlobalStates.lastUnlockAt = Date.now();
        // Unlock the screen before exiting, or the compositor will display a
        // fallback lock you can't interact with.
        GlobalStates.screenLocked = false;
        GlobalStates.screenUnlocking = false;

        // Reset
        lockContext.reset();

        // Post-unlock actions
        if (lockContext.alsoInhibitIdle) {
            lockContext.alsoInhibitIdle = false;
            Idle.toggleInhibit(true);
        }
        GlobalStates.justUnlocked(); // bar, dock, desktop widgets, island: arrive
    }

    WlSessionLock {
        id: lock
        locked: GlobalStates.screenLocked
        surface: root.sessionLockSurface
    }

    function lock(withCurtain = true) {
        if (Config.options.lock.useHyprlock) {
            Quickshell.execDetached(["bash", "-c", "pidof hyprlock || hyprlock"]);
            return;
        }
        const what = Logic.onLockRequest(GlobalStates.screenLocked, GlobalStates.screenUnlocking, curtainLockTimer.running);
        if (what === "relock") lockContext.beginLock(); // asked to lock while the lock was leaving: it stays
        if (what !== "lock") return;
        if (!withCurtain) {   // session start: nothing on screen to hide yet
            GlobalStates.lockRevealed = true;
            GlobalStates.screenLocked = true;
            return;
        }
        GlobalStates.lockRevealed = false; // the lock UI rises in when the curtain lifts
        // NexusOS: cover the screen with the lock's blurred scene first, then
        // lock. While Hyprland waits for the lock surface it keeps drawing the
        // normal desktop (session_lock_xray), which flashed the unlocked
        // desktop for ~170 ms. The curtain (a normal overlay layer, which Hyprland keeps drawing while the lock is
        // pending) hides that
        // and is removed once the lock is up and drawn underneath.
        root.curtainKilled = false;
        root.curtainShown = true;
        curtainLockTimer.restart();
    }

    // ---- NexusOS lock curtain ------------------------------------------------
    property bool curtainShown: false
    // Failsafe: while unlocked the curtain may only be up for a lock that is starting (or the 1.5 s
    // QA preview). Anything else (a stuck fade, a lost timer) is unmapped within 2 s.
    property bool curtainKilled: false
    property bool curtainUp: false // any curtain window still mapped (set by the windows)
    Timer {
        running: root.curtainUp && !GlobalStates.screenLocked && !curtainLockTimer.running && !curtainPreviewTimer.running
        interval: 2000
        onTriggered: {
            console.warn("[LockScreen] curtain still up 2 s after unlock: removed");
            root.curtainShown = false;
            root.curtainKilled = true;
        }
    }
    Timer {   // failsafe: lock even if the curtain never reports fully shown
        id: curtainLockTimer
        interval: 700
        onTriggered: GlobalStates.screenLocked = true
    }
    Timer {   // the curtain is fully opaque on screen -> lock one frame later
        id: curtainShownTimer
        interval: 34
        onTriggered: {
            curtainLockTimer.stop();
            GlobalStates.screenLocked = true;
        }
    }
    Timer {   // lock is up and drawn underneath -> lift the curtain, the lock UI rises in
        id: curtainLiftTimer
        interval: 450 // the desktop layer's first full-size lock blur takes a moment on this GPU
        onTriggered: { root.curtainShown = false; GlobalStates.lockRevealed = true; }
    }
    Timer {
        id: curtainPreviewTimer
        interval: 1500
        onTriggered: if (!curtainLockTimer.running && !GlobalStates.screenLocked) root.curtainShown = false
    }
    Timer {   // failsafe: never leave the curtain up
        running: root.curtainShown
        interval: 4000
        onTriggered: { root.curtainShown = false; GlobalStates.lockRevealed = true; }
    }
    Connections {
        target: lock
        function onSecureChanged() {
            if (lock.secure && root.curtainShown) curtainLiftTimer.restart();
        }
    }
    Connections {
        target: GlobalStates
        function onScreenLockedChanged() {
            if (!GlobalStates.screenLocked) { root.curtainShown = false; GlobalStates.lockRevealed = true; }
        }
    }
    Variants {
        model: Screens.screens // NexusOS: no FALLBACK/zero-size screens (quickshell#919)
        PanelWindow {
            id: curtainWindow
            required property var modelData
            screen: modelData
            // NexusOS: mapped only while it is in use (fading in, covering a fresh lock, fading out);
            // unmapped otherwise so it can never sit on a screen (or near focus) while unlocked.
            visible: (root.curtainShown || curtainContent.opacity > 0) && !root.curtainKilled
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "nexus-lock-curtain"
            onVisibleChanged: root.curtainUp = visible
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            mask: Region {}
            color: "transparent"
            Rectangle {
                id: curtainContent
                anchors.fill: parent
                color: Appearance.colors.colLayer0
                opacity: root.curtainShown ? 1 : 0
                onOpacityChanged: {
                    if (opacity >= 1 && root.curtainShown && curtainLockTimer.running) curtainShownTimer.restart();
                }
                // NexusOS: the desktop gently blurs and dims (200 ms) before the lock engages
                Behavior on opacity { NumberAnimation { duration: root.curtainShown ? 200 : 260; easing.type: Easing.OutCubic } } // motion-lint: ignore (lock curtain: timed against the lock hand-over, keep fixed)
                LockBackdrop { // same blurred wallpaper as the lock scene: the hand-over is invisible
                    anchors.fill: parent
                    targetSize: Qt.size(curtainWindow.modelData?.width ?? 0, curtainWindow.modelData?.height ?? 0)
                }
            }
        }
    }

    // NexusOS: true once this shell instance has engaged the lock (boot guard checks it)
    property bool everLocked: false

    IpcHandler {
        target: "lock"

        function activate(): void {
            root.lock();
        }
        function isLocked(): bool {
            return GlobalStates.screenLocked;
        }
        function wasLocked(): bool {
            return root.everLocked;
        }
        function focus(): void {
            lockContext.shouldReFocus();
        }
        // NexusOS design preview: the lock UI in an ordinary overlay window on the active screen
        // (NOT a session lock; it cannot submit a password or power off; Esc closes it).
        // on | off | <output name> (e.g. eDP-1, RDP-1; default: the active screen)
        function preview(on: string): string {
            if (GlobalStates.screenLocked) return "locked";
            const named = Quickshell.screens.some(s => s.name === on);
            root.previewScreenName = named ? on : "";
            if (named && root.previewShown) root.previewShown = false; // re-open on that output
            root.previewShown = named || on === "on" || on === "true" || on === "1";
            return root.previewShown ? `on ${root.previewScreenName || ActiveScreen.name}` : "off";
        }
        // QA: show the lock curtain alone for 1.5 s (never locks: the lock path isn't armed)
        function previewCurtain(): string {
            if (GlobalStates.screenLocked || curtainLockTimer.running) return "busy";
            root.curtainKilled = false;
            root.curtainShown = true;
            curtainPreviewTimer.restart();
            return "shown";
        }
        // idle | typing | fail | fingerfail | success | enter | media | charging | rdp | all
        function previewState(state: string): string {
            root.previewMode = state;
            if (root.previewSurface) {
                root.previewSurface.previewState = "";
                root.previewSurface.previewState = state;
            }
            return state;
        }
    }

    // ---- NexusOS lock design preview -----------------------------------------------------
    property bool previewShown: false
    property string previewMode: "idle"
    property string previewScreenName: ""
    property var previewSurface: null
    onPreviewShownChanged: {
        GlobalStates.lockPreviewOpen = previewShown;
        if (!previewShown) previewSurface = null;
    }
    Connections {
        target: GlobalStates
        function onScreenLockedChanged() { if (GlobalStates.screenLocked) root.previewShown = false; }
    }
    Timer { // failsafe: a forgotten preview closes itself
        running: root.previewShown
        interval: 600000
        onTriggered: root.previewShown = false
    }
    LazyLoader {
        active: root.previewShown
        component: PanelWindow {
            id: previewWindow
            screen: Quickshell.screens.find(s => s.name === root.previewScreenName) ?? ActiveScreen.screen
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "nexus-lock-preview"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            color: "transparent"
            Loader {
                anchors.fill: parent
                sourceComponent: root.lockSurface
                onLoaded: {
                    if (!item.hasOwnProperty("preview")) return; // (another panel family's lock surface)
                    item.preview = true;
                    item.previewState = root.previewMode;
                    item.replayEnter();
                    item.previewCloseRequested.connect(() => root.previewShown = false);
                    root.previewSurface = item;
                }
            }
        }
    }

    GlobalShortcut {
        name: "lock"
        description: "Locks the screen"

        onPressed: {
            root.lock()
        }
    }

    GlobalShortcut {
        name: "lockFocus"
        description: "Re-focuses the lock screen. This is because Hyprland after waking up for whatever reason"
            + "decides to keyboard-unfocus the lock screen"

        onPressed: {
            lockContext.shouldReFocus();
            lockContext.someoneIsHere(); // (hypridle calls this after a suspend)
        }
    }

    Timer {
        id: desktopGateTimer
        interval: 600 // let the lock surface map (lock no longer pending) before the desktop panels load
        onTriggered: GlobalStates.desktopGateOpen = true
    }

    property bool initDone: false
    function initIfReady() {
        if (root.initDone || !Config.ready || !Persistent.ready) return;
        root.initDone = true;
        // NexusOS: lock at session start (boot autologin), and re-lock if the
        // shell was restarted while the screen was locked.
        if ((Config.options.lock.launchOnStartup && Persistent.isNewHyprlandInstance)
                || Persistent.states.screenLocked) {
            root.restoredFailures = Logic.restoredFailures(Persistent.states.screenLocked,
                Persistent.states.lockFingerFailures, lockContext.fingerMaxFailures);
            root.lock(false);
            desktopGateTimer.start();
        } else {
            GlobalStates.desktopGateOpen = true;
            KeyringStorage.fetchKeyringData();
        }
    }
    Component.onCompleted: root.initIfReady()
    Connections {
        target: Config
        function onReadyChanged() {
            root.initIfReady();
        }
    }
    Connections {
        target: Persistent
        function onReadyChanged() {
            root.initIfReady();
        }
    }
}
