import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common.act
pragma Singleton
pragma ComponentBehavior: Bound

/**
 * Handles EasyEffects active state and presets.
 */
Singleton {
    id: root

    property bool available: false
    property bool active: false

    function fetchActiveState() {
        fetchActiveStateProc.running = true
    }

    function disable() {
        root.active = root.wanted = false
        root.follow()
        Quickshell.execDetached(["bash", "-c", "pkill easyeffects || flatpak pkill com.github.wwmm.easyeffects"])
    }

    function enable() {
        root.active = root.wanted = true
        root.follow()
        // not `a || b`: switching it off ends the first with an error, which then started the second
        Quickshell.execDetached(["bash", "-c", "command -v easyeffects >/dev/null && exec easyeffects --hide-window --service-mode; exec flatpak run com.github.wwmm.easyeffects --hide-window --service-mode"])
    }

    // did it do what the switch says? It gets a few seconds to start or end
    property bool wanted: false
    function follow() { later.tries = 3; later.restart() }
    Timer { id: later; property int tries: 0; interval: 3000; onTriggered: root.fetchActiveState() }

    function toggle() {
        if (root.active) {
            root.disable()
        } else {
            root.enable()
        }
    }

    Process {
        id: fetchAvailabilityProc
        running: true
        command: ["bash", "-c", "command -v easyeffects || flatpak info com.github.wwmm.easyeffects > /dev/null 2>&1"]
        onExited: (exitCode, exitStatus) => {
            root.available = exitCode === 0
        }
    }

    Process {
        id: fetchActiveStateProc
        running: true
        command: ["bash", "-c", "pidof easyeffects || flatpak ps | grep com.github.wwmm.easyeffects > /dev/null 2>&1"]
        onExited: (exitCode, exitStatus) => {
            const on = exitCode === 0
            if (later.running) return // switched just now: too early to tell
            if (later.tries > 0 && on !== root.wanted) {
                if (--later.tries > 0) { later.restart(); return }
                if (root.wanted) Act.say(Translation.tr("EasyEffects did not start"), Translation.tr("Open it once to see what is wrong."))
            }
            later.tries = 0
            root.active = on
        }
    }
}
