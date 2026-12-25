import QtQuick
import Quickshell
import Quickshell.Io
import "store.js" as Store

// One file of the user's data. Use it like a FileView (path, text(), setText(), onLoaded, onLoadFailed); the difference:
//  - nothing is written before the file has been read, or while it can't be read
//  - every write is read back; one that failed (full disk, no permission) is reported and tried again
//  - a damaged file is kept as <file>.broken-<time>, the last good copy takes its place, and a notification says so
//  - older copies stay: the state before the first change of a day (3 days), before a third or more was removed (3), and
//    what we had saved when another program put an older version over it in the same moment (3)
// The good copies are in ~/.local/state/nexus/good: <name>, <name>.day-<date>, <name>.before-<time>, <name>.clash-<time>. nexus, spotlight and mission each have a copy of this folder.
Scope {
    id: root

    property string path: ""
    property string label: ""        // what the user calls it, as in "Your <label>"
    property string kind: "object"   // "object" | "array" | "text"
    property var check: null         // own test instead of kind: text => bool
    property bool watch: false       // tell about changes made by others
    property var merge: null         // another program changed the file while a change of ours waits: (what both started from, theirs) => text for both; without it ours wins
    property var refill: null        // for files that always hold every key: (text, values before) => { text, lost } or null, see Store.refill
    property var whole: null         // same files: text => bool, false = a lot is missing from it (valid, but emptied)
    property bool history: true      // older copies too; off for what the user clears to be rid of it
    property var beforeFlush: null   // hand over what still waits for a timer: () => setText(...)
    property bool ready: false       // read (or not there yet): writes go to the disk
    readonly property bool pending: root.dirty || root.writing

    signal loaded()
    signal loadFailed(int error)
    signal saved()

    property string now: ""          // the newest text, on the disk or on its way there
    property string onDisk: ""
    property bool dirty: false
    property bool writing: false
    property bool completed: false
    property int failures: 0

    readonly property string plainPath: root.path.startsWith("file://") ? decodeURIComponent(root.path.slice(7)) : root.path
    readonly property string home: Quickshell.env("HOME")

    function text() { return root.now; }
    function setText(t) {
        if (root.ready && t === root.now && !root.dirty) return;
        root.now = t;
        root.dirty = true;
        root.write();
    }
    function reload() { if (root.completed) root.load(); }
    // everything on the disk before this returns (the shell ends or reloads)
    function flush() {
        if (root.beforeFlush) root.beforeFlush();
        if (!root.ready || !root.dirty && !root.writing) return;
        file.blockWrites = true;
        if (root.writing) { file.waitForJob(); root.written(root.sentOk); }
        root.write();
        file.blockWrites = false;
    }

    // somebody else wrote the file and we have not looked yet: look now
    function refresh() {
        if (!root.ready || root.pending) return;
        root.error = -1;
        const t = root.read(file);
        if (root.error < 0 && t !== root.onDisk) root.load();
    }

    function good(t) { return root.check ? root.check(t) : Store.valid(t, root.kind); }
    // what the disk holds at this moment (root.error >= 0 = it could not be read)
    function read(view) {
        view.reload();
        return view.text();
    }

    function load() {
        if (root.plainPath === "" || root.writing) return;
        // set here, not bound: a path given later would still be the old one at this point
        file.path = root.plainPath;
        goodFile.path = `${Quickshell.env("XDG_STATE_HOME") || root.home + "/.local/state"}/nexus/good/`
            + root.plainPath.replace(root.home + "/", "").replace(/^[.\/]+/, "").replace(/\//g, "_");
        root.error = -1;
        const t = root.read(file);
        if (root.error === FileViewError.FileNotFound) {
            const code = root.error, full = root.refill ? root.refill("{}", root.ready ? root.now : root.goodText()) : null;
            root.onDisk = "";
            if (full) { // there was one before
                const first = !root.ready;
                if (!root.dirty) root.now = full.text;
                root.dirty = true;
                root.start();
                root.tell(`Your ${root.name()} file was gone`, `It was written again with ${first ? "the last good copy, which is " + goodFile.path.toString().replace(/^file:\/\//, "").replace(root.home, "~") : "the values in use"}.${root.freshHint}`);
                if (first) root.loaded();
            } else {
                root.start();
                if (!root.dirty) root.now = "";
                if (!root.history) Quickshell.execDetached(["rm", "-f", "--", `${goodFile.path}`.replace(/^file:\/\//, "")]); // deleted: the copy goes too
                root.loadFailed(code);
            }
        } else if (root.error >= 0) {
            root.ready = false;
            root.tell(`Your ${root.name()} can't be read`, `Changes are not saved until ${root.plainPath} can be read again.`);
            root.loadFailed(root.error);
        } else if (root.good(t)) {
            const first = !root.ready, from = root.onDisk;
            root.onDisk = t;
            // could not be read until now: what was made without knowing it must not go over it
            if (first) root.dirty = false;
            let got = t;
            const full = root.refill ? root.refill(t, first ? root.goodText() : root.now) : null;
            if (full) {
                const kept = root.keep();
                root.tell(`${full.lost} of your ${root.name()} were missing`, `They were put back as they were before.${kept ? ` The incomplete file is kept as ${kept}` : ""}${root.freshHint}`);
                got = full.text;
            }
            // their file counts as it is (it may be a wish: undo, a restored backup), but what we had just saved is not lost
            const ago = (root.seenAt > root.wroteAt ? root.seenAt : Date.now()) - root.wroteAt;
            if (!first && !full && root.keeps(from) && t !== from && ago < 2000 && Store.undone(root.beforeOurs, from, t, root.kind, ago < 250)) {
                root.clash(from, "another program replaced what was just saved; ours is kept");
            }
            // emptied, and the good copy too (or it is gone): is there an older one with more in it?
            if (first && !full && root.whole && !root.whole(t)) root.lookBack(t);
            const waiting = root.dirty;
            if (!waiting) root.now = got;
            else if (t !== from) root.both(from, got);
            if (got !== t) root.dirty = true;
            root.start();
            goodDelay.restart();
            if (!waiting) root.loaded();
        } else root.damaged(t);
        root.write();
    }
    // another program changed the file (from -> theirs) and so did we, neither of us knowing of the other: root.now becomes the text for both
    function both(from, theirs) {
        if (root.merge) root.now = root.merge(from, theirs);
        else if (theirs !== root.now) root.clash(theirs, "another program wrote it in the same moment as this shell; theirs is kept");
    }
    // the text of the side that lost, among the good copies
    function clash(t, why) {
        if (!root.keeps(t)) return;
        root.older([`clash-${Qt.formatDateTime(new Date(), "yyyyMMdd-HHmmss-zzz")}`], t);
        console.info(`[store] ${root.plainPath}: ${why} in the folder of good copies`);
    }
    // The file changed: by somebody else? While a text of ours is on its way there, ours will go over it, so read it now.
    function peek() {
        if (!root.ready) return; // only now readable (again): that says nothing about who was last
        aside.path = root.plainPath;
        root.error = -1;
        const t = root.read(aside);
        if (root.error < 0 && t !== root.onDisk && !(root.writing && t === root.sending) && root.good(t)) {
            root.seenAt = Date.now();
            if (root.writing) root.between = t;
        }
        root.error = -1;
        aside.path = "";
    }
    property string between: ""   // what another program wrote while we were writing
    property double seenAt: 0     // when a text of somebody else was last seen to arrive
    function goodText() {
        const e = root.error;
        root.error = -1;
        const t = root.read(goodFile);
        const ok = root.error < 0 && t !== "" && root.good(t);
        root.error = e;
        return ok ? t : "";
    }
    // the good copy is about to be replaced: does an older one stay?
    // false = it should, but could not be written: then the good copy stays too
    function remember(old, next) {
        if (!root.keeps(old) || root.whole && !root.whole(old)) return true; // an emptied one is no copy
        const today = Qt.formatDateTime(new Date(), "yyyyMMdd"), names = [];
        if (root.day !== today) names.push(`day-${today}`);
        if (Store.shrunk(old, next, root.kind)) names.push(`before-${Qt.formatDateTime(new Date(), "yyyyMMdd-HHmmss")}`);
        const ok = root.older(names, old);
        if (ok) root.day = today;
        return ok;
    }
    function keeps(old) { return root.history && old !== "" && old.length <= 262144; } // older copies of this text are made
    // keeps `old` under these names, the newest 3 of each kind; false = it could not be written
    function older(names, old) {
        if (!root.keeps(old)) return true;
        const base = `${goodFile.path}`.replace(/^file:\/\//, "");
        let ok = true;
        for (const n of names) {
            aside.path = `${base}.${n}`;
            root.error = -1;
            root.read(aside);
            if (root.error === FileViewError.FileNotFound) {
                aside.setText(old);
                root.error = -1;
                if (root.read(aside) !== old || root.error >= 0) { ok = false; break; }
                Quickshell.execDetached(["sh", "-c", "ls -1 \"$1\"* 2>/dev/null | sort -r | tail -n +4 | while IFS= read -r f; do rm -f -- \"$f\"; done", "sh", `${base}.${n.replace(/-.*/, "-")}`]);
            }
        }
        aside.path = "";
        root.error = -1;
        return ok;
    }
    // The newest older copy that has what `emptied` lacks. Not put back by itself (it may have been emptied on purpose): the
    // user is told and can do it with one click. It stays as a "before" copy, so later days don't push it out.
    property string emptied: ""
    function lookBack(t) { // only for the settings: the button puts config.json back
        if (root.freshHint === "") return;
        root.emptied = t;
        copies.running = true;
    }
    function offer(names) {
        for (const n of names) {
            aside.path = n;
            root.error = -1;
            const t = root.read(aside), ok = root.error < 0 && root.good(t) && root.whole(t), more = ok ? root.refill(root.emptied, t) : null;
            aside.path = "";
            root.error = -1;
            if (!more) continue;
            const own = `before-${Qt.formatDateTime(new Date(), "yyyyMMdd-HHmmss")}`, base = `${goodFile.path}`.replace(/^file:\/\//, "");
            const from = !n.startsWith(`${base}.before-`) && root.older([own], t) ? `${base}.${own}` : n;
            root.tell(`Your ${root.name()} were emptied`, `${more.lost} values are missing, in the last good copy too. An older copy still has them: ${from.replace(root.home, "~")}`, from);
            return;
        }
    }
    Process {
        id: copies
        command: ["sh", "-c", "ls -1t \"$1\".before-* \"$1\".day-* 2>/dev/null; :", "sh", `${goodFile.path}`.replace(/^file:\/\//, "")]
        stdout: StdioCollector { onStreamFinished: root.offer(text.split("\n").filter(n => n !== "")) }
    }
    property string day: ""
    property int error: -1
    function start() { root.ready = true; }

    function damaged(t) {
        const where = t === "" ? "" : root.keep();
        if (where === "" && t !== "") { // no room for the copy: leave the file alone
            root.ready = false;
            root.tell(`Your ${root.name()} is damaged`, `There was no room to keep a copy, so ${root.plainPath} was left as it is and changes are not saved.`);
            root.loadFailed(FileViewError.Unknown);
            return;
        }
        const kept = where === "" ? "The file was empty." : `The damaged file is kept as ${where}`;
        root.onDisk = t;
        if (root.ready) { // it was fine until now: go on with what we have; the next change writes a good file
            root.tell(`Your ${root.name()} file has an error`, `The last good version stays in use. ${kept}`);
            return;
        }
        let back = root.goodText();
        const whole = back !== "";
        if (!whole) back = Store.salvage(t, root.kind);
        if (!root.good(back)) back = "";
        root.start();
        if (back === "") {
            root.tell(`Your ${root.name()} file was damaged`, `Nothing in it could be read. ${kept}`);
            root.dirty = false;
            root.now = "";
            if (root.whole) root.lookBack("{}");
            root.loadFailed(FileViewError.FileNotFound);
            return;
        }
        root.tell(`Your ${root.name()} file was damaged`, `${whole ? "The last good copy was put back." : "What could be read was kept."} ${kept}`);
        if (root.whole && !root.whole(back)) root.lookBack(back);
        root.now = back;
        root.dirty = true;
        root.loaded();
    }
    // a copy of the file as it is now, next to it (the newest 5 stay); "" = it could not be written
    function keep() {
        const p = `${root.plainPath}.broken-${Qt.formatDateTime(new Date(), "yyyyMMdd-HHmmss")}`;
        aside.path = p;
        aside.setData(file.data());
        root.error = -1;
        const ok = root.read(aside) === file.text() && root.error < 0;
        aside.path = "";
        if (!ok) return "";
        Quickshell.execDetached(["sh", "-c", "ls -1t \"$1\".broken-* 2>/dev/null | tail -n +6 | while IFS= read -r f; do rm -f -- \"$f\"; done", "sh", root.plainPath]);
        return p.replace(root.home, "~");
    }

    function write() {
        if (!root.ready || !root.dirty || root.writing || `${file.path}` === "") return;
        if (root.now === root.onDisk && root.failures === 0) { root.dirty = false; root.saved(); return; }
        root.error = -1;
        const before = root.read(file); // also: FileView drops a text equal to the last one, even when that one never reached the disk
        if (root.error < 0 && before !== root.onDisk && before !== root.now) { root.load(); return; } // somebody else was first
        root.dirty = false;
        root.writing = true;
        root.sending = root.now;
        root.sentOk = true;
        root.between = "";
        const there = before === root.sending;
        if (!there) file.setText(root.sending);
        if (there || file.blockWrites) root.written(root.sentOk);
    }
    property string sending: ""
    property string beforeOurs: "" // the file before our last write, and when that was
    property double wroteAt: 0
    property bool sentOk: true
    function written(ok) {
        if (!root.writing) return;
        root.writing = false;
        root.error = -1;
        const there = root.read(file);
        // FileView also says "saved" when the disk was full: then the old text is still there
        if (ok && root.error < 0 && (there !== root.onDisk || there === root.sending || root.works())) {
            root.beforeOurs = root.onDisk;
            root.wroteAt = Date.now();
            root.onDisk = root.sending;
            root.failures = 0;
            goodDelay.restart();
            root.saved();
            const under = root.between, from = root.beforeOurs;
            root.between = "";
            if (there !== root.sending) { root.load(); return; } // somebody else wrote right after us
            if (under !== "" && !(root.refill && root.refill(under, root.now))) { // ours went over what somebody wrote in the same moment
                root.both(from, under);
                if (root.now !== root.onDisk) root.dirty = true;
            }
        } else {
            root.dirty = true;
            if (root.failures++ === 0) { Store.shared.unsaved.push(root.name()); together.restart(); }
            retry.restart();
            return;
        }
        root.write();
    }
    // The old text is there again: did our write fail, or did somebody put it back? Only a second file of the same size can tell.
    function works() {
        const p = `${root.plainPath}.check`;
        aside.path = p;
        aside.setText(root.sending);
        const e = root.error;
        root.error = -1;
        const ok = root.read(aside) === root.sending && root.error < 0;
        root.error = e;
        aside.path = "";
        Quickshell.execDetached(["rm", "-f", "--", p]);
        return ok;
    }
    // several files at once give one message that names them all
    Timer {
        id: together
        interval: 1500
        onTriggered: {
            const all = Array.from(new Set(Store.shared.unsaved));
            Store.shared.unsaved = [];
            if (all.length > 0) root.tell(`Not saved: ${all.join(", ")}`, "The files can't be written. Is the disk full? It is tried again every 15 seconds; what is not saved by then is lost when you log out.");
        }
    }
    Timer { id: retry; interval: 15000; onTriggered: root.write() }

    FileView {
        id: file
        preload: false
        blockAllReads: true
        printErrors: false
        watchChanges: root.watch
        onFileChanged: {
            if (root.watch) root.peek();
            seen.restart();
        }
        onLoadFailed: error => root.error = error
        // later: inside this signal a read would still return the text that was sent, not what the disk holds
        onSaved: { root.sentOk = true; if (!file.blockWrites) Qt.callLater(root.written, true); }
        onSaveFailed: { root.sentOk = false; if (!file.blockWrites) Qt.callLater(root.written, false); }
    }
    Timer {
        id: seen
        interval: 50
        onTriggered: {
            if (root.writing) { seen.restart(); return; }
            root.error = -1;
            const t = root.read(file);
            if (root.error < 0 && t === root.onDisk) return; // our own write
            // gone or emptied: maybe somebody is just putting another one there
            if (!root.waited && root.refill && (root.error === FileViewError.FileNotFound || root.error < 0 && root.refill(t, root.now))) {
                root.waited = true;
                again.restart();
                return;
            }
            root.waited = false;
            root.load();
        }
    }
    property bool waited: false
    Timer { id: again; interval: 700; onTriggered: seen.restart() }
    FileView { id: aside; preload: false; blockAllReads: true; blockWrites: true; printErrors: false; onLoadFailed: error => root.error = error }
    FileView { id: goodFile; preload: false; blockAllReads: true; printErrors: false; onLoadFailed: error => root.error = error }
    function keepGood() {
        if (root.pending || root.onDisk === "" || !root.good(root.onDisk)) return;
        if (!Store.shared.closed) { // chats and notes are among them: nobody else on this computer reads them
            Store.shared.closed = true;
            Quickshell.execDetached(["sh", "-c", "mkdir -p -- \"$1\" && chmod 700 -- \"$1\"", "sh", goodFile.path.replace(/^file:\/\//, "").replace(/\/[^\/]*$/, "")]);
        }
        const old = root.goodText();
        if (old === root.onDisk) return;
        if (root.refill && root.refill(root.onDisk, old)) return; // lost a lot: never over the good one
        if (!root.remember(old, root.onDisk)) return;
        goodFile.setText(root.onDisk);
    }
    Timer {
        id: goodDelay
        interval: 3000
        onTriggered: root.keepGood()
    }

    readonly property string freshHint: root.plainPath.endsWith("/nexusos/config.json") ? "\nTo start fresh with all defaults, run this in a terminal: nexus-config-set --reset" : ""
    function name() { return root.label || root.plainPath.split("/").pop(); }
    function tell(title, body, restore) { // restore = path of an older copy: with a button that puts it back
        console.warn(`[store] ${title}. ${body}`);
        // at login the notification server may not be up yet
        Quickshell.execDetached(["sh", "-c", "for i in 1 2 3 4 5 6 7 8 9 10; do notify-send -a NexusOS -i dialog-warning-symbolic ${3:+-u critical -h \"string:x-nexus-restore:$3\"} -- \"$1\" \"$2\" 2>/dev/null && exit; sleep 2; done", "sh", title, body, restore ?? ""]);
    }

    onPlainPathChanged: {
        if (!root.completed) return;
        root.flush(); // what still waits belongs to the file before (file.path changes in load())
        if (goodDelay.running) {
            goodDelay.stop();
            goodFile.blockWrites = true;
            root.keepGood();
            goodFile.blockWrites = false;
        }
        root.ready = root.dirty = false;
        root.failures = 0;
        root.now = root.onDisk = "";
        root.load();
    }
    readonly property var atEnd: () => root.flush()
    Component.onCompleted: { root.completed = true; Store.atEnd.push(root.atEnd); root.load(); }
    // not reached inside a singleton (nothing runs in one while the shell ends): StoreFlush does those
    Component.onDestruction: { root.flush(); Store.atEnd.splice(Store.atEnd.indexOf(root.atEnd), 1); }
}
