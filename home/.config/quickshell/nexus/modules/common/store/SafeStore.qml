import QtQuick
import Quickshell
import Quickshell.Io
import "store.js" as Store

// Settings kept in a JSON file: the properties of a JsonAdapter, saved a moment after a change (SafeFile has the rules
// for the file itself). FileView's own adapter mode is not used: it reads the file back after each write, which undid a
// change made meanwhile, and it drops every key it doesn't know.
Scope {
    id: root

    default property JsonAdapter adapter
    property alias path: disk.path
    property alias label: disk.label
    property int writeDelay: 50
    property bool blockWrites: false // save before the change returns (short-lived programs)
    property bool ready: false

    property var defaults: null
    property var synced: ({})        // the file as last read or written
    property bool applying: false

    // the values as plain data; sections stay marked, so a free-form value is never mistaken for one
    function plain(o) {
        const out = new Store.Section();
        for (const k in o) {
            const v = o[k];
            if (k === "objectName" || typeof v === "function" || v === undefined) continue;
            out[k] = root.isSection(v) ? root.plain(v) : v !== null && typeof v === "object" ? JSON.parse(JSON.stringify(v)) : v;
        }
        return out;
    }
    function isSection(v) { return v !== null && typeof v === "object" && !Array.isArray(v) && typeof v.objectNameChanged === "function"; }

    // puts `want` into the adapter; returns the keys whose value has the wrong type (they keep what they had)
    function apply(o, want, name) {
        let bad = [];
        for (const k in o) {
            const v = o[k], key = name + k;
            if (k === "objectName" || typeof v === "function" || want[k] === undefined) continue;
            if (root.isSection(v)) {
                if (Store.isObject(want[k])) bad = bad.concat(root.apply(v, want[k], key + "."));
                else bad.push(key);
                continue;
            }
            const now = v !== null && typeof v === "object" ? JSON.parse(JSON.stringify(v)) : v;
            const w = Store.fit(want[k], now);
            if (w === undefined) { bad.push(key); continue; }
            if (Store.same(w, now)) continue;
            try { o[k] = w; } catch (e) { bad.push(key); }
        }
        return bad;
    }

    // Our values and theirs in one, section by section; a list or any other single value is never mixed, one side's is taken whole.
    // Both changed the same one: the other side's file is kept as a copy. Theirs counts only when it surely came after our
    // last change: their file arrived later, by more than it takes to put a finished file in place. Else the change made here counts.
    function combine(base, theirs) {
        const ours = root.plain(root.adapter), later = disk.seenAt - root.changedAt > 20;
        if (Store.conflict(base, ours, theirs))
            disk.clash(Store.format(later ? Store.withUnknown(ours, root.synced) : theirs), `another program changed the same value in the same moment; ${later ? "ours" : "theirs"} is kept`);
        return Store.merge(base, ours, theirs, root.defaults, later);
    }
    property double changedAt: 0 // the last change made in this shell

    function take() {
        const theirs = JSON.parse(disk.text());
        const first = !root.ready;
        if (root.defaults === null) root.defaults = root.plain(root.adapter);
        const want = first ? theirs : root.combine(root.synced, theirs);
        root.applying = true;
        const bad = root.apply(root.adapter, want, "");
        root.applying = false;
        root.synced = theirs;
        if (bad.length > 0) {
            const kept = disk.keep();
            disk.tell(`Some ${disk.label} could not be used`, `${bad.slice(0, 6).join(", ")}${bad.length > 6 ? ", …" : ""}: wrong kind of value. The file is kept as ${kept}`);
        }
        if (first) Qt.callLater(root.begin);
        else if (!Store.same(want, theirs)) delay.restart();
    }
    function begin() { root.ready = true; if (root.changedEarly) delay.restart(); }
    property bool changedEarly: false

    function reset() {
        if (!root.ready || root.defaults === null) return false;
        root.applying = true;
        root.apply(root.adapter, root.defaults, "");
        root.applying = false;
        root.write();
        return true;
    }
    Component.onCompleted: Store.resets[disk.plainPath] = () => root.reset()

    function write() {
        disk.refresh();
        delay.stop();
        if (!disk.ready) return; // not readable now: take() puts these changes on top of the file when it is
        const all = Store.withUnknown(root.plain(root.adapter), root.synced);
        root.synced = all;
        disk.setText(Store.format(all));
        if (root.blockWrites) disk.flush();
    }

    SafeFile {
        id: disk
        watch: true
        refill: (text, from) => Store.refill(text, from, root.defaults ?? root.plain(root.adapter))
        whole: text => !Store.sparse(text, root.defaults ?? root.plain(root.adapter))
        merge: (from, theirs) => {
            const want = root.combine(Store.valid(from, "object") ? JSON.parse(from) : root.synced, JSON.parse(theirs));
            root.applying = true;
            root.apply(root.adapter, want, "");
            root.applying = false;
            root.synced = Store.withUnknown(root.plain(root.adapter), want);
            return Store.format(root.synced);
        }
        beforeFlush: () => { if (delay.running) root.write(); }
        onLoaded: root.take()
        onLoadFailed: error => { // nothing there: start with the defaults. Not readable: defaults for now, SafeFile holds the writes back
            if (root.ready) return;
            if (root.defaults === null) root.defaults = root.plain(root.adapter);
            if (error === FileViewError.FileNotFound) root.write();
            else root.synced = root.plain(root.adapter); // changes made before it can be read are told apart from the defaults
            Qt.callLater(root.begin);
        }
    }
    Timer { id: delay; interval: root.writeDelay; onTriggered: root.write() }
    Connections {
        target: root.adapter
        function onAdapterUpdated() {
            if (root.applying) return;
            root.changedAt = Date.now();
            if (!root.ready) { root.changedEarly = true; return; }
            if (root.blockWrites) root.write(); else delay.restart();
        }
    }
}
