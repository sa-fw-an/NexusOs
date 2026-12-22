pragma Singleton
pragma ComponentBehavior: Bound

import qs.modules.common
import qs.modules.common.functions
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root
    // property string cliphistBinary: FileUtils.trimFileProtocol(`${Directories.home}/.cargo/bin/stash`)
    property string cliphistBinary: "cliphist"
    property real pasteDelay: 0.05
    property string pressPasteCommand: "ydotool key -d 1 29:1 47:1 47:0 29:0"
    property bool sloppySearch: Config.options?.search.sloppy ?? false
    property real scoreThreshold: 0.2
    property list<string> entries: []
    // NexusOS (end-4/dots-hyprland#3565, see CREDITS.md): fuzzy preparation is incremental and lazy.
    // A copy used to re-run regex + Fuzzy.prepare over the whole history (live binding on `entries`);
    // now prepared items are cached per entry line and the list is assembled on the first search
    // after `entries` changes, so a copy prepares at most the one new line.
    property int _gen: 0
    onEntriesChanged: root._gen++
    readonly property var _c: ({ gen: -1, list: [], byLine: ({}) })
    function getPreparedEntries() {
        const g = root._gen;
        if (root._c.gen === g) return root._c.list;
        const old = root._c.byLine;
        const byLine = {};
        const list = [];
        const e = root.entries;
        for (let i = 0; i < e.length; i++) {
            const a = e[i];
            const p = old[a] ?? byLine[a] ?? { name: Fuzzy.prepare(`${a.replace(/^\s*\S+\s+/, "")}`), entry: a };
            byLine[a] = p;
            list.push(p);
        }
        root._c.byLine = byLine;
        root._c.list = list;
        root._c.gen = g;
        return list;
    }
    function fuzzyQuery(search: string): var {
        if (search.trim() === "") {
            return entries;
        }
        if (root.sloppySearch) {
            // every entry is searched (only the newest 100 were, so older clips never matched); each
            // entry is scored on its first 200 characters to keep the edit distance cheap
            const results = entries.map(str => ({
                entry: str,
                score: Levendist.computeTextMatchScore(str.slice(0, 200).toLowerCase(), search.toLowerCase())
            })).filter(item => item.score > root.scoreThreshold)
                .sort((a, b) => b.score - a.score)
            return results
                .map(item => item.entry)
        }

        return Fuzzy.go(search, root.getPreparedEntries(), {
            all: true,
            key: "name"
        }).map(r => {
            return r.obj.entry
        });
    }

    function entryIsImage(entry) {
        return !!(/^\d+\t\[\[.*binary data.*\d+x\d+.*\]\]$/.test(entry))
    }

    function refresh() {
        // a refresh while `cliphist list` still runs would empty the buffer under it (a truncated history):
        // run once more after it ends instead
        if (readProc.running) { readProc.again = true; return; }
        readProc.buffer = []
        readProc.running = true
    }

    function copy(entry) {
        if (root.cliphistBinary.includes("cliphist")) // Classic cliphist
            // the entry is data, not a printf format: "50% off" or "C:\\new" were mangled before
            Quickshell.execDetached(["bash", "-c", `printf '%s' "$1" | ${root.cliphistBinary} decode | wl-copy`, "bash", entry]);
        else { // Stash
            const entryNumber = entry.split("\t")[0];
            Quickshell.execDetached(["bash", "-c", `${root.cliphistBinary} decode ${entryNumber} | wl-copy`]);
        }
    }

    function paste(entry) {
        if (root.cliphistBinary.includes("cliphist")) // Classic cliphist
            Quickshell.execDetached(["bash", "-c", `printf '%s' '${StringUtils.shellSingleQuoteEscape(entry)}' | ${root.cliphistBinary} decode | wl-copy && wl-paste`]);
        else { // Stash
            const entryNumber = entry.split("\t")[0];
            Quickshell.execDetached(["bash", "-c", `${root.cliphistBinary} decode ${entryNumber} | wl-copy; ${root.pressPasteCommand}`]);
        }
    }

    function superpaste(count, isImage = false) {
        // Find entries
        const targetEntries = entries.filter(entry => {
            if (!isImage) return true;
            return entryIsImage(entry);
        }).slice(0, count)
        const pasteCommands = [...targetEntries].reverse().map(entry => `printf '%s' '${StringUtils.shellSingleQuoteEscape(entry)}' | ${root.cliphistBinary} decode | wl-copy && sleep ${root.pasteDelay} && ${root.pressPasteCommand}`)
        // Act
        Quickshell.execDetached(["bash", "-c", pasteCommands.join(` && sleep ${root.pasteDelay} && `)]);
    }

    Process {
        id: deleteProc
        property string entry: ""
        command: ["bash", "-c", `echo '${StringUtils.shellSingleQuoteEscape(deleteProc.entry)}' | ${root.cliphistBinary} delete`]
        function deleteEntry(entry) {
            deleteProc.entry = entry;
            deleteProc.running = true;
            deleteProc.entry = "";
        }
        onExited: (exitCode, exitStatus) => {
            root.refresh();
        }
    }

    function deleteEntry(entry) {
        deleteProc.deleteEntry(entry);
    }

    Process {
        id: wipeProc
        command: [root.cliphistBinary, "wipe"]
        onExited: (exitCode, exitStatus) => {
            root.refresh();
        }
    }

    function wipe() {
        wipeProc.running = true;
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

        command: [root.cliphistBinary, "list"]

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
