import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs
import qs.services
import qs.services.dashboard
import qs.modules.common.panelmotion

// All desktop setups as large pictures over the dimmed desktop (SUPER+SHIFT+W, `qs -c nexus ipc call setups toggle`).
// The chosen one is applied once the panel has gone, so that the change is seen on the desktop itself.
Scope {
    id: root
    property bool loaded: false // until the exit has played
    property string chosen: ""
    property string screenName: "" // where it was opened: it does not follow the pointer to another screen

    Connections {
        target: GlobalStates
        function onSetupSwitcherOpenChanged() {
            if (!GlobalStates.setupSwitcherOpen || GlobalStates.screenLocked) return;
            Dashboard.hide();
            for (const p of ["sidebarLeftOpen", "sidebarRightOpen", "mediaControlsOpen", "overlayOpen", "cheatsheetOpen", "sessionOpen", "wallpaperSelectorOpen"])
                if (GlobalStates[p]) GlobalStates[p] = false;
            root.chosen = "";
            root.screenName = ActiveScreen.name;
            root.loaded = true;
        }
        function onScreenLockedChanged() {
            if (!GlobalStates.screenLocked) return;
            GlobalStates.setupSwitcherOpen = false;
            root.chosen = "";
            root.loaded = false;
        }
        function onSessionOpenChanged() { if (GlobalStates.sessionOpen) GlobalStates.setupSwitcherOpen = false; }
        function onCheatsheetOpenChanged() { if (GlobalStates.cheatsheetOpen) GlobalStates.setupSwitcherOpen = false; }
        function onWallpaperSelectorOpenChanged() { if (GlobalStates.wallpaperSelectorOpen) GlobalStates.setupSwitcherOpen = false; }
    }
    GivesWay { active: GlobalStates.setupSwitcherOpen; onAsked: GlobalStates.setupSwitcherOpen = false }
    Connections {
        target: Dashboard
        function onOpenChanged() { if (Dashboard.open) GlobalStates.setupSwitcherOpen = false; }
    }

    LazyLoader {
        active: root.loaded
        component: PanelWindow {
            id: win
            readonly property bool leaving: !GlobalStates.setupSwitcherOpen
            screen: Quickshell.screens.find(s => s.name === root.screenName) ?? ActiveScreen.screen
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.namespace: "quickshell:setupSwitcher"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: win.leaving ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive
            mask: win.leaving ? nothing : null
            Region { id: nothing }

            PanelMotion {
                id: motion
                wanted: GlobalStates.setupSwitcherOpen
                onClosed: {
                    if (GlobalStates.setupSwitcherOpen) return;
                    const id = root.chosen;
                    root.chosen = "";
                    root.loaded = false;
                    if (id !== "") Setups.apply(id);
                }
            }
            SetupGrid {
                anchors.fill: parent
                fade: motion.fade
                shift: motion.shift
                active: !win.leaving
                onChosen: id => { root.chosen = id; GlobalStates.setupSwitcherOpen = false; }
                onClosed: GlobalStates.setupSwitcherOpen = false
            }
        }
    }

    GlobalShortcut {
        name: "setupSwitcherToggle"
        description: "Shows all desktop setups to pick one"
        onPressed: GlobalStates.setupSwitcherOpen = !GlobalStates.setupSwitcherOpen
    }
}
