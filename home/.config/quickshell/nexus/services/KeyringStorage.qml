pragma Singleton
pragma ComponentBehavior: Bound

import qs.modules.common
import Quickshell;
import Quickshell.Io;
import QtQuick;

/**
 * For storing sensitive data in the keyring.
 * Use this for small data only, since it stores a JSON of the contents directly and doesn't use a database.
 */
Singleton {
    id: root

    signal dataChanged()
    signal unread() // asked, and there was no answer: locked, or it could not be read

    property bool loaded: false
    property var keyringData: ({})
    
    property var properties: {
        "application": "nexusos",
        "explanation": Translation.tr("For storing API keys and other sensitive information"),
    }
    property string keyringLabel: Translation.tr("%1 Safe Storage").arg("NexusOS")

    // Changes that are not in the keyring yet: [path, value]. Each one goes into what the keyring holds at that moment,
    // never into an older copy, and without a good read nothing is written at all.
    property var queued: []
    property var stored: ({})        // what the keyring certainly holds: a change it refuses must not look saved
    property bool again: false       // asked for while a read or a write was under way

    function setNestedField(path, value) {
        root.queued = root.queued.concat([[path, value]]);
        if (root.loaded) root.keyringData = root.withField(root.keyringData, path, value);
        root.fetchKeyringData();
    }

    // A copy of `data` with the value at `path`; undefined takes the field away
    function withField(data, path, value) {
        const all = JSON.parse(JSON.stringify(data ?? {}));
        let obj = all;
        for (const key of path.slice(0, -1)) {
            if (!obj[key] || typeof obj[key] !== "object") obj[key] = {};
            obj = obj[key];
        }
        obj[path[path.length - 1]] = value;
        return all;
    }

    function fetchKeyringData() {
        if (getData.running || saveData.running) { root.again = true; return; }
        root.again = false;
        getData.closed = getData.ended = false;
        getData.running = true;
    }

    function next() {
        if (root.again || root.queued.length > 0) Qt.callLater(root.fetchKeyringData);
    }

    // The entry as an object, {} when there is certainly none, null when it could not be read
    function understood(code, text) {
        if (code === 1) return {};
        if (code !== 0) return null;
        try {
            const data = JSON.parse(text);
            return data && typeof data === "object" && !Array.isArray(data) ? data : null;
        } catch (e) {
            return null;
        }
    }

    function answered(code, text) {
        const changes = root.queued;
        let data = root.understood(code, text);
        root.queued = [];
        if (!data) {
            console.error("[KeyringStorage] The entry could not be read, code " + code + ". Nothing is written.");
            if (changes.length > 0 && root.loaded) root.keyringData = root.queued.reduce((d, c) => root.withField(d, c[0], c[1]), root.stored);
            if (changes.length > 0) root.dataChanged(); // the refused value is gone again
            if (changes.length > 0) root.refused(code === 2 ? Translation.tr("The keyring is locked. Unlock it, then enter the key again.")
                                                            : Translation.tr("The keyring could not be read. The keys in it were not changed."));
            root.unread();
            root.next();
            return;
        }
        root.stored = data;
        for (const change of changes) data = root.withField(data, change[0], change[1]);
        root.keyringData = data;
        root.loaded = true;
        if (changes.length === 0) { root.next(); return; }
        saveData.stdinEnabled = true;
        saveData.running = true;
    }

    function refused(why) {
        Quickshell.execDetached(["notify-send", "-a", "Shell", Translation.tr("The key was not saved"), why]);
    }

    Process {
        id: saveData
        property var sent: ({})
        // Another "explanation" (the language was changed) would make a second entry beside the old one: the one that is there keeps its own
        command: ["bash", "-c", `was=$(secret-tool search application "$2" 2>&1 </dev/null | sed -n 's/^attribute\\.explanation = //p' | head -n 1)
exec secret-tool store --label="$1" application "$2" explanation "\${was:-$3}"`, "store", root.keyringLabel, root.properties.application, root.properties.explanation]
        onRunningChanged: {
            if (saveData.running) {
                saveData.sent = root.keyringData;
                saveData.write(JSON.stringify(saveData.sent));
                root.dataChanged()
                stdinEnabled = false // End input stream
            }
        }
        onExited: exitCode => {
            if (exitCode === 0) root.stored = saveData.sent;
            else root.keyringData = root.queued.reduce((d, c) => root.withField(d, c[0], c[1]), root.stored);
            if (exitCode !== 0) root.dataChanged();
            if (exitCode !== 0) root.refused(Translation.tr("The keyring did not accept it. Enter the key again."));
            root.next();
        }
    }

    Process {
        id: getData
        property bool closed: false  // the output is complete
        property bool ended: false   // the exit code is known; the two come in any order
        property int code: 3
        function settle() { if (closed && ended) root.answered(code, keyringDataOutputCollector.text); }
        command: ["bash", "-c", `${Directories.scriptPath}/keyring/try_lookup.sh 2> /dev/null`]
        stdout: StdioCollector {
            id: keyringDataOutputCollector
            onStreamFinished: { getData.closed = true; getData.settle(); }
        }
        onExited: (exitCode, exitStatus) => {
            getData.code = exitStatus === 0 ? exitCode : 3;
            getData.ended = true;
            getData.settle();
        }
    }
}
