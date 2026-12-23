pragma Singleton
pragma ComponentBehavior: Bound
import qs.modules.common
import qs.modules.common.functions
import QtQuick
import Quickshell
import Quickshell.Io

// The Dashboard's note pad (~/.local/share/nexus/notes.md, saved while typing; DankMaterialShell NotepadStorageService)
// and the pending reminders (~/.local/bin/nexus-reminder, the same ones Spotlight's "remind" sets).
Singleton {
    id: root
    readonly property string home: FileUtils.trimFileProtocol(Directories.home)

    property string text: ""
    property bool ready: false // read, or not there yet: only then is anything saved, so unread text is never overwritten
    function load() { if (`${file.path}` === "") file.path = `${root.home}/.local/share/nexus/notes.md`; }
    function edit(t) {
        if (!root.ready || t === root.text) return;
        root.text = t;
        saver.restart();
    }
    Timer { id: saver; interval: 500; onTriggered: file.setText(root.text) }
    Component.onDestruction: if (saver.running) file.setText(root.text)
    FileView {
        id: file
        printErrors: false
        blockLoading: true
        onLoaded: { root.text = text(); root.ready = true; }
        onLoadFailed: error => { if (error === FileViewError.FileNotFound) root.ready = true; }
    }

    property var reminders: [] // [{ id, at (s), text }] soonest first
    property var cancelled: null
    readonly property string tool: `${root.home}/.local/bin/nexus-reminder`
    function refresh() { if (!lister.running) lister.running = true; }
    function remind(at, what) { root.queue([root.tool, "add", `@${Math.round(at / 1000)}`, what]); root.cancelled = null; }
    function cancel(r) { root.queue([root.tool, "cancel", r.id]); root.cancelled = r; undoTimer.restart(); }
    function undoCancel() { const r = root.cancelled; if (r) root.remind(r.at * 1000, r.text); }
    Timer { id: undoTimer; interval: 6000; onTriggered: root.cancelled = null }
    property var jobs: []
    function queue(cmd) { root.jobs = root.jobs.concat([cmd]); root.step(); }
    function step() {
        if (worker.running) return;
        if (root.jobs.length === 0) { root.refresh(); return; }
        worker.command = root.jobs[0];
        root.jobs = root.jobs.slice(1);
        worker.running = true;
    }
    Process { id: worker; onExited: root.step() }
    Process {
        id: lister
        command: [root.tool, "list", "--json"]
        stdout: StdioCollector {
            onStreamFinished: {
                let l = [];
                try { l = JSON.parse(text); } catch (e) {}
                root.reminders = l;
            }
        }
    }
    Timer { // one that is due leaves the list
        running: root.reminders.length > 0
        interval: Math.max(1000, Math.min(2000000000, (root.reminders[0]?.at ?? 0) * 1000 - Date.now() + 3000))
        onTriggered: root.refresh()
    }
}
