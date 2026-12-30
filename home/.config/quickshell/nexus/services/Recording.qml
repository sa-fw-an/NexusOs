pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common

// The screen recording that is running, from the file scripts/videos/record.sh keeps: "<start, seconds>\t<file>", empty without one.
Singleton {
    id: root
    property real since: 0 // ms
    property real now: 0
    readonly property bool active: root.since > 0
    readonly property int seconds: Math.max(0, Math.floor((root.now - root.since) / 1000))
    readonly property string time: `${Math.floor(root.seconds / 60)}:${String(root.seconds % 60).padStart(2, "0")}`
    function stop() { Quickshell.execDetached(["bash", Directories.recordScriptPath, "--stop"]); }

    FileView {
        path: `${Quickshell.env("XDG_RUNTIME_DIR")}/nexus-recording`
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.since = (parseInt(text()) || 0) * 1000
        onLoadFailed: error => {
            root.since = 0;
            if (error === FileViewError.FileNotFound) setText(""); // a file that is not there cannot be watched
        }
    }
    Timer { running: root.active && HyprlandData.screensOn; interval: 1000; repeat: true; triggeredOnStart: true; onTriggered: root.now = Date.now() }
    Timer { // a recorder that was killed leaves the file as it was
        running: root.active
        interval: 15000
        repeat: true
        onTriggered: Quickshell.execDetached(["bash", Directories.recordScriptPath, "--check"])
    }
}
