import QtQuick
import Quickshell
import Quickshell.Io
import "store.js" as Store

// One in every shell.qml: when the shell reloads or is told that the session ends, changes that still wait for a timer go
// to the disk. A shell that is killed runs nothing any more, so whoever ends the session asks first:
//     qs -c nexus ipc call store save
Scope {
    function saveAll() { for (const save of Store.atEnd.slice()) save(); }
    Component.onDestruction: saveAll()
    // Files that are read only when their panel opens (notes, tasks, pins) get their first good copy here, once.
    property var early: []
    Timer {
        running: parent.early.length > 0
        interval: 20000
        onTriggered: Quickshell.execDetached(["sh", "-c", `
            g="\${XDG_STATE_HOME:-$HOME/.local/state}/nexus/good"; mkdir -p "$g" && chmod 700 "$g" || exit
            for f; do
                c="$g/$(printf %s "$f" | sed 's/^[.]//; s,/,_,g')"; f="$HOME/$f"
                [ -s "$f" ] && [ ! -e "$c" ] || continue
                case $f in *.json) jq -e . "$f" >/dev/null 2>&1 || continue ;; esac
                cp -- "$f" "$c.new" && mv -- "$c.new" "$c" || rm -f -- "$c.new"
            done`, "sh"].concat(parent.early))
    }
    IpcHandler {
        target: "store"
        function save(): string { saveAll(); return "saved"; }
        // all settings of that file back to their defaults (nexus-config-set --reset, which keeps a copy first)
        function reset(path: string): string { const f = Store.resets[path]; return f && f() ? "reset" : "not possible"; }
    }
}
