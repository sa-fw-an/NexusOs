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

    property bool loaded: false
    property var keyringData: ({})
    
    property var properties: {
        "application": "nexusos",
        "explanation": Translation.tr("For storing API keys and other sensitive information"),
    }
    property var propertiesAsArgs: Object.keys(root.properties).reduce(
        function(arr, key) {
            return arr.concat([key, root.properties[key]]);
        }, []
    )
    property string keyringLabel: Translation.tr("%1 Safe Storage").arg("NexusOS")

    property var queued: [] // set before the keyring was read: what it holds must not be replaced
    function setNestedField(path, value) {
        if (!root.loaded) {
            root.queued = root.queued.concat([[path, value]]);
            if (getData.running) getData.again = true; else root.fetchKeyringData();
            return;
        }
        if (!root.keyringData) root.keyringData = {};
        let keys = path;
        let obj = root.keyringData;
        let parents = [obj];

        // Traverse and collect parent objects
        for (let i = 0; i < keys.length - 1; ++i) {
            if (!obj[keys[i]] || typeof obj[keys[i]] !== "object") {
                obj[keys[i]] = {};
            }
            obj = obj[keys[i]];
            parents.push(obj);
        }

        // Set the value at the innermost key
        obj[keys[keys.length - 1]] = value;

        // Reassign each parent object from the bottom up to trigger change notifications
        for (let i = keys.length - 2; i >= 0; --i) {
            let parent = parents[i];
            let key = keys[i];
            // Shallow clone to change object identity (spread replaced with Object.assign)
            parent[key] = Object.assign({}, parent[key]);
        }

        // Finally, reassign root.keyringData to trigger top-level change
        root.keyringData = Object.assign({}, root.keyringData);

        saveKeyringData();
    }

    function fetchKeyringData() {
        getData.running = true;
    }

    function saveKeyringData() {
        if (saveData.running) { saveData.again = true; return; }
        saveData.stdinEnabled = true;
        saveData.running = true;
    }

    Process {
        id: saveData
        property bool again: false
        onExited: if (again) { again = false; Qt.callLater(root.saveKeyringData); }
        command: [
            "secret-tool", "store", "--label=" + keyringLabel,
            ...propertiesAsArgs,
        ]
        onRunningChanged: {
            if (saveData.running) {
                saveData.write(JSON.stringify(root.keyringData));
                root.dataChanged()
                stdinEnabled = false // End input stream
            }
        }
    }

    Process {
        id: getData
        property bool again: false
        command: ["bash", "-c", `${Directories.scriptPath}/keyring/try_lookup.sh 2> /dev/null`]
        stdout: StdioCollector {
            id: keyringDataOutputCollector
            onStreamFinished: {
                const data = keyringDataOutputCollector.text;
                if (data.length === 0 || !data.startsWith("{")) return;
                try {
                    root.keyringData = JSON.parse(data);
                } catch (e) {
                    console.error("[KeyringStorage] Failed to get keyring data, reinitializing.");
                    root.keyringData = {};
                    saveKeyringData()
                }
            }
        }
        onExited: (exitCode, exitStatus) => {
            if (exitCode === 1) {
                console.error("[KeyringStorage] Entry not found, initializing.");
                root.keyringData = {};
                saveKeyringData()
            }
            if (exitCode !== 2) {
                root.loaded = true;
            }
            const again = getData.again;
            getData.again = false;
            if (root.queued.length === 0) return;
            if (!root.loaded) {
                if (again) { Qt.callLater(root.fetchKeyringData); return; }
                root.queued = [];
                Quickshell.execDetached(["notify-send", "-a", "Shell", Translation.tr("The key was not saved"), Translation.tr("The keyring is locked. Unlock it, then enter the key again.")]);
                return;
            }
            const waiting = root.queued;
            root.queued = [];
            waiting.forEach(x => root.setNestedField(x[0], x[1]));
        }
    }
    
}
