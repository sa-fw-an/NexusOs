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
    function refresh() { if (!proc.running) proc.running = true; }
    Process {
        id: proc
        command: ["python3", "-I", Quickshell.shellPath("services/dashboard/recents/recent-files.py")]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(text);
                    if (JSON.stringify(d.files) !== JSON.stringify(root.files)) root.files = d.files;
                    if (JSON.stringify(d.places) !== JSON.stringify(root.places)) root.places = d.places;
                } catch (e) {}
                root.loaded = true;
            }
        }
    }
}
