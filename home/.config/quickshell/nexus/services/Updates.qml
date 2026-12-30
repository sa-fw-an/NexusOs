pragma Singleton

import qs.modules.common
import QtQuick
import Quickshell
import Quickshell.Io

/*
 * System updates service. Arch and Ubuntu, through ~/.local/bin/nexus-pkg.
 */
Singleton {
    id: root

    property bool available: false
    property alias checking: checkUpdatesProc.running
    property int count: 0
    
    function load() {}

    // The notice goes away when there is nothing left to install, and a newer notice takes the place of the older
    // ones (GNOME Software gs-update-monitor.c: gs_application_withdraw_notification "updates-available"). Done here
    // and not with `notify-send -r`: entries read back from disk have no server id left to replace.
    property bool counted: false // a real count has come in since the start
    function withdrawNotices(keepId) {
        // "up to date" stays when nothing is left: it says whether to restart
        Notifications.list.filter(n => n?.appName === "Updates" && n.notificationId !== keepId && !(keepId === -1 && n.summary === "Your system is up to date")).map(n => n.notificationId)
            .forEach(id => Notifications.discardNotification(id));
    }
    Connections {
        target: Notifications
        function onInitDone() { if (root.counted) root.setCount(root.count); }
        function onNotify(notification) { if (notification?.appName === "Updates") root.withdrawNotices(notification.notificationId); }
    }
    // Packages changed (nexus-update, pacman, yay): count again once the log has been quiet for a while
    FileView {
        path: root.available ? "/var/log/pacman.log" : ""
        preload: false
        watchChanges: true
        printErrors: false
        onFileChanged: recount.restart()
    }
    Timer {
        id: recount
        interval: 30000
        onTriggered: {
            if (checkUpdatesProc.running) { checkUpdatesProc.again = true; return; } // its count may be from before the change
            checkUpdatesProc.fresh = true;
            root.refresh();
        }
    }
    function setCount(n) { // also called by Settings > Updates, so both show the same number
        root.count = n;
        root.counted = true;
        if (n === 0) { root.withdrawNotices(-1); return; }
        // a notice with another number ("1 package" while 20 wait) says the new one, without popping up again
        const now = root.noticeText(n), old = Notifications.list.filter(x => x?.appName === "Updates" && x.summary === root.noticeTitle && x.body !== now);
        old.forEach(x => x.body = now);
        if (old.length > 0) Notifications.save();
    }
    readonly property string noticeTitle: "Software updates available" // nexus-update sends others under the same name
    function noticeText(n) { return n === 1 ? Translation.tr("1 package can be updated.") : Translation.tr("%1 packages can be updated.").arg(n); }

    // GNOME Software /
    // macOS: a notification when updates are waiting, at most once a day when there are more than at the last
    // notice, else once a week; "Open Updates" opens Settings > Updates (which runs nexus-update).
    function maybeNotify(n) {
        Quickshell.execDetached(["bash", "-c", `f="\${XDG_CACHE_HOME:-$HOME/.cache}/nexus/updates-notified"; [ "$1" -gt 0 ] || { rm -f "$f"; exit 0; }
read -r last cnt < "$f" 2>/dev/null; now=$(date +%s); age=$(( now - \${last:-0} ))
[ $age -lt 0 ] || [ $age -ge 86400 ] && { [ "$1" -gt "\${cnt:-0}" ] || [ $age -lt 0 ] || [ $age -ge 604800 ]; } || exit 0
echo "$now $1" > "$f"
# the hint adds the "Open Updates" button (Notifications.nexusActions): -A left a notify-send waiting for days
notify-send -a Updates -i system-software-update -h string:x-nexus-settings:Updates "$3" "$2"`, "upd", `${n}`,
            root.noticeText(n), root.noticeTitle]);
    }
    function refresh() {
        if (!available) return;
        checkUpdatesProc.running = true;
    }

    Timer {
        interval: Config.options.updates.checkInterval * 60 * 1000
        repeat: true
        running: Config.ready && Config.options.updates.enableCheck
        onTriggered: {
            root.refresh();
        }
    }

    Process {
        id: checkAvailabilityProc
        running: Config.ready && Config.options.updates.enableCheck
        command: ["bash", "-c", "\"$HOME/.local/bin/nexus-pkg\" can-check"]
        onExited: (exitCode, exitStatus) => {
            root.available = (exitCode === 0);
            root.refresh();
        }
    }

    Process {
        id: checkUpdatesProc
        property bool fresh: false // skip the stored count once
        environment: ({ NEXUS_FRESH: checkUpdatesProc.fresh ? "1" : "" })
        property bool again: false
        onExited: {
            checkUpdatesProc.fresh = false;
            if (checkUpdatesProc.again) { checkUpdatesProc.again = false; recount.restart(); }
        }
        // NexusOS: a shell reload re-ran checkupdates (network + pacman db copy) every time; reuse a result
        // younger than 10 min (and not from the future: the clock may have been set back) from ~/.cache/nexus/updates-count (the periodic timer is >= that interval).
        command: ["bash", "-c", "f=\"${XDG_CACHE_HOME:-$HOME/.cache}/nexus/updates-count\"; if [ -z \"$NEXUS_FRESH\" ] && [ -s \"$f\" ] && age=$(( $(date +%s) - $(stat -c %Y \"$f\") )) && [ $age -ge 0 ] && [ $age -lt 600 ]; then cat \"$f\"; else mkdir -p \"${f%/*}\"; out=$(\"$HOME/.local/bin/nexus-pkg\" updates); rc=$?; if [ $rc -ne 0 ] && [ $rc -ne 2 ]; then cat \"$f\" 2>/dev/null; exit 1; fi; n=$(printf '%s' \"$out\" | grep -c .); echo \"$n\" > \"$f.tmp\" && mv \"$f.tmp\" \"$f\"; echo \"$n\"; fi"]
        // offline / db lock / killed (anything but 0 and 2): the last count stays, not "0 updates"
        stdout: StdioCollector {
            onStreamFinished: {
                const n = parseInt(text.trim());
                if (isNaN(n)) return;
                root.setCount(n);
                root.maybeNotify(n);
            }
        }
    }
}
