// From end4-pC (https://github.com/pctrade/end4-pC, GPL-3.0), services/LyricsService.qml
pragma Singleton
import QtQuick
import Quickshell
import qs.modules.common.request
import qs.services

// The lines of the song that plays and the one that is sung now. Asked for only while a view shows them (users > 0).
Singleton {
    id: root

    property int users: 0
    readonly property var player: MprisController.activePlayer
    readonly property string title: root.player?.trackTitle ?? ""
    readonly property string artist: root.player?.trackArtist ?? ""
    readonly property string song: root.title === "" ? "" : `${root.artist}\n${root.title}`
    readonly property bool playing: root.player?.isPlaying ?? false

    property string status: "none" // "none" (no song) | "loading" | "missing" | "ok"
    property string loaded: ""     // the song that `lines` belongs to
    property real askedAt: 0
    property var lines: []         // [[seconds, text], ...]
    property int current: -1

    readonly property int before: 3
    function lineAt(slot: int): string { // slot 0..6, 3 is the current line
        const l = root.lines[root.current - root.before + slot];
        return l === undefined ? "" : l[1] || "♪";
    }

    readonly property real lead: 0.15
    property real position: 0
    property real readAt: 0
    function now(): real { return root.playing ? root.position + (Date.now() - root.readAt) / 1000 : root.position; }
    function read(): void {
        if (!root.player) return;
        root.player.positionChanged();
        settle.restart();
    }
    function update(): void {
        next.stop();
        if (root.status !== "ok" || root.users <= 0) return;
        const at = root.now() + root.lead;
        let low = 0, high = root.lines.length - 1, i = -1;
        while (low <= high) {
            const mid = (low + high) >> 1;
            if (root.lines[mid][0] <= at) { i = mid; low = mid + 1; } else high = mid - 1;
        }
        root.current = i;
        const n = root.lines[i + 1];
        if (!root.playing || !n) return;
        next.interval = Math.max(20, Math.ceil((n[0] - at) * 1000));
        next.start();
    }
    Timer { id: settle; interval: 80; onTriggered: { root.position = root.player?.position ?? 0; root.readAt = Date.now(); root.update(); } }
    Timer { id: next; onTriggered: root.update() }
    Timer { interval: 4000; repeat: true; running: root.users > 0 && root.status === "ok" && root.playing; onTriggered: root.read() }

    function ask(): void {
        if (root.users <= 0 || root.song === root.loaded) return;
        fetcher.cancel();
        next.stop();
        root.lines = [];
        root.current = -1;
        root.loaded = root.song;
        if (root.title === "" || root.artist === "") { root.status = root.title === "" ? "none" : "missing"; return; }
        root.status = "loading";
        root.askedAt = Date.now();
        fetcher.song = root.song;
        fetcher.ask(["timeout", "60", "python3", Quickshell.shellPath("setups/shapes/lyrics/lyrics.py"),
            `${Quickshell.env("HOME")}/.cache/nexus/lyrics`, root.title, root.artist, String(Math.floor(root.player?.lengthSupported ? root.player.length : 0))]);
    }
    Request {
        id: fetcher
        property string song: ""
        onAnswered: text => {
            if (fetcher.song !== root.song) return;
            let l = [];
            try { l = JSON.parse(text) ?? []; } catch (e) {}
            root.lines = l;
            root.status = l.length > 0 ? "ok" : "missing";
            root.read();
        }
    }
    Timer { id: soon; interval: 200; onTriggered: root.ask() } // title and artist change one after the other
    onSongChanged: soon.restart()
    onUsersChanged: {
        if (root.users <= 0) { next.stop(); return; }
        if (root.status === "missing" && Math.abs(Date.now() - root.askedAt) > 600000) root.loaded = ""; // there may have been no connection
        root.ask();
        root.read();
    }
    onPlayingChanged: root.read()
    Connections { target: root.player; function onPostTrackChanged() { root.read(); } function onPositionChanged() { settle.restart(); } } // also a jump in a paused song
}
