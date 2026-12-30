pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io

// Recent files and places for the Dashboard's Pins tab (recent-files.py). Read when the tab shows; nothing polls.
Singleton {
    id: root
    property var files: []  // [{ path, name, dir, at }] newest first
    property var places: [] // [{ path, name, count }]
    property bool loaded: false
    function refresh() { if (!proc.running) { settle.restart(); proc.running = true; } }
    // A changed list builds its rows in one go (about 50 ms for 40 files), so it waits until the tab has come in.
    property var fresh: null
    function apply() {
        const d = root.fresh;
        root.fresh = null;
        if (d && JSON.stringify(d.files) !== JSON.stringify(root.files)) root.files = d.files;
        if (d && JSON.stringify(d.places) !== JSON.stringify(root.places)) root.places = d.places;
        root.loaded = true;
    }
    Timer { id: settle; interval: 450; onTriggered: if (!proc.running) root.apply() }
    Process {
        id: proc
        command: ["timeout", "-k", "2", "10", "python3", "-I", Quickshell.shellPath("services/dashboard/recents/recent-files.py")]
        stdout: StdioCollector {
            onStreamFinished: {
                try { root.fresh = JSON.parse(text); } catch (e) {}
                if (!settle.running) root.apply();
            }
        }
    }
}
