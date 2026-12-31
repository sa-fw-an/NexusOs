pragma Singleton
pragma ComponentBehavior: Bound

import qs
import qs.services
import qs.services.core
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.request
import qs.services.media.history
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import qs.modules.common.act

/**
 * NexusOS media island: state behind the bar's "♪ Title – Artist" pill and the card that grows
 * out of it (modules/ii/bar/Media.qml + MediaIslandCard.qml).
 *
 *  - open: the card is wanted. mapped: its window exists (stays true while the close animation runs).
 *  - screenName: the screen the card opens on (the clicked bar, or ActiveScreen for IPC).
 *  - spectrum comes from the shared AudioLevels service (one cava, only while audio flows).
 *  - the pill also shows for audio without MPRIS metadata (title = the PipeWire stream's app name).
 *  - http(s) album art is cached in ~/.cache/nexus/media-art (size-capped), file:// is used directly.
 *
 * IPC: qs -c nexus ipc call mediaIsland open|close|toggle
 */
Singleton {
    id: root

    property bool open: false
    property bool mapped: false
    property int viewers: 0 // MediaCardContent instances on screen (island card, Dashboard media tab)
    onViewersChanged: if (viewers > 0) {
        root.resolveArt();
        if (!appsProc.running) appsProc.running = true;
    }
    property string screenName: ""

    readonly property MprisPlayer player: MprisController.activePlayer
    readonly property var players: MprisController.players
    readonly property bool hasMedia: !!root.player && root.player.playbackState !== MprisPlaybackState.Stopped
        && (root.named || root.untitled)
    // a player that plays a file or a stream and never says a title can be paused all the same. It goes by its name then. Most say a title a moment after they start.
    readonly property bool named: (root.player?.trackTitle ?? "").trim() !== ""
    property bool untitled: false
    onNamedChanged: if (root.named) root.untitled = false
    onPlayerChanged: root.untitled = false
    Timer { running: !root.named && root.playing && !root.untitled; interval: 500; onTriggered: root.untitled = true }
    readonly property bool playing: root.player?.isPlaying ?? false
    readonly property int played: MediaHistory.list.length // keeps the list of played tracks going (Dashboard > Media)
    // pill shows for MPRIS media, or for any app currently playing audio
    readonly property bool showPill: root.hasMedia || root.streamNamed || root.leaving || root.timerPill
    // sound and player do not come and go together: sound flows before a player has said its title and a moment after it has
    // quit. Only sound that is alone for half a second goes by the name of its program; until then the last title stays.
    readonly property bool soundAlone: AudioLevels.flowing && !root.hasMedia
    property bool streamNamed: false
    property string lastTitle: ""
    readonly property bool leaving: root.soundAlone && !root.streamNamed && root.lastTitle !== ""
    onSoundAloneChanged: if (!root.soundAlone) { root.streamNamed = false; if (!root.hasMedia) root.lastTitle = ""; }
    onHasMediaChanged: if (!root.hasMedia && !AudioLevels.flowing) root.lastTitle = ""
    readonly property string mediaTitle: root.hasMedia ? (StringUtils.cleanMusicTitle(root.player.trackTitle) || root.playerName(root.player)) : ""
    readonly property string mediaArtist: root.hasMedia ? StringUtils.oneLine(root.player.trackArtist) : ""
    onMediaTitleChanged: if (root.mediaTitle !== "" && root.named) root.lastTitle = root.mediaTitle
    Timer { running: root.soundAlone; interval: 500; onTriggered: { root.streamNamed = true; root.lastTitle = ""; } }
    // pomodoro as the pill's resting state when nothing plays, and ahead of media while Focus mode is on
    readonly property bool timerPill: TimerService.pomodoroRunning && ((GlobalStates.focusMode ?? false) || (!root.hasMedia && !root.streamNamed && !root.leaving))
    readonly property real timerFraction: TimerService.pomodoroLapDuration > 0 ? TimerService.pomodoroSecondsLeft / TimerService.pomodoroLapDuration : 0
    readonly property string timerText: {
        const s = Math.max(0, TimerService.pomodoroSecondsLeft);
        const phase = TimerService.pomodoroBreak ? Translation.tr("Break") : Translation.tr("Focus");
        return `${phase} · ${Math.floor(s / 60)}:${(s % 60) < 10 ? "0" : ""}${s % 60}`;
    }
    // what sounds, for the cards; the pill's own words (title, artist) may be the timer
    readonly property string songTitle: root.hasMedia ? root.mediaTitle : root.leaving ? root.lastTitle : root.streamNamed ? AudioLevels.streamApp : ""
    readonly property string title: root.timerPill ? root.timerText : root.songTitle
    readonly property string artist: root.timerPill ? "" : root.mediaArtist

    // ---- open / close ------------------------------------------------------------------------
    // the standard bar at a side has no pill for the card to grow out of: there the music controls open instead
    readonly property bool cardless: Config.options.bar.vertical && !Setups.has("bar") && !Setups.has("dashboard")
    onCardlessChanged: if (cardless && mapped) { root.open = false; root.mapped = false; }
    function show(name) {
        if (root.cardless) { GlobalStates.mediaControlsOpen = true; return; }
        root.screenName = Screens.has(name) ? name : ActiveScreen.name;
        root.mapped = true;
        root.open = true;
        if (!appsProc.running) appsProc.running = true;
    }
    function hide() {
        root.open = false;
        if (root.cardless) GlobalStates.mediaControlsOpen = false;
    }
    signal pageClosed() // a setup that shows the music on a page of its own closes that page
    function toggle(name) {
        if (root.cardless ? GlobalStates.mediaControlsOpen : root.open && (!name || name === root.screenName)) root.hide();
        else root.show(name);
    }
    // called by the card once its close animation has finished
    function closed() { if (!root.open) root.mapped = false; }
    Connections { // its screen is gone, and the card with it
        target: Screens
        function onScreensChanged() { if (root.mapped && !Screens.has(root.screenName)) { root.open = false; root.mapped = false; } }
    }

    IpcHandler {
        target: "mediaIsland"
        function open(): void { root.show(""); }
        function close(): void { root.hide(); }
        function toggle(): void { root.toggle(""); }
        function status(): string {
            return JSON.stringify({ open: root.open, mapped: root.mapped, screen: root.screenName, player: root.playerName(root.player),
                title: root.title, playing: root.playing, audio: AudioLevels.flowing, stream: AudioLevels.streamApp, cava: AudioLevels.active, silenced: AudioLevels.silenced });
        }
    }

    // ---- controls ----------------------------------------------------------------------------
    readonly property bool playerVolume: !!root.player && root.player.volumeSupported && root.player.canControl
    readonly property bool canVolume: root.playerVolume || !!Audio.sink?.audio // neither: nothing to turn
    readonly property real volume: root.playerVolume ? root.player.volume : (Audio.sink?.audio?.volume ?? 0)
    function setVolume(v) {
        v = Math.max(0, Math.min(root.playerVolume ? 1 : Math.max(Audio.volumeCeiling, root.volume), v));
        if (root.playerVolume) root.player.volume = v;
        else Audio.setLevel(Audio.sink?.audio, v);
    }
    function toggleMute() {
        if (root.playerVolume) {
            if (root.player.volume > 0) { root._unmuteVolume = root.player.volume; root.player.volume = 0; }
            else root.player.volume = root._unmuteVolume > 0 ? root._unmuteVolume : 0.5;
        } else if (Audio.sink?.audio) {
            Audio.sink.audio.muted = !Audio.sink.audio.muted;
        }
    }
    property real _unmuteVolume: 0.5
    readonly property bool muted: root.playerVolume ? root.volume <= 0 : (Audio.sink?.audio?.muted ?? false)

    function seekTo(seconds) {
        if (!root.player?.canSeek) return;
        const length = MprisController.lengthOf(root.player); // 0: a stream
        root.player.position = Math.max(0, length > 0 ? Math.min(length, seconds) : seconds);
    }
    function seekBy(delta) {
        if (!root.player?.canSeek) return;
        root.seekTo(root.player.position + delta);
    }

    // ---- album art ---------------------------------------------------------------------------
    readonly property string artDir: `${FileUtils.trimFileProtocol(Directories.home)}/.cache/nexus/media-art`
    readonly property string artUrl: { // some players give a bare path: as an address it breaks on "#" and "%"
        const url = root.player?.trackArtUrl ?? "";
        return url.startsWith("/") ? FileUtils.fileUrl(url) : url;
    }
    property string artSource: ""
    onArtUrlChanged: root.resolveArt()
    onMappedChanged: if (mapped) root.resolveArt()
    function resolveArt() {
        const url = root.artUrl;
        if (artProc.busy && artProc.url === url) return; // already on it
        artProc.cancel();
        if (!url) { root.artSource = ""; return; }
        if (url.startsWith("data:image/")) { // embedded cover (e.g. mpv-mpris): decode into the cache
            const comma = url.indexOf(",");
            if (comma < 0 || url.length > 6000000 || url.slice(0, comma).indexOf("base64") < 0) { root.artSource = url; return; }
            if (!root.mapped && root.viewers <= 0) { root.artSource = ""; return; }
            const target = `${root.artDir}/${Qt.md5(url)}`;
            if (artDataProc.url === url && (artDataProc.busy || artB64.pending)) return; // already on it
            artDataProc.cancel();
            artDataProc.target = target;
            artDataProc.url = url;
            artDataProc.kept = artB64.sent === url;
            if (artDataProc.kept) { artDataProc.ask(); return; } // written before: the file view stays silent for the same text again
            artB64.sent = url;
            artB64.pending = true;
            artB64.path = "";
            artB64.path = `${target}.b64`;
            artB64.setText(url.slice(comma + 1)); // -> onSaved: decode
            return;
        }
        if (url.startsWith("file://")) { root.artSource = url; return; }
        if (!/^https?:\/\//.test(url)) { root.artSource = ""; return; }
        if (!root.mapped && root.viewers <= 0) { root.artSource = ""; return; } // only fetch while the card is (about to be) shown; the cover of the last song goes
        artProc.url = url;
        artProc.fetch(url, `${root.artDir}/${Qt.md5(url)}`);
    }
    PictureRequest {
        id: artProc
        property string url: ""
        options: ["-4", "--max-time", "15", "--max-filesize", "4000000"]
        onFetched: path => {
            if (artProc.url === root.artUrl) root.artSource = path ? `file://${path}` : "";
            if (path) root.keepArt(path);
        }
    }
    // the cover in use counts as the newest; the cache stays under 24 MB (oldest first)
    function keepArt(path) {
        Quickshell.execDetached(["bash", "-c", 'touch -- "$2"; total=0; for x in $(ls -t "$1"); do s=$(stat -c %s "$1/$x"); total=$((total+s)); [ $total -gt 25165824 ] && rm -f "$1/$x"; done', "art", root.artDir, path]);
    }

    Component.onCompleted: Quickshell.execDetached(["mkdir", "-p", root.artDir])
    // embedded covers arrive as base64 data URLs: write them to a file, decode with base64(1)
    FileView {
        id: artB64
        property bool pending: false
        property string sent: "" // what was written last
        blockWrites: false
        atomicWrites: false
        printErrors: false
        onSaved: { artB64.pending = false; artDataProc.ask(); }
        onSaveFailed: { artB64.pending = false; artB64.sent = ""; }
    }
    Request {
        id: artDataProc
        property string url: ""
        property string target: ""
        property bool kept: false // only looked for in the cache
        command: ["bash", "-c", 'd="$1"; f="$2"; mkdir -p "$d"; if [ ! -s "$f" ]; then base64 -d "$f.b64" > "$f.tmp" 2>/dev/null && [ -s "$f.tmp" ] && mv -f "$f.tmp" "$f"; rm -f "$f.tmp"; fi; rm -f "$f.b64"; [ -s "$f" ] && echo ok',
            "art", root.artDir, target]
        onAnswered: text => {
            const ok = text.trim() === "ok";
            if (!ok && artDataProc.kept) { artB64.sent = ""; root.resolveArt(); return; } // the cache has thrown it out: write it again
            if (artDataProc.url === root.artUrl) root.artSource = ok ? `file://${artDataProc.target}` : "";
            if (ok) root.keepArt(artDataProc.target);
        }
    }

    // ---- music apps (installed ones, at most 3) ----------------------------------------------
    readonly property var appCandidates: [
        { id: "ytmusic", name: "YT Music", icon: "library_music", bin: "brave", cmd: ["brave", "--app=https://music.youtube.com"] },
        { id: "spotify", name: "Spotify", icon: "queue_music", bin: "spotify", cmd: ["spotify"] },
        { id: "songrec", name: "SongRec", icon: "lyrics", bin: "songrec", cmd: ["songrec"] },
        { id: "mpv", name: "mpv", icon: "play_circle", bin: "mpv", cmd: ["mpv", "--player-operation-mode=pseudo-gui"] },
    ]
    property var apps: []
    Process {
        id: appsProc
        command: ["bash", "-c", "for b in " + root.appCandidates.map(a => a.bin).join(" ") + "; do command -v $b >/dev/null && echo $b; done"]
        stdout: StdioCollector {
            onStreamFinished: {
                const found = text.split("\n").filter(s => s.length > 0);
                const now = root.appCandidates.filter(a => found.includes(a.bin)).slice(0, 3); // looked at each time: one may be installed meanwhile
                if (now.map(a => a.bin).join() !== root.apps.map(a => a.bin).join()) root.apps = now;
            }
        }
    }
    function launch(app) {
        Act.launch(app.cmd, Translation.tr("Couldn't open the player"));
        root.hide();
    }

    // ---- helpers -----------------------------------------------------------------------------
    function formatTime(s) { return StringUtils.friendlyTimeForSeconds(isFinite(s) ? s : 0); }
    function playerName(p) {
        if (!p) return "";
        if (p.identity) return p.identity;
        const id = p.desktopEntry || (p.dbusName ?? "").replace("org.mpris.MediaPlayer2.", "").split(".")[0];
        return id.length > 0 ? id.charAt(0).toUpperCase() + id.slice(1) : "Player";
    }
}
