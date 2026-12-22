pragma ComponentBehavior: Bound
import qs
import qs.services
import qs.services.core
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.panels.lock
import QtQuick
import Quickshell
import Quickshell.Hyprland

LockScreen {
    id: root

    // Monitor name -> workspace id to restore on unlock (set when locking)
    property var savedWorkspaces: ({})

    // NexusOS: the workspace switches focus each screen in turn; the screen the user is on goes last
    // so keyboard focus ends up where they are (e.g. Remote Desktop), not on whichever screen is listed last
    function screensUserLast() {
        const here = ActiveScreen.name;
        const names = Quickshell.screens.map(s => s?.name ?? "").filter(n => n !== "");
        return names.filter(n => n !== here).concat(names.filter(n => n === here));
    }

    Timer {
        id: restoreTimer
        interval: 150
        repeat: false
        onTriggered: {
            var batch = ""
            const names = root.screensUserLast()
            for (var j = 0; j < names.length; ++j) {
                var monName = names[j]
                var wsId = root.savedWorkspaces[monName]
                if (wsId !== undefined) {
                    batch += `hyprctl dispatch 'hl.dsp.focus({monitor="${monName}"})'; hyprctl dispatch 'hl.dsp.focus({workspace=${wsId}})';`
                }
            }
            if (batch.length > 0) {
                Quickshell.execDetached(["bash", "-c", batch])
            }
        }
    }

    lockSurface: LockSurface {
        context: root.context
    }

    // Single batch for lock and unlock so we don't race multiple hyprctl calls
    Connections {
        target: GlobalStates
        function onScreenLockedChanged() {
            if (GlobalStates.screenLocked) {
                // Lock: save workspace per monitor and move all to temp workspace in one batch
                var next = {}
                var batch = "" // (a leftover `keyword animation ...` here was not a command: bash printed "command not found")
                const names = root.screensUserLast()
                for (var i = 0; i < names.length; ++i) {
                    var mon = names[i]
                    var mData = HyprlandData.monitors.find(m => m.name === mon)
                    if (mData?.activeWorkspace == undefined) {
                        continue; // not known to Hyprland yet (an output that is just appearing)
                    }
                    var ws = (mData?.activeWorkspace?.id ?? 1)
                    next[mon] = ws
                    batch += `hyprctl dispatch 'hl.dsp.focus({monitor="${mon}"})'; hyprctl dispatch 'hl.dsp.focus({workspace=${2147483647 - ws}})';`
                }
                root.savedWorkspaces = next
                Quickshell.execDetached(["bash", "-c", batch])
            } else {
                restoreTimer.start()
            }
        }
    }

    // Push everything down (visual only; workspace switch is in Connections above)
    Variants {
        model: Screens.screens // NexusOS: no FALLBACK/zero-size screens (quickshell#919)
        delegate: Scope {
            required property ShellScreen modelData
            property bool shouldPush: GlobalStates.screenLocked
            // null-safe: the screen can go away first (a Remote Desktop output disconnecting)
            property string targetMonitorName: modelData?.name ?? ""
            property int verticalMovementDistance: modelData?.height ?? 0
            property int horizontalSqueeze: (modelData?.width ?? 0) * 0.2
        }
    }
}
