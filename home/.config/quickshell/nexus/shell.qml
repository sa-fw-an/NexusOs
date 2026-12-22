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

import QtQuick
import QtQuick.Window
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

ShellRoot {
    id: root

    // Stuff for every panel family
    ReloadPopup {}
    // NexusOS pass3 frame counter (IPC perfProbe, off until started) + memory log/notice
    PerfProbe { shellRoot: root }

    Component.onCompleted: {
        MaterialThemeLoader.reapplyTheme()
        Hyprsunset.load()
        FirstRunExperience.load()
        ConflictKiller.load()
        Cliphist.refresh()
        Wallpapers.load()
        Updates.load()
        LowPower.load()
    }


    // Settings app window (opened via `qs -c nexus ipc call settings open <page>`, scripts/settings/open.sh)
    SettingsModule.SettingsWindow {}

    // Panel family: NexusOS only. The upstream Windows-style "waffle" family (never adapted to NexusOS)
    // is no longer loaded or reachable: no panelFamily IPC / global shortcut, and its types aren't
    // compiled at startup. (modules/waffle/looks stays: CalendarView uses it.)
    LazyLoader {
        active: Config.ready
        component: NexusFamily {}
    }
}

