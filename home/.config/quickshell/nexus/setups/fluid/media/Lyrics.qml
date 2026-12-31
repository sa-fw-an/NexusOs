import qs.services
import QtQuick

// The words of the playing song with their times, from lrclib.net (asked with the title and the artist, only while
// `live`). `index` is the line being sung; it moves with a timer set to the next line, not by polling.
QtObject {
    id: root
    property bool live: true
    readonly property var player: MprisController.activePlayer
    readonly property string title: root.player?.trackTitle ?? ""
    readonly property string artist: root.player?.trackArtist ?? ""
    readonly property string key: root.title === "" ? "" : `${root.artist}\n${root.title}`
    property var lines: [] // [{ at: seconds, text }]
    property int index: -1
    property string status: "" // "" | "loading" | "ready" | "none"
    property string askedKey: ""
    function line(offset: int): string { return root.lines[root.index + offset]?.text ?? ""; }

    readonly property string wanted: root.live ? root.key : root.askedKey
    onWantedChanged: Qt.callLater(root.ask)
    Component.onCompleted: root.ask()
    function ask(): void {
        if (!root.live || root.key === root.askedKey) return;
        limit.stop();
        root.askedKey = root.key;
        root.lines = [];
        root.index = -1;
        if (root.key === "" || root.artist === "") { root.status = root.key === "" ? "" : "none"; return; }
        root.status = "loading";
        const asked = root.key, request = new XMLHttpRequest();
        request.onreadystatechange = () => {
            if (request.readyState !== XMLHttpRequest.DONE || asked !== root?.askedKey || root.status !== "loading") return;
            limit.stop();
            if (request.status !== 200) { root.giveUp(); return; }
            let found = [];
            try {
                const all = JSON.parse(request.responseText), length = MprisController.lengthOf(root.player);
                const synced = (Array.isArray(all) ? all : []).filter(a => a.syncedLyrics);
                const best = synced.sort((a, b) => Math.abs(a.duration - length) - Math.abs(b.duration - length))[0]; // the same recording has the same length
                found = root.parse(best?.syncedLyrics ?? "");
            } catch (e) {}
            root.lines = found;
            root.status = found.length > 0 ? "ready" : "none";
            root.follow();
        };
        request.open("GET", `https://lrclib.net/api/search?track_name=${encodeURIComponent(root.title)}&artist_name=${encodeURIComponent(root.artist)}`);
        request.send();
        limit.restart();
    }
    readonly property Timer limit: Timer { interval: 20000; onTriggered: if (root.status === "loading") root.giveUp() } // an answer that never comes
    function giveUp(): void { root.status = "none"; root.askedKey = ""; } // asked again the next time somebody looks
    function parse(text: string): var {
        const out = [];
        for (const row of text.split("\n")) {
            const words = row.replace(/\[[^\]]*\]/g, "").trim();
            const stamp = /\[(\d+):(\d+(?:\.\d+)?)\]/g; // a repeated line has several times
            let m;
            while ((m = stamp.exec(row)) !== null) out.push({ at: parseInt(m[1]) * 60 + parseFloat(m[2]), text: words || "♪" });
        }
        return out.sort((a, b) => a.at - b.at);
    }

    readonly property bool running: root.live && root.lines.length > 0 && (root.player?.isPlaying ?? false)
    onRunningChanged: root.follow()
    function follow(): void {
        next.stop();
        if (root.lines.length === 0) return;
        const now = root.player?.position ?? 0;
        let i = -1;
        while (i + 1 < root.lines.length && root.lines[i + 1].at <= now + 0.05) i++;
        root.index = i;
        if (!root.running) return;
        // at the latest after two seconds: the player may have jumped
        const wait = i + 1 < root.lines.length ? (root.lines[i + 1].at - now) * 1000 : 2000;
        next.interval = Math.max(60, Math.min(2000, wait));
        next.start();
    }
    readonly property Timer next: Timer { onTriggered: root.follow() }
}
