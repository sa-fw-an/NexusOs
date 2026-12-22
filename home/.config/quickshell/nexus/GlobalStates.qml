import qs.modules.common
import qs.services
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
pragma Singleton
pragma ComponentBehavior: Bound

Singleton {
    id: root
    signal settingsRequested(string page) // open the Settings window (modules/settings/SettingsWindow.qml), "" = last page
    property bool barOpen: true
    // NexusOS: who hid the whole bar ("ipc" = a script/agent via `qs ipc call bar close|toggle`, "user" = a
    // shortcut) and when. nexus-smoke reopens a bar hidden via IPC after 2 min; a user-hidden bar stays hidden.
    property string barHiddenBy: ""
    property real barHiddenAt: 0
    function setBar(open: bool, source: string): void {
        if (!open && source === "ipc")
            console.warn("[Bar] whole bar hidden via IPC (bar close/toggle): use `bar open` to restore; nexus-smoke reopens it after 2 min");
        root.barHiddenBy = open ? "" : source;
        root.barHiddenAt = open ? 0 : Date.now();
        root.barOpen = open;
    }
    property bool crosshairOpen: false
    property bool sidebarLeftOpen: false
    property bool sidebarRightOpen: false
    property bool mediaControlsOpen: false
    property bool osdBrightnessOpen: false
    property bool osdVolumeOpen: false
    property bool oskOpen: false
    property bool overlayOpen: false
    property bool cheatsheetOpen: false // bar hover popups close while it is up
    property bool overviewOpen: false
    property bool regionSelectorOpen: false
    property bool searchOpen: false
    property bool screenLocked: false
    property bool screenLockContainsCharacters: false
    property bool screenUnlockFailed: false
    property bool screenTranslatorOpen: false
    property bool sessionOpen: false
    property string sessionArm: "" // the Dashboard power row opens the Session screen with this action armed
    property bool superDown: false
    property bool superReleaseMightTrigger: true
    property bool wallpaperSelectorOpen: false
    property bool workspaceShowNumbers: false
    // ---- NexusOS lock motion (modules/common/panels/lock/LockScreen.qml, DESIGN.md "Motion spec") ----
    // Emitted once per unlock, right after the session lock is released (the desktop is on screen):
    // bar, dock, desktop widgets and the island play their "arrive" entrance from here.
    signal justUnlocked()
    // Date.now() of the last unlock, set just before the release. Things created BY the unlock
    // (the bar is unloaded while locked) check `Date.now() - lastUnlockAt < 1000` on creation.
    property double lastUnlockAt: 0
    // true between a successful unlock and the release (~220 ms): the lock UI plays its exit
    property bool screenUnlocking: false
    // false while the lock curtain still covers a fresh lock; the lock UI rises in when it turns true
    property bool lockRevealed: true
    property bool lockPreviewOpen: false // `qs -c nexus ipc call lock preview on` (design preview, not a lock)
    property string lockFocusScreen: "" // the output whose lock surface has keyboard focus (gets the password UI)
    // NexusOS Focus mode (modules/ii/focusMode, SUPER+F12, `ipc call focusMode toggle`): the focused
    // window stays bright, the rest dims, DND + pomodoro. Read it to react: desktop widgets fold
    // into edge cookies, the island shows the pomodoro ring. Write it only to toggle the mode.
    property bool focusMode: false
    // NexusOS Night server mode (modules/ii/nightServer): a calm server scene is on the desktop
    // (lid closed + idle, or night + 10 min idle). Read it: widgets pause and fold, the island stays quiet.
    property bool nightServer: false
    property double lastFingerprintUnlock: 0 // NexusOS: stamped by LockContext on a fingerprint match (Dynamic Island shows it)

    // NexusOS boot lock: panels (bar, wallpaper, ...) stay unloaded until the
    // startup lock decision is made, so the desktop never flashes before the
    // lock screen. LockScreen opens the gate; the timer is a failsafe.
    property bool desktopGateOpen: false
    Timer {
        running: !root.desktopGateOpen
        interval: 8000
        onTriggered: root.desktopGateOpen = true
    }

    onSidebarRightOpenChanged: {
        if (GlobalStates.sidebarRightOpen) {
            Notifications.timeoutAll();
            Notifications.markAllRead();
        }
    }

    GlobalShortcut {
        name: "workspaceNumber"
        description: "Hold to show desktop numbers, release to show icons"

        onPressed: {
            root.superDown = true
        }
        onReleased: {
            root.superDown = false
        }
    }
}