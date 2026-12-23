pragma Singleton
pragma ComponentBehavior: Bound
import qs.services
import qs.modules.common
import qs.modules.common.functions
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris

// What was played lately (Dashboard > Media), newest first: [{ title, artist, app, entry, url, at }], at most 30, in
// ~/.local/share/nexus/media-history.json. A track counts after 10 s of playing, so skipping through leaves nothing.
Singleton {
    id: root
    property var list: []
    readonly property MprisPlayer player: MprisController.activePlayer
    readonly property string track: root.player?.isPlaying && (root.player.trackTitle ?? "") !== "" ? `${root.player.trackTitle}\n${root.player.trackArtist ?? ""}` : ""
    onTrackChanged: { counts.stop(); if (root.track !== "") counts.start(); }
    Timer { id: counts; interval: 10000; onTriggered: root.add(root.player) }

    function add(p) {
        const title = p?.trackTitle ?? "";
        if (title === "") return;
        const e = { title: title, artist: p.trackArtist ?? "", app: p.identity ?? "", entry: p.desktopEntry ?? "",
            url: `${p.metadata?.["xesam:url"] ?? ""}`, at: Date.now() };
        root.list = [e].concat(root.list.filter(x => x.title !== e.title || x.artist !== e.artist)).slice(0, 30);
        root.save();
    }
    function remove(e) { root.list = root.list.filter(x => x !== e); root.save(); }
    function clear() { root.list = []; root.save(); }
    // back to the page or file it was played from, else the app it was played in
    function open(e) {
        if (/^(https?|file):\/\//.test(e.url)) { Quickshell.execDetached(["xdg-open", e.url]); return; }
        const d = DesktopEntries.byId(e.entry) ?? DesktopEntries.heuristicLookup(e.entry || e.app);
        if (d) d.execute();
    }
    function save() { file.setText(JSON.stringify(root.list, null, 1)); }
    FileView {
        id: file
        path: `${FileUtils.trimFileProtocol(Directories.home)}/.local/share/nexus/media-history.json`
        printErrors: false
        blockLoading: true
        onLoaded: {
            try {
                const l = JSON.parse(text());
                if (Array.isArray(l)) root.list = l.filter(x => x && typeof x.title === "string");
            } catch (e) {}
        }
    }
}
