pragma Singleton
pragma ComponentBehavior: Bound
import qs.modules.common
import qs.modules.common.functions
import QtQuick
import Quickshell
import Quickshell.Io
import Qt.labs.folderlistmodel
import qs.modules.common.store

// The note pad of the Dashboard's Board and of the Super+G overlay (~/.local/share/nexus/notes.md, saved while typing; DankMaterialShell NotepadStorageService)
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
    readonly property bool saving: saver.running
    Timer { id: saver; interval: 500; onTriggered: file.setText(root.text) }
    SafeFile {
        id: file
        label: "note"
        kind: "text"
        watch: true
        beforeFlush: () => { if (saver.running) file.setText(root.text); }
        onLoaded: { if (!saver.running) root.text = text(); root.ready = true; root.takeOld(); }
        onLoadFailed: error => { if (error === FileViewError.FileNotFound) { root.ready = true; root.takeOld(); } }
        onSaved: if (root.taking && `\n${file.onDisk}\n`.includes(`\n${root.taking}\n`)) { root.taking = ""; oldFile.retire(); }
    }
    // the overlay had a note of its own in older versions: it goes below this one
    property string taking: ""
    property bool looked: false
    OldFile { id: oldFile; path: Directories.notesPath }
    function takeOld() {
        if (root.looked) return;
        root.looked = true;
        const old = oldFile.text().replace(/^\s*\n|\s+$/g, "");
        if (old === "" || old.includes("\0")) return;
        if (`\n${root.text}\n`.includes(`\n${old}\n`)) { oldFile.retire(); return; } // copied, but the shell ended before the rename
        root.taking = old;
        root.text = root.text.trim() === "" ? old : `${root.text.replace(/\s+$/, "")}\n\n${old}`;
        file.setText(root.text);
    }

    property var reminders: [] // [{ id, at (s), text }] soonest first
    property var cancelled: null
    readonly property string tool: `${root.home}/.local/bin/nexus-reminder`
    function refresh() { lister.running = true; } // while it runs: once more afterwards
    function remind(at, what) { root.queue([root.tool, "add", `@${Math.round(at / 1000)}`, what]); root.cancelled = null; }
    function cancel(r) { // gone at once: when the list answered later, the rows moved up under the next click
        root.queue([root.tool, "cancel", r.id]);
        root.reminders = root.reminders.filter(x => x.id !== r.id);
        root.cancelled = r; undoTimer.restart();
    }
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
                if (worker.running || root.jobs.length > 0) return; // read before the change; it is read again after it
                let l = [];
                try { l = JSON.parse(text); } catch (e) { return; } // no answer is not "no reminders"
                root.reminders = l;
            }
        }
    }
    // set, cancelled or shown by Spotlight or the program itself, while the desktop shows the list
    readonly property string store: `${Quickshell.env("XDG_DATA_HOME") || root.home + "/.local/share"}/nexus/reminders`
    FolderListModel {
        id: files
        showDirs: false
        nameFilters: ["*-*.json"]
        property bool found: false
        onCountChanged: if (files.found) root.refresh()
    }
    Process { // a folder that is not there yet cannot be watched
        running: true
        command: ["mkdir", "-p", root.store]
        onExited: { files.folder = `file://${root.store.split("/").map(encodeURIComponent).join("/")}`; files.found = true; }
    }
    Timer { // one that is due leaves the list
        running: root.reminders.length > 0
        interval: { // an overdue one (its notification waits for the desktop) is looked at once a minute
            const left = (root.reminders[0]?.at ?? 0) * 1000 - Date.now() + 3000;
            return left > 0 ? Math.max(1000, Math.min(2000000000, left)) : 60000;
        }
        onTriggered: root.refresh()
    }
}
