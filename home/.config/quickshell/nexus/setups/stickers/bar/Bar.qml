// From impasto (github.com/andreumassanet/impasto), bar/Bar.qml. GPL-3.0.
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs
import qs.services
import qs.services.core
import qs.modules.common

Scope {
    Variants {
        model: {
            const chosen = Config.options.bar.screenList
            return chosen?.length > 0 ? Screens.screens.filter(screen => chosen.includes(screen.name)) : Screens.screens
        }

        LazyLoader {
            id: loader
            required property ShellScreen modelData
            active: GlobalStates.barOpen && !GlobalStates.screenLocked
            component: ScreenBar { screen: loader.modelData }
        }
    }

    // while one bar takes over from another both exist for a moment, and only the first handler of a name is heard
    Timer { interval: 1500; running: true; onTriggered: ipc.enabled = true }
    IpcHandler {
        id: ipc
        enabled: false
        target: "bar"
        function toggle(): void { GlobalStates.setBar(!GlobalStates.barOpen, "ipc") }
        function close(): void { GlobalStates.setBar(false, "ipc") }
        function open(): void { GlobalStates.setBar(true, "ipc") }
        function state(): string {
            return JSON.stringify({ open: GlobalStates.barOpen, hiddenBy: GlobalStates.barHiddenBy,
                hiddenForS: GlobalStates.barHiddenAt > 0 ? Math.round((Date.now() - GlobalStates.barHiddenAt) / 1000) : 0 })
        }
    }

    GlobalShortcut { name: "barToggle"; description: "Toggles bar on press"; onPressed: GlobalStates.setBar(!GlobalStates.barOpen, "user") }
    GlobalShortcut { name: "barOpen"; description: "Opens bar on press"; onPressed: GlobalStates.setBar(true, "user") }
    GlobalShortcut { name: "barClose"; description: "Closes bar on press"; onPressed: GlobalStates.setBar(false, "user") }
}
