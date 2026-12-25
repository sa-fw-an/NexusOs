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
        // Opaque: nothing of the desktop is behind it. The scene (clock, field) is drawn in it as well.
        color: Qt.rgba(Appearance.colors.colLayer0.r, Appearance.colors.colLayer0.g, Appearance.colors.colLayer0.b, 1)
        Item {
            id: stage
            anchors.fill: parent
            Connections { target: stage.Window.window; function onFrameSwapped() { root.drawn = true; } }
        }
        LockBackdrop { anchors.fill: parent; targetSize: Qt.size(sessionLockSurface.width, sessionLockSurface.height) }
        // Takes the keys from the first frame on, until the password field is loaded.
        TextInput {
            id: earlyKeys
            anchors.fill: parent
            opacity: 0
            focus: true
            enabled: !GlobalStates.screenLocked
            readOnly: root.earlyEnter
            echoMode: TextInput.NoEcho
            inputMethodHints: Qt.ImhSensitiveData
            activeFocusOnPress: true
            Component.onCompleted: forceActiveFocus()
            onTextChanged: if (enabled) root.earlyText = text
            onActiveFocusChanged: if (activeFocus) root.freeKeys()
            onAccepted: root.earlyEnter = true
            Keys.onEscapePressed: clear()
            Connections {
                target: root
                function onEarlyTextChanged() { if (earlyKeys.text !== root.earlyText) earlyKeys.text = root.earlyText; }
            }
        }
        Loader {
            active: GlobalStates.screenLocked
            anchors.fill: parent
            // no fade here: the lock UI rises in by itself (a colour animation on opacity stood here and stopped at 0: no field)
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

    // ---- the lock itself, separate from how it looks ----------------------------------------
    // 1. The curtain covers the desktop. 2. The session lock, with an opaque surface that is cheap to draw. 3. Once that is
    // on screen (from then on Hyprland draws nothing else, whatever becomes of this process) the scene is built in it.
    // The keys are held from the key press on (custom/lock.lua), and nexus-lock, a process of its own, locks when this one
    // dies or stands still before step 2.
    property bool held: false       // the session lock is asked for: nothing may count the session as open
    property string earlyText: ""
    property bool earlyEnter: false
    property bool keyLost: false // Hyprland swallowed a key between Super+L and the lock
    // A lock surface has been on screen. "secure" alone is no proof: Hyprland also says it after 5 s without a picture.
    property bool drawn: false
    onDrawnChanged: if (drawn && held) sceneTimer.restart()
    property bool curtainFull: false
    readonly property bool covered: root.curtainFull || root.drawn // nothing of the desktop can be seen
    // (custom/lock.lua hides the windows itself when this does not come in time)
    onCoveredChanged: if (covered) Quickshell.execDetached(["hyprctl", "eval", "if NXCOVERED then NXCOVERED(true) end"])
    function engage() {
        curtainLockTimer.stop();
        root.drawn = false;
        root.held = true;
        sceneLateTimer.restart();
    }
    Timer { id: sceneTimer; interval: 1; onTriggered: { sceneLateTimer.stop(); if (root.held) GlobalStates.screenLocked = true; } }
    Timer { id: sceneLateTimer; interval: 700; onTriggered: sceneTimer.restart() } // no frame was reported (screens off)
    function freeKeys() { Hyprland.dispatch('hl.dsp.submap("reset")'); } // the key grab of custom/lock.lua has done its work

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
                    const typed = root.earlyText, enter = root.earlyEnter;
                    root.earlyText = "";
                    root.earlyEnter = false;
                    lockContext.incomplete = root.keyLost;
                    if (typed.length > 0) lockContext.currentText = typed;
                    if (enter) lockContext.tryUnlock();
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
        root.held = false;
        root.curtainFull = false;
        GlobalStates.screenLocked = false;
        GlobalStates.screenUnlocking = false;
        Quickshell.execDetached([root.guard, "--opened"]); // its watch ends (it asks Hyprland whether that is true)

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
        locked: root.held || GlobalStates.screenLocked
        surface: root.sessionLockSurface
        onSecureChanged: {
            if (!secure) root.drawn = false;
            // the watch, also when the lock came another way than Super+L (one at a time: a second one leaves again)
            if (secure) Quickshell.execDetached([root.guard, "--held"]);
        }
    }
    readonly property bool asked: curtainLockTimer.running // the curtain closes, the lock follows
    readonly property string guard: `${Quickshell.env("HOME")}/.local/bin/nexus-lock`
    // for the guard: open | holding (asked for, not confirmed by Hyprland: for long means refused) | secure | waiting (for takeOver)
    readonly property string lockState: root.held || root.asked ? (lock.secure && root.drawn ? "secure" : "holding") : root.waiting ? "waiting" : "open"

    // withCurtain: false = at once, without the fade (session start, before a suspend)
    function lock(withCurtain = true) {
        if (Config.options.lock.useHyprlock) {
            Quickshell.execDetached(["bash", "-c", "pidof hyprlock || hyprlock"]);
            return;
        }
        const what = Logic.onLockRequest(GlobalStates.screenLocked, GlobalStates.screenUnlocking, root.asked || root.held);
        if (what === "relock") lockContext.beginLock(); // asked to lock while the lock was leaving: it stays
        if (what !== "lock") return;
        root.earlyText = "";
        root.earlyEnter = false;
        root.keyLost = false;
        root.curtainFull = false;
        root.drawn = false;
        Quickshell.execDetached([root.guard, ...(withCurtain ? [] : ["--cover"])]); // its own process: it goes on when this one stands still
        GlobalStates.lockRevealed = false; // the lock UI rises in once its scene is there
        if (!withCurtain) { root.engage(); return; }
        root.curtainKilled = false;
        root.curtainShown = true;
        curtainLockTimer.restart();
    }

    // The session is locked already, but not by this shell: the last one died, or the guard's stand-in was up.
    property bool waiting: false
    function relock() {
        if (root.held) return;
        root.waiting = false;
        GlobalStates.lockRevealed = false;
        root.engage();
    }

    // ---- NexusOS lock curtain ------------------------------------------------
    property bool curtainShown: false
    // Failsafe: while unlocked the curtain may only be up for a lock that is starting (or the 1.5 s
    // QA preview). Anything else (a stuck fade, a lost timer) is unmapped within 2 s.
    property bool curtainKilled: false
    property bool curtainUp: false // any curtain window still mapped (set by the windows)
    Timer {
        running: root.curtainUp && !root.held && !GlobalStates.screenLocked && !curtainLockTimer.running && !curtainPreviewTimer.running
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
        onTriggered: root.engage()
    }
    Timer {   // the curtain is fully opaque on screen -> lock one frame later
        id: curtainShownTimer
        interval: 34
        onTriggered: {
            root.curtainFull = true;
            root.engage();
        }
    }
    Timer {   // the scene is there: it fades in, the lock UI rises in. The curtain is behind the lock now: gone at once
        id: curtainLiftTimer
        interval: 60
        onTriggered: { root.curtainShown = false; root.curtainKilled = true; GlobalStates.lockRevealed = true; root.freeKeys(); }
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
        function onSecureChanged() { root.liftWhenReady(); }
    }
    function liftWhenReady() { if (lock.secure && GlobalStates.screenLocked && !GlobalStates.lockRevealed) curtainLiftTimer.restart(); }
    Connections {
        target: GlobalStates
        function onScreenLockedChanged() {
            if (!GlobalStates.screenLocked) { root.curtainShown = false; GlobalStates.lockRevealed = true; }
            else root.liftWhenReady();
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
        function cover(): void { // before a suspend: Hyprland's "locked" then also means "nothing to see"
            root.lock(false);
        }
        function state(): string {
            return root.lockState;
        }
        function covered(): bool {
            return root.covered;
        }
        function recheck(): void { // the stand-in is gone: was it unlocked?
            root.recheck();
        }
        function isLocked(): bool {
            return root.held || GlobalStates.screenLocked;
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
        name: "lockKeyLost"
        description: "A key was pressed between Super+L and the lock screen (custom/lock.lua)"

        onPressed: {
            root.keyLost = true;
            if (GlobalStates.screenLocked) lockContext.incomplete = true;
        }
    }

    GlobalShortcut {
        name: "lockFocus"
        description: "Re-focuses the lock screen. This is because Hyprland after waking up for whatever reason"
            + "decides to keyboard-unfocus the lock screen"

        onPressed: {
            DateTime.refresh();
            lockContext.shouldReFocus();
            lockContext.wokeUp(); // (hypridle calls this after a suspend)
        }
    }

    Timer {
        id: desktopGateTimer
        running: GlobalStates.screenLocked && !GlobalStates.desktopGateOpen && root.sessionState !== ""
        interval: 600 // the lock is on screen: now the desktop panels may load
        onTriggered: GlobalStates.desktopGateOpen = true
    }

    // Is the session locked right now? Hyprland knows; our own notes may be older than the last lock or unlock.
    // No answer counts as locked.
    property string sessionState: "" // "" | locked | standin (the guard's own lock screen is up; -unsure: Hyprland did not say locked) | open
    // This shell has seen Hyprland locked with the stand-in up. "open" after that can only mean: the stand-in was given the
    // password (Hyprland ends a lock for nobody else, and this shell does not outlive its Hyprland). Never from a file.
    property bool standinHeld: false
    Process {
        id: askState
        running: true
        command: [root.guard, "--state"]
        stdout: StdioCollector { id: stateAnswer }
        onExited: { root.sessionState = Logic.sessionState(stateAnswer.text); root.initIfReady(); }
    }
    Timer { // (it gives up by itself after 2 s; this is for a guard that is missing or hangs)
        running: root.sessionState === ""
        interval: 4000
        onTriggered: { root.sessionState = "locked"; root.initIfReady(); }
    }
    Timer { // the stand-in keeps the screen until the password; look for ourselves in case it is gone
        running: root.waiting
        interval: 5000
        repeat: true
        onTriggered: root.recheck()
    }

    function recheck() { if (root.waiting) { root.initDone = false; askState.running = true; } }

    property bool initDone: false
    function initIfReady() {
        if (root.initDone || !Config.ready || !Persistent.ready || root.sessionState === "") return;
        root.initDone = true;
        // NexusOS: lock at session start (boot autologin), and re-lock if the
        // shell was restarted while the screen was locked.
        const what = Logic.atStart(root.sessionState, Persistent.isNewHyprlandInstance && !root.standinHeld, Config.options.lock.launchOnStartup, Persistent.states.screenLocked);
        console.info(`[LockScreen] start: session ${root.sessionState} -> ${what}`);
        if (what === "wait") { root.waiting = true; if (root.sessionState === "standin") root.standinHeld = true; return; }
        root.waiting = false;
        if (what === "open") {
            Persistent.states.screenLocked = false; // (the shell that wrote it died locked: the next login would lock once more)
            GlobalStates.desktopGateOpen = true;
            // only the chat keys are in it: without AI, a keyring that the login did not unlock must not ask for a password
            if (Config.options.policies.ai !== 0) KeyringStorage.fetchKeyringData();
            return;
        }
        root.restoredFailures = Logic.restoredFailures(Persistent.states.screenLocked,
            Persistent.states.lockFingerFailures, lockContext.fingerMaxFailures);
        if (what === "relock") root.relock(); else root.lock(false); // the desktop panels load once that lock is on screen
    }
    Component.onCompleted: {
        // hyprland/general.lua says the same from the next login on; this session may still have the old value
        Quickshell.execDetached(["hyprctl", "eval", "hl.config({ misc = { session_lock_xray = false } })"]);
        root.initIfReady();
    }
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
