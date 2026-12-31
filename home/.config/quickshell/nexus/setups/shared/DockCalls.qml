import QtQuick
import Quickshell
import Quickshell.Io

// What others ask the dock over IPC, for a dock of a setup: it has no window previews.
Scope {
    id: root
    property bool alone: false // the usual panel is still there for a moment after a switch, with the same names
    Timer { running: true; interval: 600; onTriggered: root.alone = true }
    IpcHandler {
        enabled: root.alone
        target: "dock"
        function reindexIcons(): string { return "ok"; }
        function iconTheme(): string { return ""; }
        function preview(app: string, live: int): string { return ""; }
        function previewState(): string { return "[]"; }
    }
}
