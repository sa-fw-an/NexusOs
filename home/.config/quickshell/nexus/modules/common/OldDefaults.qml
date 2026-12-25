import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common.functions

// config.json holds every value, the defaults too, so a default that was repaired never reaches a file that is there
// already. Here: commands that are exactly an old default get today's (from Config.qml), once per file; the note is
// migrated.defaults. A value that was changed by hand is never touched. An old command whose program is installed stays:
// it works, and somebody may like it.
// A new repair: add it with the next step number, and raise `last`.
Scope {
    id: root
    property var store
    property var options
    property string path: ""
    readonly property int last: 1
    // needs: programs of the old command; one of them installed = keep. Empty = the new command does the same.
    readonly property var steps: [
        { step: 1, key: "update", old: "kitty -1 --hold=yes fish -i -c 'pkexec pacman -Syu'", needs: [] },
        { step: 1, key: "taskManager", old: "plasma-systemmonitor --page-name Processes", needs: ["plasma-systemmonitor"] },
        { step: 1, key: "taskManager", old: "missioncenter", needs: ["missioncenter"] },
        { step: 1, key: "bluetooth", old: "kcmshell6 kcm_bluetooth", needs: ["kcmshell6"] },
        { step: 1, key: "network", old: "kcmshell6 kcm_networkmanagement", needs: ["kcmshell6"] },
        { step: 1, key: "networkEthernet", old: "kcmshell6 kcm_networkmanagement", needs: ["kcmshell6"] },
        { step: 1, key: "volumeMixer", old: "~/.config/hypr/hyprland/scripts/launch_first_available.sh \"pavucontrol-qt\" \"pavucontrol\"", needs: ["pavucontrol-qt", "pavucontrol"] }
    ]

    function start() {
        if (!root.store.ready || root.options.migrated.defaults >= root.last || look.running) return;
        look.command = ["sh", "-c", "jq -e 'type == \"object\"' \"$1\" >/dev/null 2>&1 || exit 1; shift; for p; do command -v \"$p\" >/dev/null && echo \"$p\"; done; exit 0",
            "sh", FileUtils.trimFileProtocol(root.path)].concat([].concat(...root.steps.map(s => s.needs)));
        look.running = true;
    }
    // the file can't be read now, or a program is missing to look: nothing is changed or noted, the next start tries again
    Process {
        id: look
        property string found: ""
        stdout: StdioCollector { onStreamFinished: look.found = text }
        onExited: code => { if (code === 0) Qt.callLater(root.finish); }
    }
    function finish() {
        const have = look.found.split("\n"), done = root.options.migrated.defaults, apps = root.options.apps;
        if (done >= root.last || !root.store.defaults) return; // no file was read: nothing old in it
        for (const s of root.steps) {
            if (s.step <= done || apps[s.key] !== s.old) continue;
            if (s.needs.some(p => have.includes(p))) { console.info(`[settings] apps.${s.key} stays on an old default, its program is installed`); continue; }
            apps[s.key] = root.store.defaults.apps[s.key];
            console.info(`[settings] apps.${s.key} was an old default and has today's now`);
        }
        root.options.migrated.defaults = root.last; // last: some programs save each assignment at once
    }
}
