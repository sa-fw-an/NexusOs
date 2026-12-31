pragma Singleton
pragma ComponentBehavior: Bound

import qs.modules.common
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root
    property string cliphistBinary: "cliphist"
    property list<string> entries: []

    function refresh() {
        // a refresh while `cliphist list` still runs would empty the buffer under it (a truncated history):
        // run once more after it ends instead
        if (readProc.running) { readProc.again = true; return; }
        readProc.buffer = []
        readProc.running = true
    }

    Connections {
        target: Quickshell
        function onClipboardTextChanged() {
            delayedUpdateTimer.restart()
        }
    }

    Timer {
        id: delayedUpdateTimer
        interval: Config.options.hacks.arbitraryRaceConditionDelay
        repeat: false
        onTriggered: {
            root.refresh()
        }
    }

    Process {
        id: readProc
        property var buffer: [] // plain JS array: push() on a list<string> property re-copies it
        property bool again: false

        command: [root.cliphistBinary, "-preview-width", "2000", "list"] // 100 letters without it: the search found no word behind them

        stdout: SplitParser {
            onRead: (line) => {
                readProc.buffer.push(line)
            }
        }

        onExited: (exitCode, exitStatus) => {
            if (exitCode === 0) {
                // unchanged history (e.g. the same text copied again): keep `entries` as is
                const b = readProc.buffer
                const e = root.entries
                let same = b.length === e.length
                for (let i = 0; same && i < b.length; i++) same = b[i] === e[i]
                if (!same) root.entries = b
            } else {
                console.error("[Cliphist] Failed to refresh with code", exitCode, "and status", exitStatus)
            }
            if (readProc.again) { readProc.again = false; Qt.callLater(root.refresh); }
        }
    }

    IpcHandler {
        target: "cliphistService"

        function update(): void {
            root.refresh()
        }
    }
}
