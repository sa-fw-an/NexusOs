//@ pragma UseQApplication
//@ pragma Env QS_NO_RELOAD_POPUP=1
//@ pragma Env QT_LOGGING_RULES=quickshell.io.socket.warning=false
//@ pragma Env QT_QUICK_CONTROLS_STYLE=Basic
//@ pragma Env QT_QUICK_FLICKABLE_WHEEL_DECELERATION=10000

// Remove two slashes below and adjust the value to change the UI scale
////@ pragma Env QT_SCALE_FACTOR=1

import "modules/common"
import "services"
import "panelFamilies"
import qs.modules.settings as SettingsModule
import qs.services.perfprobe
import qs.services.bluetooth

import QtQuick
import QtQuick.Window
import Quickshell
import Quickshell.Io
import qs.modules.common.store
import qs.setups.cosy.faces as Cosy

ShellRoot {
    // for the update runner: Quickshell follows its QML files, but a changed .js file goes unnoticed
    IpcHandler {
        target: "shell"
        function reload(): void { root.reloadWanted = true; }
    }
    property bool reloadWanted: false
    Timer { // not over the lock screen: it would go with the reload, and nobody could unlock any more
        interval: 1000
        running: root.reloadWanted && !GlobalStates.screenLocked
        onTriggered: { root.reloadWanted = false; Quickshell.reload(false); }
    }
    id: root

    StoreFlush { early: [".local/share/nexus/notes.md", ".local/share/nexus/kanban.json", ".local/share/nexus/pins.json"] }
    // Needed by every panel family
    ReloadPopup {}
    // frame counter (IPC perfProbe, off until started) + memory log/notice
    PerfProbe { shellRoot: root }

    // Not while the lock screen is up: it is part of this process, and a reload (an update that copies files) takes it away
    // without unlocking. Hyprland then keeps the session shut and only a text console helps.
    Binding { target: Quickshell; property: "watchFiles"; value: !GlobalStates.screenLocked }

    Component.onCompleted: {
        MaterialThemeLoader.reapplyTheme()
        Hyprsunset.load()
        FirstRunExperience.load()
        ConflictKiller.load()
        Cliphist.refresh()
        Wallpapers.load()
        Updates.load()
        LowPower.load()
        PolkitService.load() // before a reload ends the old shell: open password questions go over to the new one
        BluetoothSearch.load()
        ScreenTime.load()
        Breaks.load()
        TouchpadGuard.load()
        CalendarEvents.load()
        LocalTime.load()
        Cosy.Countdown.look() // one that was started rings in every setup
    }


    Process { // the pointer curve of the touchpad, once: HyprSettings writes it when it loads
        running: Config.ready
        command: ["sh", "-c", `! grep -qsx -- '-- @touchpad-curve 2' "$HOME/.config/hypr/custom/settings-ui.lua" && grep -qs '^E:NEXUS_TOUCHPAD_RES=' /run/udev/data/c13:*`]
        onExited: code => { if (code === 0) HyprSettings.load(); }
    }

    // Settings app window (opened via `qs -c nexus ipc call settings open <page>`, scripts/settings/open.sh)
    SettingsModule.SettingsWindow {}

    LazyLoader {
        active: Config.ready
        component: NexusFamily {}
    }
}

