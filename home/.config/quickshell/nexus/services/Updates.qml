pragma Singleton

import qs.modules.common
import qs.modules.common.functions
import QtQuick
import Quickshell
import Quickshell.Io

/*
 * System updates service. Currently only supports Arch.
 */
Singleton {
    id: root

    property bool available: false
    property alias checking: checkUpdatesProc.running
    property int count: 0
    
    readonly property bool updateAdvised: available && count > Config.options.updates.adviseUpdateThreshold
    readonly property bool updateStronglyAdvised: available && count > Config.options.updates.stronglyAdviseUpdateThreshold

    function load() {}

    // the count was only shown by the unused Windows-style bar, so updates went unnoticed. GNOME Software /
    // macOS: a notification when updates are waiting, at most once a day when there are more than at the last
    // notice, else once a week; "Open Updates" opens Settings > Updates (which runs nexus-update in a terminal).
    function maybeNotify(n) {
        Quickshell.execDetached(["bash", "-c", `f="\${XDG_CACHE_HOME:-$HOME/.cache}/nexus/updates-notified"; [ "$1" -gt 0 ] || { rm -f "$f"; exit 0; }
read -r last cnt < "$f" 2>/dev/null; now=$(date +%s); age=$(( now - \${last:-0} ))
[ $age -ge 86400 ] && { [ "$1" -gt "\${cnt:-0}" ] || [ $age -ge 604800 ]; } || exit 0
echo "$now $1" > "$f"
a=$(notify-send -a Updates -i system-software-update -A open="Open Updates" "Software updates available" "$2")
[ "$a" = open ] && qs -c nexus ipc call settings page Updates >/dev/null`, "upd", `${n}`,
            n === 1 ? Translation.tr("1 package can be updated.") : Translation.tr("%1 packages can be updated.").arg(n)]);
    }
    function refresh() {
        if (!available) return;
        print("[Updates] Checking for system updates")
        checkUpdatesProc.running = true;
    }

    Timer {
        interval: Config.options.updates.checkInterval * 60 * 1000
        repeat: true
        running: Config.ready && Config.options.updates.enableCheck
        onTriggered: {
            print("[Updates] Periodic update check due")
            root.refresh();
        }
    }

    Process {
        id: checkAvailabilityProc
        running: Config.ready && Config.options.updates.enableCheck
        command: ["which", "checkupdates"]
        onExited: (exitCode, exitStatus) => {
            root.available = (exitCode === 0);
            root.refresh();
        }
    }

    Process {
        id: checkUpdatesProc
        // NexusOS: a shell reload re-ran checkupdates (network + pacman db copy) every time; reuse a result
        // younger than 10 min from ~/.cache/nexus/updates-count (the periodic timer is >= that interval).
        command: ["bash", "-c", "f=\"${XDG_CACHE_HOME:-$HOME/.cache}/nexus/updates-count\"; if [ -s \"$f\" ] && [ $(( $(date +%s) - $(stat -c %Y \"$f\") )) -lt 600 ]; then cat \"$f\"; else mkdir -p \"${f%/*}\"; out=$(checkupdates); rc=$?; if [ $rc -eq 1 ]; then cat \"$f\" 2>/dev/null; exit 1; fi; n=$(printf '%s' \"$out\" | grep -c .); echo \"$n\" > \"$f.tmp\" && mv \"$f.tmp\" \"$f\"; echo \"$n\"; fi"]
        // offline / db lock (checkupdates exit 1) cached "0 updates" for 10 min; now the last count stays
        stdout: StdioCollector {
            onStreamFinished: {
                const n = parseInt(text.trim());
                if (!isNaN(n)) root.count = n;
                if (!isNaN(n)) root.maybeNotify(n);
            }
        }
    }
}
