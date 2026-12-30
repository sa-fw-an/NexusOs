import QtQuick
import QtQuick.Layouts
import QtQuick.Window
import qs.modules.common.effects
import qs
import qs.services
import qs.services.session
import qs.modules.common
import qs.modules.common.motion
import qs.modules.common.widgets
import qs.modules.common.widgets.shake
import qs.modules.common.functions
import qs.modules.common.panels.lock
import qs.services.core
import qs.services.lockkeys
import Quickshell
import Quickshell.Services.SystemTray
import Quickshell.Services.Mpris

/**
 * NexusOS lock screen UI, one per output, drawn over the desktop layer's lock scene (blurred
 * wallpaper + centred cookie clock + "Locked" pill, modules/ii/background).
 *   - the screen with keyboard focus gets the password UI (toolbars, glance chips, now playing);
 *     the others only the wordmark (+ the privacy chip). Typing works on any of them: the text is
 *     shared through the LockContext.
 *   - motion: rises in (staggered) when the curtain lifts (GlobalStates.lockRevealed), scales/fades
 *     up and away on success (GlobalStates.screenUnlocking) before the release.
 *   - cost: after 20 s without input the fingerprint stops its ring/breathing ("calm"); nothing
 *     else animates except the clock's second hand (desktop layer).
 *   - preview: a design preview in an ordinary layer window (LockScreen `lock preview on`). It can
 *     never submit a password or run a power action; Esc closes it.
 */
MouseArea {
    id: root
    required property LockContext context
    readonly property bool requirePasswordToPower: Config.options.lock.security.requirePasswordToPower

    property string screenName: ""
    property bool preview: false
    // idle | awake | typing | busy | fail | fingerfail | fingerretry | success | enter | media | charging | rdp | all | lockout | armed | caps
    property string previewState: "idle"
    signal previewCloseRequested()

    // ---- what is shown (real state, or the preview's fake one) -----------------------------
    readonly property bool releasing: root.preview ? root.previewReleasing : GlobalStates.screenUnlocking
    property bool previewReleasing: false
    property bool fingerSuccessLatched: false
    Connections {
        target: root.context
        function onFingerStateChanged() {
            if (root.context.fingerState === "success") root.fingerSuccessLatched = true;
        }
    }
    readonly property string fpState: root.preview
        ? (root.previewState === "success" ? "success" : "scanning")
        : (root.releasing && root.fingerSuccessLatched ? "success" : root.context.fingerState)
    readonly property int textLength: root.preview ? (root.previewState === "typing" ? 7 : 0) : root.context.currentText.length
    readonly property bool unlockFailed: root.preview ? root.previewState === "fail" : GlobalStates.screenUnlockFailed
    readonly property bool busy: !root.preview && root.context.unlockInProgress
    readonly property bool fakeCharging: root.preview && (root.previewState === "charging" || root.previewState === "all")
    readonly property var fakeMedia: root.preview && (root.previewState === "media" || root.previewState === "all")
        && !MprisController.activePlayer ? { title: "Midnight City", artist: "M83", playing: true } : null
    readonly property bool showMedia: (Config.options.lock.widgets?.media ?? true)
        && (root.fakeMedia !== null || (MprisController.activePlayer && MprisController.activePlayer.playbackState !== MprisPlaybackState.Stopped))
    readonly property var fakeGlance: !root.preview ? null
        : root.previewState === "rdp" ? { rdp: 1, ssh: 1, notifications: 0 }
        : root.previewState === "all" ? { rdp: 1, ssh: 0, notifications: 3, weather: { temp: "18°C", icon: "partly_cloudy_day", text: Translation.tr("Partly cloudy") } }
        : null

    // (referenced here so the shell's module scanner registers the singleton for LockGlance.qml,
    // which is loaded by path)
    readonly property int remoteSessionCount: RemoteSessions.rdp + RemoteSessions.ssh

    // ---- which screen gets the password UI -----------------------------------------------
    readonly property bool focusScreenKnown: GlobalStates.lockFocusScreen !== ""
        && Quickshell.screens.some(s => s.name === GlobalStates.lockFocusScreen)
    readonly property bool interactive: root.preview || root.screenName === ""
        || (root.focusScreenKnown ? GlobalStates.lockFocusScreen === root.screenName : ActiveScreen.name === root.screenName)
    function claimFocus() {
        if (!root.preview && root.screenName !== "" && GlobalStates.lockFocusScreen !== root.screenName)
            GlobalStates.lockFocusScreen = root.screenName;
    }
    Window.onActiveChanged: if (root.Window.active) root.claimFocus()

    // Force focus on entry (the power menu keeps it while open)
    function forceFieldFocus() {
        if (root.busy) { nextInput.forceActiveFocus(); return; } // (the field is off: the release of Enter sent the next letters nowhere)
        if (root.powerMenuOpen) powerMenu.forceActiveFocus();
        else passwordBox.forceActiveFocus();
    }
    Connections {
        target: context
        function onShouldReFocus() {
            if (!root.preview) forceFieldFocus();
        }
    }
    hoverEnabled: true
    acceptedButtons: Qt.LeftButton
    property bool pointerSeen: false // the first report only says where the pointer lies, nobody moved it
    function pointerHere(pressed) {
        if (pressed || root.pointerSeen) root.wake();
        root.pointerSeen = true;
        root.claimFocus();
        if (pressed) root.powerMenuOpen = false; // a click outside the menu closes it
        forceFieldFocus();
    }
    onPressed: root.pointerHere(true)
    onPositionChanged: root.pointerHere(false)

    // ---- the face of the current desktop setup (setups/README.md, "Lock screen") -----------
    // It only draws. The password field below is hidden then, but stays the one that has the keys, and everything else in
    // this file goes on as it is. `plain`: there is none, or it did not work; this file shows its own.
    readonly property bool plain: faceHost.status === "none"
    readonly property bool fingerShown: root.preview || root.context.fingerprintEnabled
    property bool resting: true // nobody touched anything yet, or for a while
    LockFaceHost {
        id: faceHost
        anchors.fill: parent
        z: 2
        ui: root
        glance: glanceLoader.item
        prompt: passwordBox.placeholderText
        alarm: passwordBox.badNews
        wrong: passwordBox.errorShown
        lockedOut: passwordBox.lockedOut
        action: ({ [LockContext.ActionEnum.Poweroff]: "shutdown", [LockContext.ActionEnum.Reboot]: "restart", [LockContext.ActionEnum.RebootFirmware]: "firmware" })[passwordBox.armedAction] ?? ""
        powerFocus: powerButton.visualFocus
        onSubmit: confirmButton.clicked()
        onOpenPower: powerButton.clicked()
        onStatusChanged: if (root.revealed) root.startEnter()
    }

    // ---- calm: stop the fingerprint's ring/breathing after a while without input ----------
    property bool calm: false
    function wake() {
        root.calm = false;
        root.resting = false;
        calmTimer.restart();
        root.hintShown = false;
        hintTimer.restart();
        if (!root.preview) root.context.someoneIsHere();
    }

    // ---- hint (where the desktop clock's old "Locked" pill was): after 5 s without input, say
    // how to get in, then fade after 4 s. Once per quiet spell; any input re-arms it.
    property bool hintShown: false
    readonly property bool hintFinger: root.preview || (root.context.fingerprintEnabled && root.context.fingerState !== "lockedOut")
    readonly property string hintText: root.hintFinger ? Translation.tr("Touch the sensor or type your password") : Translation.tr("Type your password")
    Timer {
        id: hintTimer
        interval: 5000
        running: true
        onTriggered: if (root.interactive && root.textLength === 0 && !root.releasing && !passwordBox.lockedOut) { root.hintShown = true; hintHide.restart(); }
    }
    Timer {
        id: hintHide
        interval: 4000
        onTriggered: root.hintShown = false
    }
    Timer {
        id: calmTimer
        interval: 20000
        running: true
        onTriggered: { root.calm = true; root.resting = true; }
    }

    // Fingerprint feedback: a rejected finger shakes the glyph and shows the tries left
    // in the password field's placeholder for a moment (no extra layout).
    property string fingerNotice: ""
    property bool fingerNoticeIsError: false
    // Caps Lock warning (noctalia LockScreenPanel + LockKeysService); the key binds keep LockKeys current
    readonly property bool capsOn: root.preview ? root.previewState === "caps" : LockKeys.capsLock
    Timer {
        id: fingerNoticeTimer
        interval: 2600
        onTriggered: { root.fingerNotice = ""; root.fingerNoticeIsError = false; }
    }
    function showFingerRetry() { // a bad read: calm, no shake, no try lost
        root.fingerNoticeIsError = false;
        root.fingerNotice = Translation.tr("Touch again and hold");
        fingerNoticeTimer.restart();
        root.Accessible.announce(root.fingerNotice);
    }
    function showFingerFail(left) {
        faceHost.given.fingerRefused();
        if (fingerprintLoader.item) fingerprintLoader.item.fail();
        if (left <= 0) {
            root.fingerNoticeIsError = false;
            root.fingerNotice = "";
            root.forceFieldFocus();
            return;
        }
        const tries = left === 1 ? Translation.tr("1 try left") : Translation.tr("%1 tries left").arg(left);
        root.fingerNoticeIsError = true;
        root.fingerNotice = Translation.tr("Not recognised") + " · " + tries;
        fingerNoticeTimer.restart();
        root.Accessible.announce(root.fingerNotice);
    }
    Connections {
        target: root.context
        enabled: !root.preview
        function onFingerFailed() {
            root.wake();
            root.showFingerFail(root.context.fingerTriesLeft);
        }
        function onFingerRetry() {
            root.wake();
            root.showFingerRetry();
        }
    }

    // ---- motion: staggered rise-in, then up-and-away on success ---------------------------
    // durations follow the shared motion scale (Appearance.animation.motion; reduce motion = no choreography)
    readonly property bool animationsOn: (Config.options.lock.animations ?? true) && !Appearance.reduceMotion
    readonly property int stagger: Appearance.animation.motion.scaled(45)
    readonly property int riseMs: Math.max(60, Appearance.animation.motion.scaled(300))
    property real enterT: 0 // 0..1 over riseMs + 4 * stagger
    property real exitT: 0  // 0..1 over exitMs
    readonly property int exitMs: Math.max(60, Appearance.animation.motion.scaled(220)) // >= 60: exitOf() divides by exitMs - 48
    NumberAnimation {
        id: enterAnim
        target: root
        property: "enterT"
        from: 0
        to: 1
        duration: root.riseMs + 4 * root.stagger
    }
    NumberAnimation {
        id: exitAnim
        target: root
        property: "exitT"
        to: 1
        duration: root.exitMs
    }
    function startEnter() {
        if (faceHost.status === "wait" || enterAnim.running || root.enterT >= 1) return;
        if (!root.animationsOn) { root.enterT = 1; return; }
        enterAnim.restart();
    }
    readonly property bool revealed: GlobalStates.lockRevealed
    onRevealedChanged: if (revealed) root.startEnter()
    Timer { // never leave the UI invisible (the curtain failed to report, etc.)
        interval: 1500
        running: root.enterT < 1 && !enterAnim.running
        onTriggered: root.startEnter()
    }
    onReleasingChanged: {
        if (releasing) {
            enterAnim.complete();
            root.enterT = 1;
            if (root.animationsOn) exitAnim.restart(); else root.exitT = 1;
        } else {
            exitAnim.stop();
            root.exitT = 0;
            root.fingerSuccessLatched = false;
        }
    }
    // progress of the k-th element (0 = first in): emphasized-decelerate style ease
    function enterOf(k) {
        const total = root.riseMs + 4 * root.stagger;
        const x = Math.max(0, Math.min(1, (root.enterT * total - k * root.stagger) / root.riseMs));
        return 1 - Math.pow(1 - x, 4);
    }
    function exitOf(k) { // accelerate out, the lowest elements leave first (slight reverse stagger)
        const x = Math.max(0, Math.min(1, (root.exitT * root.exitMs - (4 - k) * 12) / (root.exitMs - 48)));
        return x * x;
    }
    // A matched finger: the check stays readable for the first half of the exit, inside the same 220 ms
    readonly property bool fingerExit: root.fpState === "success" && root.releasing
    readonly property real islandExit: root.fingerExit ? Math.max(0, (root.exitOf(3) - 0.35) / 0.65) : root.exitOf(3)
    function riseY(k) { return 20 * (1 - root.enterOf(k)) - 28 * root.exitOf(k); }

    // Init
    Component.onCompleted: {
        forceFieldFocus();
        if (root.Window.active) root.claimFocus();
        if (root.revealed) root.startEnter();
    }

    // Key presses
    property bool ctrlHeld: false
    Keys.onPressed: event => {
        root.wake();
        if (root.preview) {
            if (event.key === Qt.Key_Escape) root.previewCloseRequested();
            event.accepted = true;
            return;
        }
        root.context.resetClearTimer();
        if (root.busy) { nextInput.forceActiveFocus(); return; }
        if (event.key === Qt.Key_Control) {
            root.ctrlHeld = true;
        }
        if (event.key === Qt.Key_Escape) { // Esc clears; on an empty field it backs out of "password to restart"
            if (root.context.currentText.length === 0 && root.context.targetAction !== LockContext.ActionEnum.Unlock)
                root.context.resetTargetAction();
            root.context.currentText = "";
        }
        forceFieldFocus();
    }
    Keys.onReleased: event => {
        if (root.preview) return;
        if (event.key === Qt.Key_Control) {
            root.ctrlHeld = false;
        }
        // (the release of the Tab that moved focus to the power button must not pull it back to the field)
        if (!powerButton.activeFocus) forceFieldFocus();
    }

    // ---- the scene: clock and "Locked" pill on the blurred wallpaper (the lock surface has the wallpaper already) ----
    LockPreviewScene {
        anchors.fill: parent
        backdrop: root.preview
        clockShown: root.plain
        opacity: root.preview || root.revealed ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } } // motion-lint: ignore (as the lock curtain)
        z: -1
    }

    // ---- the wordmark, small above the clock ------------------------------------------------
    readonly property real clockCenterY: height / 2 - 24 // the desktop layer centres clock + pill
    Item {
        id: wordmark
        // Pixel-exact like the boot wordmark: the 75 x 17 cell grid, one cell = `cell` device pixels
        // (an integer), scaled nearest-neighbour, placed on whole device pixels.
        readonly property real dpr: root.Window.window?.devicePixelRatio ?? 1
        readonly property int cell: Math.max(2, Math.round(3 * dpr))
        visible: root.plain && (Config.options.lock.showWordmark ?? true)
        width: 75 * cell / dpr
        height: 17 * cell / dpr
        x: Math.round((root.width - width) / 2 * dpr) / dpr
        y: Math.round(((Config.options.lock.centerClock ?? true) ? root.clockCenterY - 115 - 24 - height : 48) * dpr) / dpr
        opacity: root.enterOf(0) * (1 - root.exitOf(0)) * 0.92
        scale: (0.96 + 0.04 * root.enterOf(0)) * (1 + 0.05 * root.exitOf(0))
        transform: Translate { y: root.riseY(0) }
        Image {
            id: wordmarkImg
            anchors.fill: parent
            source: Quickshell.shellPath("assets/images/nexusos-wordmark-cells.png") // 1 px per cell
            fillMode: Image.Stretch
            smooth: false
            mipmap: false
            visible: false
        }
        ColorOverlay {
            anchors.fill: parent
            source: wordmarkImg
            color: Appearance.colors.colOnLayer0
            smooth: false
        }
    }

    Row {
        id: hint
        anchors.horizontalCenter: parent.horizontalCenter
        y: root.clockCenterY + 115 + 16
        spacing: Appearance.spacing.s
        opacity: (root.hintShown && root.plain && root.interactive && root.textLength === 0 && !root.releasing && !passwordBox.lockedOut ? 0.85 : 0) * root.enterOf(1)
        visible: opacity > 0
        Behavior on opacity { Anim { type: Anim.EmphasizedDecel; baseDuration: 300 } }
        MaterialSymbol {
            anchors.verticalCenter: parent.verticalCenter
            text: root.hintFinger ? "fingerprint" : "keyboard"
            iconSize: 20
            color: Appearance.colors.colOnLayer0
        }
        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            text: root.hintText
            font.pixelSize: Appearance.font.pixelSize.normal
            color: Appearance.colors.colOnLayer0
            style: Text.Raised
            styleColor: Appearance.colors.colShadow
        }
    }

    // ---- volume / brightness feedback while locked ---------------------------------------
    // The volume and brightness keys work on the lock screen (keybinds.lua `locked = true`), but the OSD is a
    // layer surface under the session lock and the island hides, so nothing showed what a key did. GNOME Shell
    // shows its OSD over the lock screen; the same value OSD is drawn here, at the top of the password screen.
    property string lockOsdKind: ""
    Timer { id: lockOsdHide; interval: Config.options.osd.timeout; onTriggered: root.lockOsdKind = "" }
    function showLockOsd(kind) {
        if (root.preview || !root.interactive || !GlobalStates.screenLocked) return;
        root.lockOsdKind = kind;
        lockOsdHide.restart();
    }
    Connections {
        target: Audio.sink?.audio ?? null
        function onVolumeChanged() { if (Audio.ready) root.showLockOsd("volume"); }
        function onMutedChanged() { if (Audio.ready) root.showLockOsd("volume"); }
    }
    Connections {
        target: Brightness
        function onBrightnessChanged() { root.showLockOsd("brightness"); }
    }
    Loader {
        id: lockOsd
        readonly property string kind: root.preview && root.previewState === "volume" ? "volume" : root.lockOsdKind
        active: kind !== ""
        anchors.horizontalCenter: parent.horizontalCenter
        y: 32
        z: 5
        source: kind === "brightness" ? "../onScreenDisplay/indicators/BrightnessIndicator.qml"
            : kind === "volume" ? "../onScreenDisplay/indicators/VolumeIndicator.qml" : ""
    }

    // ---- glance chips under the clock (and the hint) --------------------------------------
    Loader {
        id: glanceLoader
        anchors.horizontalCenter: parent.horizontalCenter
        y: (Config.options.lock.centerClock ?? true) ? root.clockCenterY + 115 + 10 + 36 + 28 : wordmark.y + wordmark.height + 16
        source: "LockGlance.qml"
        visible: root.plain
        onLoaded: {
            item.fake = Qt.binding(() => root.fakeGlance);
            item.full = Qt.binding(() => root.interactive);
        }
        opacity: root.enterOf(1) * (1 - root.exitOf(1))
        scale: (0.96 + 0.04 * root.enterOf(1)) * (1 + 0.05 * root.exitOf(1))
        transform: Translate { y: root.riseY(1) }
    }

    // ---- now playing, above the toolbars (password screen only) -----------------------------
    Loader {
        id: mediaLoader
        anchors {
            horizontalCenter: parent.horizontalCenter
            bottom: mainIsland.top
            bottomMargin: Appearance.spacing.l
        }
        active: root.showMedia && root.plain
        width: mainIsland.width // edges line up with the password toolbar
        source: "LockMediaCard.qml"
        onLoaded: item.fake = Qt.binding(() => root.fakeMedia)
        visible: opacity > 0
        opacity: root.enterOf(2) * (1 - root.exitOf(2)) * (root.interactive ? 1 : 0)
        Behavior on opacity { enabled: !enterAnim.running && !exitAnim.running; Anim { type: Anim.DefaultEffects; baseDuration: 200 } }
        scale: (0.96 + 0.04 * root.enterOf(2)) * (1 + 0.05 * root.exitOf(2))
        transform: Translate { y: root.riseY(2) }
    }

    // ---- toolbars (password screen only; kept focusable on the others so typing still works) -
    readonly property real toolbarScale: (0.96 + 0.04 * root.enterOf(3)) * (1 + 0.05 * root.exitOf(3))
    property real interactiveFade: root.interactive && root.plain ? 1 : 0
    Behavior on interactiveFade { Anim { type: Anim.DefaultEffects; baseDuration: 200 } }

    // Main toolbar: password box
    Toolbar {
        id: mainIsland
        anchors {
            horizontalCenter: parent.horizontalCenter
            bottom: parent.bottom
            bottomMargin: Appearance.spacing.l
        }
        scale: root.toolbarScale
        opacity: root.enterOf(3) * (1 - root.islandExit) * root.interactiveFade
        transform: Translate { y: root.riseY(3) }

        // Fingerprint: listens / matched / rejected / out of tries (LockContext.fingerState)
        Loader {
            id: fingerprintLoader
            Layout.leftMargin: Appearance.spacing.xs
            Layout.rightMargin: Appearance.spacing.xxs
            Layout.alignment: Qt.AlignVCenter
            active: root.fingerShown
            visible: active

            sourceComponent: FingerprintIndicator {
                size: 40
                iconSize: Appearance.font.pixelSize.gigantic
                fpState: root.fpState
                animate: !root.calm && root.plain
            }
        }

        ToolbarTextField {
            id: passwordBox
            Layout.rightMargin: -Layout.leftMargin
            transform: Translate { id: fieldShake }
            implicitWidth: 236 // fits the fingerprint notices without resizing
            // wrong password: same language as a rejected finger (shake + error-tinted message)
            property bool errorShown: false
            readonly property bool lockedOut: root.preview ? root.previewState === "lockout" : root.context.failureReason === "lockedOut"
            readonly property int lockoutMinutes: root.preview ? 10 : root.context.lockoutMinutes
            readonly property int armedAction: root.preview ? (root.previewState === "armed" ? LockContext.ActionEnum.Reboot : LockContext.ActionEnum.Unlock)
                : root.context.targetAction
            placeholderText: root.textLength > 0 ? ""
                : passwordBox.lockedOut ? (passwordBox.lockoutMinutes > 0
                    ? Translation.tr("Too many tries · wait %1 min").arg(passwordBox.lockoutMinutes) : Translation.tr("Too many tries · wait a few minutes"))
                : passwordBox.errorShown ? (root.capsOn ? Translation.tr("Incorrect password · Caps Lock is on") : Translation.tr("Incorrect password"))
                : root.leaveNotice !== "" ? root.leaveNotice
                : passwordBox.armedAction === LockContext.ActionEnum.Poweroff ? Translation.tr("Password to shut down")
                : passwordBox.armedAction === LockContext.ActionEnum.Reboot ? Translation.tr("Password to restart")
                : passwordBox.armedAction === LockContext.ActionEnum.RebootFirmware ? Translation.tr("Password to restart to firmware")
                : root.capsOn ? Translation.tr("Caps Lock is on")
                : root.fingerNotice.length > 0 ? root.fingerNotice
                : (!root.preview && root.context.fingerState === "lockedOut") ? Translation.tr("Use your password")
                : Translation.tr("Enter password")
            readonly property bool badNews: passwordBox.errorShown || passwordBox.lockedOut || root.leaveNotice !== "" || root.fingerNoticeIsError
            placeholderTextColor: passwordBox.badNews
                ? Appearance.colors.colError : Appearance.colors.colSubtext
            colBackground: passwordBox.errorShown ? Qt.tint(Appearance.colors.colLayer1, Qt.alpha(Appearance.colors.colError, 0.14)) : Appearance.colors.colLayer1
            Behavior on colBackground { CAnim { baseDuration: 160 } }

            // Style
            clip: true
            font.pixelSize: Appearance.font.pixelSize.small
            selectedTextColor: materialShapeChars ? "transparent" : Appearance.colors.colOnSecondaryContainer
            selectionColor: materialShapeChars ? "transparent" : Appearance.colors.colSecondaryContainer

            // Password (the preview is read-only and never submits)
            enabled: !root.busy
            readOnly: root.preview || root.releasing
            echoMode: TextInput.Password
            inputMethodHints: Qt.ImhSensitiveData

            // Synchronizing (across monitors) and unlocking
            Component.onCompleted: if (!root.preview) text = root.context.currentText // typed before this field existed
            onTextChanged: if (!root.preview) root.context.currentText = this.text
            onAccepted: {
                if (root.preview || root.releasing) return;
                root.context.tryUnlock(ctrlHeld);
            }
            Connections {
                target: root.context
                enabled: !root.preview
                function onCurrentTextChanged() {
                    passwordBox.text = root.context.currentText;
                }
            }

            Keys.onPressed: event => {
                root.wake();
                if (!root.preview) root.context.resetClearTimer();
            }

            layer.enabled: true
            layer.effect: OpacityMask {
                maskSource: Rectangle {
                    width: passwordBox.width - 8
                    height: passwordBox.height
                    radius: height / 2
                }
            }

            // Caps Lock glyph at the end of the field
            rightPadding: root.capsOn ? 34 : leftPadding
            MaterialSymbol {
                visible: root.capsOn
                anchors.right: parent.right
                anchors.rightMargin: Appearance.spacing.m
                anchors.verticalCenter: parent.verticalCenter
                text: "keyboard_capslock"
                iconSize: 18
                color: Appearance.colors.colError
            }

            // The dots are drawn here, not by the text field
            property bool materialShapeChars: Config.options.lock.materialShapeChars
            color: ColorUtils.transparentize(Appearance.colors.colOnLayer1, materialShapeChars ? 1 : 0)
            Loader {
                active: passwordBox.materialShapeChars
                anchors {
                    fill: parent
                    leftMargin: passwordBox.padding
                    rightMargin: passwordBox.rightPadding
                }
                sourceComponent: PasswordChars {
                    length: root.textLength
                    selectionStart: passwordBox.selectionStart
                    selectionEnd: passwordBox.selectionEnd
                    cursorPosition: root.preview ? root.textLength : passwordBox.cursorPosition
                }
            }
        }

        ToolbarButton {
            id: confirmButton
            implicitWidth: height
            toggled: true
            enabled: !root.busy || root.releasing
            colBackgroundToggled: Appearance.colors.colPrimary

            onClicked: {
                if (root.preview || root.releasing) return;
                root.context.tryUnlock(root.ctrlHeld); // as Enter: the icon says so
            }

            contentItem: MaterialSymbol {
                anchors.centerIn: parent
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                iconSize: 24
                animateChange: true
                text: {
                    if (root.releasing) return "check";
                    const action = root.preview ? LockContext.ActionEnum.Unlock : root.context.targetAction;
                    if (action === LockContext.ActionEnum.Unlock) {
                        return root.ctrlHeld ? "coffee" : "arrow_right_alt";
                    } else if (action === LockContext.ActionEnum.Poweroff) {
                        return "power_settings_new";
                    } else if (action === LockContext.ActionEnum.Reboot) {
                        return "restart_alt";
                    } else if (action === LockContext.ActionEnum.RebootFirmware) {
                        return "memory";
                    }
                }
                color: confirmButton.enabled ? Appearance.colors.colOnPrimary : Appearance.colors.colSubtext
            }
        }
    }

    // A wrong password: the field shakes exactly like a rejected finger (Shake), turns error-tinted and says so
    // for 1.4 s (FingerprintIndicator's failHoldMs).
    Shake { id: fieldShakeAnim; target: fieldShake }
    Timer {
        id: errorHold
        interval: 1400
        onTriggered: passwordBox.errorShown = false
    }
    // While a password is checked the field is off. What is typed then is the next entry (LockContext.takeNext): dropped
    // letters made a right password a wrong try.
    TextInput {
        id: nextInput
        opacity: 0
        width: 1
        enabled: root.busy
        echoMode: TextInput.NoEcho
        inputMethodHints: Qt.ImhSensitiveData
        onEnabledChanged: { text = enabled ? root.context.nextText : ""; if (enabled) forceActiveFocus(); else if (!root.preview) root.forceFieldFocus(); }
        onTextChanged: if (enabled) root.context.nextText = text
        onAccepted: { root.context.queueNext(); clear(); }
        Keys.onEscapePressed: { root.context.nextEntries = []; clear(); }
    }
    function showPasswordFail() {
        root.forceFieldFocus(); // the field was disabled while PAM checked: that dropped its focus
        passwordBox.errorShown = true;
        errorHold.restart();
        fieldShakeAnim.play();
        faceHost.given.refused();
    }
    Connections {
        target: GlobalStates
        enabled: !root.preview
        function onScreenUnlockFailedChanged() {
            if (GlobalStates.screenUnlockFailed) { root.wake(); root.showPasswordFail(); }
        }
    }
    Connections {
        target: root.context
        enabled: !root.preview
        function onCurrentTextChanged() {
            if (root.context.currentText.length > 0) { passwordBox.errorShown = false; errorHold.stop(); }
        }
    }

    // Preview states that are events (shake, success) replay whenever they are chosen
    onPreviewStateChanged: root.applyPreviewState()
    function applyPreviewState() {
        if (!root.preview) return;
        previewReplay.stop();
        root.previewReleasing = false;
        passwordBox.errorShown = false;
        root.resting = root.previewState === "idle";
        root.fingerNotice = "";
        root.fingerNoticeIsError = false;
        if (root.previewState === "fail") root.showPasswordFail();
        else if (root.previewState === "fingerfail") root.showFingerFail(3);
        else if (root.previewState === "fingerretry") root.showFingerRetry();
        else if (root.previewState === "success") { root.previewReleasing = true; previewReplay.restart(); }
        else if (root.previewState === "enter") root.replayEnter();
    }
    Timer { // the preview comes back (rises in again) so the cycle can be watched repeatedly
        id: previewReplay
        interval: 1400
        onTriggered: {
            if (root.previewState !== "success") return;
            root.previewReleasing = false;
            root.enterT = 0;
            root.startEnter();
        }
    }
    function replayEnter() { // `lock previewState enter`
        root.enterT = 0;
        previewEnterDelay.restart();
    }
    Timer { // let the preview window map before the rise-in starts
        id: previewEnterDelay
        interval: 150
        onTriggered: root.startEnter()
    }

    // Left toolbar
    Toolbar {
        id: leftIsland
        anchors {
            right: mainIsland.left
            top: mainIsland.top
            bottom: mainIsland.bottom
            rightMargin: Appearance.spacing.s
        }
        scale: root.toolbarScale
        opacity: root.enterOf(4) * (1 - root.exitOf(4)) * root.interactiveFade
        transform: Translate { y: root.riseY(4) }

        // Username
        IconAndTextPair {
            Layout.leftMargin: Appearance.spacing.s
            icon: "account_circle"
            text: SystemInfo.username
        }

        // Keyboard layout (Xkb)
        Loader {
            Layout.rightMargin: Appearance.spacing.s
            Layout.fillHeight: true

            active: true
            visible: active

            sourceComponent: Row {
                spacing: Appearance.spacing.s

                MaterialSymbol {
                    id: keyboardIcon
                    anchors.verticalCenter: parent.verticalCenter
                    fill: 1
                    text: "keyboard_alt"
                    iconSize: Appearance.font.pixelSize.huge
                    color: Appearance.colors.colOnSurfaceVariant
                }
                Loader {
                    anchors.verticalCenter: parent.verticalCenter
                    sourceComponent: StyledText {
                        // (Win11 "ENG US", GNOME "en"): the layout in capitals ("US"), as in the bar
                        text: HyprlandXkb.currentLayoutCode.split(":").map(l => l.split("-")[0].slice(0, 4).toUpperCase()).join(" ")
                        color: Appearance.colors.colOnSurfaceVariant
                        animateChange: true
                    }
                }
            }
        }

        // Keyboard layout (Fcitx). Loaded by path: the bar module can never break the lock screen.
        Loader {
            Layout.rightMargin: item?.visible ? 10 : 0
            Layout.alignment: Qt.AlignVCenter
            visible: item?.visible ?? false
            active: SystemTray.items.values.some(i => i.id == "Fcitx")
            source: Quickshell.shellPath("modules/ii/bar/SysTray.qml")
            onLoaded: {
                item.showSeparator = false;
                item.showOverflowMenu = false;
                item.pinnedItems = Qt.binding(() => SystemTray.items.values.filter(i => i.id == "Fcitx"));
            }
        }
    }

    // Right toolbar
    Toolbar {
        id: rightIsland
        anchors {
            left: mainIsland.right
            top: mainIsland.top
            bottom: mainIsland.bottom
            leftMargin: Appearance.spacing.s
        }

        scale: root.toolbarScale
        opacity: root.enterOf(4) * (1 - root.exitOf(4)) * root.interactiveFade
        transform: Translate { y: root.riseY(4) }

        // Battery: the bolt while charging (accent), error tint when low
        IconAndTextPair {
            readonly property bool charging: root.fakeCharging || Battery.isCharging
            visible: (Config.options.lock.widgets?.battery ?? true) && (Battery.available || root.fakeCharging)
            icon: charging ? "bolt" : Battery.onAc ? "power" : Icons.getBatteryIcon(Math.round(Battery.percentage * 100)) // plugged in and full = plug
            text: (root.fakeCharging ? 76 : Math.round(Battery.percentage * 100)) + "%"
            color: charging ? Appearance.colors.colPrimary
                : (Battery.isLow && !Battery.onAc ? Appearance.colors.colError : Appearance.colors.colOnSurfaceVariant)
        }

        IconToolbarButton {
            id: powerButton
            activeFocusOnTab: true // Tab reaches the power popover
            // the keyboard focus ring is RippleButton's FocusRing (visualFocus: Tab only, not on click)
            text: "power_settings_new"
            toggled: root.powerMenuOpen || (!root.preview && root.context.targetAction !== LockContext.ActionEnum.Unlock)
            onClicked: {
                if (!root.preview && root.context.targetAction !== LockContext.ActionEnum.Unlock && !root.powerMenuOpen) {
                    root.context.resetTargetAction(); // back out of "enter password to restart"
                    root.forceFieldFocus();
                    return;
                }
                root.powerMenuOpen = !root.powerMenuOpen;
            }
        }
    }

    // Restart or shut down with unsaved work: it does not happen (sessionScreen/SessionScreen.qml), and this says why.
    property string leaveNotice: ""
    Connections {
        target: EndSession
        enabled: !root.preview
        function onWaitingChanged() {
            if (!EndSession.waiting || !GlobalStates.screenLocked) return;
            root.leaveNotice = EndSession.installing ? Translation.tr("Installing · try again later")
                : EndSession.unknown ? Translation.tr("Not certain that all is saved · unlock first") : Translation.tr("Unsaved work · unlock first");
            leaveNoticeTimer.restart();
        }
    }
    Timer { id: leaveNoticeTimer; interval: 15000; onTriggered: root.leaveNotice = "" }

    // ---- Power menu (one button -> popover above it) -----------------------
    property bool powerMenuOpen: false
    property alias powerMenuCard: powerMenu
    onPowerMenuOpenChanged: {
        if (powerMenuOpen) { powerMenu.reset(); faceHost.locate(); }
        else powerMenu.cancel();
        forceFieldFocus();
    }
    onInteractiveChanged: if (!interactive) root.powerMenuOpen = false
    function runPowerAction(id) {
        root.powerMenuOpen = false;
        if (root.preview) return; // the preview never powers anything off
        const action = id === "shutdown" ? LockContext.ActionEnum.Poweroff
            : id === "restart" ? LockContext.ActionEnum.Reboot
            : id === "firmware" ? LockContext.ActionEnum.RebootFirmware : null;
        if (action === null) return;
        if (root.requirePasswordToPower) {   // confirm with the password (arrow button shows the action)
            root.context.targetAction = action;
            root.context.shouldReFocus();
        } else {
            root.context.unlocked(action);
        }
    }
    PowerMenu {
        id: powerMenu
        lockScreen: true
        readonly property rect over: root.plain ? Qt.rect(rightIsland.x, rightIsland.y, rightIsland.width, rightIsland.height) : faceHost.powerBox
        x: Math.max(Appearance.spacing.s, Math.min(root.width - Appearance.spacing.s, over.x + over.width) - width)
        y: over.y - height - Appearance.spacing.s
        z: 3
        width: 280
        visible: opacity > 0
        opacity: root.powerMenuOpen ? 1 : 0
        transform: Translate { y: root.powerMenuOpen ? 0 : 6; Behavior on y { Anim { type: Anim.EmphasizedDecel; baseDuration: 180 } } }
        Behavior on opacity { Anim { type: Anim.DefaultEffects; baseDuration: 160 } }
        onActivated: id => root.runPowerAction(id)
        onCloseRequested: root.powerMenuOpen = false
    }

    component IconAndTextPair: Row {
        id: pair
        required property string icon
        required property string text
        property color color: Appearance.colors.colOnSurfaceVariant

        spacing: Appearance.spacing.xs
        Layout.fillHeight: true
        Layout.leftMargin: Appearance.spacing.s
        Layout.rightMargin: Appearance.spacing.s

        MaterialSymbol {
            anchors.verticalCenter: parent.verticalCenter
            fill: 1
            text: pair.icon
            iconSize: Appearance.font.pixelSize.huge
            animateChange: true
            color: pair.color
        }
        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            text: pair.text
            color: pair.color
        }
    }
}
