pragma Singleton
pragma ComponentBehavior: Bound

import qs
import qs.services
import qs.services.core
import qs.modules.common
import qs.modules.common.functions
import qs.services.media.history
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris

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
        if (!appsProc.done && !appsProc.running) appsProc.running = true;
    }
    property string screenName: ""

    readonly property MprisPlayer player: MprisController.activePlayer
    readonly property var players: MprisController.players
    readonly property bool hasMedia: !!root.player && root.player.playbackState !== MprisPlaybackState.Stopped
        && ((root.player.trackTitle ?? "").length > 0)
    readonly property bool playing: root.player?.isPlaying ?? false
    readonly property int played: MediaHistory.list.length // keeps the list of played tracks going (Dashboard > Media)
    // pill shows for MPRIS media, or for any app currently playing audio
    readonly property bool showPill: root.hasMedia || AudioLevels.flowing || root.timerPill
    // pomodoro as the pill's resting state when nothing plays, and ahead of media while Focus mode is on
    readonly property bool timerPill: TimerService.pomodoroRunning && ((GlobalStates.focusMode ?? false) || (!root.hasMedia && !AudioLevels.flowing))
    readonly property real timerFraction: TimerService.pomodoroLapDuration > 0 ? TimerService.pomodoroSecondsLeft / TimerService.pomodoroLapDuration : 0
    readonly property string timerText: {
        const s = Math.max(0, TimerService.pomodoroSecondsLeft);
        const phase = TimerService.pomodoroBreak ? Translation.tr("Break") : Translation.tr("Focus");
        return `${phase} · ${Math.floor(s / 60)}:${(s % 60) < 10 ? "0" : ""}${s % 60}`;
    }
    readonly property string title: (root.timerPill && (GlobalStates.focusMode ?? false)) ? root.timerText : root.hasMedia ? (StringUtils.cleanMusicTitle(root.player.trackTitle) || root.player.trackTitle)
        : AudioLevels.flowing ? AudioLevels.streamApp : root.timerPill ? root.timerText : ""
    readonly property string artist: (root.hasMedia && !root.timerPill) ? (root.player.trackArtist ?? "") : ""

    // ---- open / close ------------------------------------------------------------------------
    function show(name) {
        root.screenName = Screens.has(name) ? name : ActiveScreen.name;
        root.mapped = true;
        root.open = true;
        if (!appsProc.done && !appsProc.running) appsProc.running = true;
    }
    function hide() { root.open = false; }
    function toggle(name) {
        if (root.open && (!name || name === root.screenName)) root.hide();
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
    readonly property real volume: root.playerVolume ? root.player.volume : (Audio.sink?.audio?.volume ?? 0)
    function setVolume(v) {
        v = Math.max(0, Math.min(1, v));
        if (root.playerVolume) root.player.volume = v;
        else if (Audio.sink?.audio) Audio.sink.audio.volume = v;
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
        root.player.position = Math.max(0, Math.min(root.player.length || 0, seconds));
    }
    function seekBy(delta) {
        if (!root.player?.canSeek) return;
        root.seekTo(root.player.position + delta);
    }

    // ---- album art ---------------------------------------------------------------------------
    readonly property string artDir: `${FileUtils.trimFileProtocol(Directories.home)}/.cache/nexus/media-art`
    readonly property string artUrl: root.player?.trackArtUrl ?? ""
    property string artSource: ""
    onArtUrlChanged: root.resolveArt()
    onMappedChanged: if (mapped) root.resolveArt()
    function resolveArt() {
        const url = root.artUrl;
        if (!url) { root.artSource = ""; return; }
        if (url.startsWith("data:image/")) { // embedded cover (e.g. mpv-mpris): decode into the cache
            const comma = url.indexOf(",");
            if (comma < 0 || url.length > 6000000 || url.slice(0, comma).indexOf("base64") < 0) { root.artSource = url; return; }
            if (!root.mapped && root.viewers <= 0) return;
            const target = `${root.artDir}/${Qt.md5(url)}`;
            if (artDataProc.url === url && (artDataProc.running || artB64.pending)) return; // already on it
            artDataProc.running = false;
            artDataProc.target = target;
            artDataProc.url = url;
            artB64.pending = true;
            artB64.path = `${target}.b64`;
            artB64.setText(url.slice(comma + 1)); // -> onSaved: decode
            return;
        }
        if (url.startsWith("file://") || url.startsWith("/")) { root.artSource = url.startsWith("/") ? `file://${url}` : url; return; }
        if (!/^https?:\/\//.test(url)) { root.artSource = ""; return; }
        if (!root.mapped && root.viewers <= 0) return; // only fetch while the card is (about to be) shown
        const file = `${root.artDir}/${Qt.md5(url)}`;
        artProc.target = file;
        artProc.url = url;
        artProc.running = false;
        artProc.running = true;
    }
    Process {
        id: artProc
        property string url: ""
        property string target: ""
        // fetch once (max 4 MB), then keep the cache under 24 MB (oldest first)
        command: ["bash", "-c", 'd="$1"; f="$2"; mkdir -p "$d"; [ -s "$f" ] || curl -4 -sSL --max-time 15 --max-filesize 4000000 "$3" -o "$f.tmp" && mv -f "$f.tmp" "$f" 2>/dev/null; rm -f "$f.tmp"; [ -s "$f" ] && touch "$f"; '
            + 'total=0; for x in $(ls -t "$d"); do s=$(stat -c %s "$d/$x"); total=$((total+s)); [ $total -gt 25165824 ] && rm -f "$d/$x"; done; [ -s "$f" ] && echo ok',
            "art", root.artDir, target, url]
        stdout: StdioCollector {
            onStreamFinished: {
                if (artProc.url === root.artUrl) root.artSource = text.trim() === "ok" ? `file://${artProc.target}` : "";
            }
        }
    }

    Component.onCompleted: Quickshell.execDetached(["mkdir", "-p", root.artDir])
    // embedded covers arrive as base64 data URLs: write them to a file, decode with base64(1)
    FileView {
        id: artB64
        property bool pending: false
        blockWrites: false
        atomicWrites: false
        printErrors: false
        onSaved: { artB64.pending = false; artDataProc.running = true; }
        onSaveFailed: artB64.pending = false
    }
    Process {
        id: artDataProc
        property string url: ""
        property string target: ""
        command: ["bash", "-c", 'd="$1"; f="$2"; mkdir -p "$d"; if [ -s "$f" ]; then touch "$f"; else base64 -d "$f.b64" > "$f.tmp" 2>/dev/null && [ -s "$f.tmp" ] && mv -f "$f.tmp" "$f"; rm -f "$f.tmp"; fi; rm -f "$f.b64"; '
            + 'total=0; for x in $(ls -t "$d"); do s=$(stat -c %s "$d/$x"); total=$((total+s)); [ $total -gt 25165824 ] && rm -f "$d/$x"; done; [ -s "$f" ] && echo ok',
            "art", root.artDir, target]
        stdout: StdioCollector {
            onStreamFinished: {
                if (artDataProc.url === root.artUrl) root.artSource = text.trim() === "ok" ? `file://${artDataProc.target}` : "";
            }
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
        property bool done: false
        command: ["bash", "-c", "for b in " + root.appCandidates.map(a => a.bin).join(" ") + "; do command -v $b >/dev/null && echo $b; done"]
        stdout: StdioCollector {
            onStreamFinished: {
                const found = text.split("\n").filter(s => s.length > 0);
                root.apps = root.appCandidates.filter(a => found.includes(a.bin)).slice(0, 3);
                appsProc.done = true;
            }
        }
    }
    function launch(app) {
        Quickshell.execDetached(app.cmd);
        root.hide();
    }

    // ---- helpers -----------------------------------------------------------------------------
    function formatTime(s) {
        if (!isFinite(s) || s < 0) s = 0;
        s = Math.floor(s);
        const h = Math.floor(s / 3600), m = Math.floor((s % 3600) / 60), sec = s % 60;
        const ss = sec < 10 ? `0${sec}` : `${sec}`;
        if (h > 0) return `${h}:${m < 10 ? "0" + m : m}:${ss}`;
        return `${m}:${ss}`;
    }
    function playerName(p) {
        if (!p) return "";
        if (p.identity) return p.identity;
        const id = p.desktopEntry || (p.dbusName ?? "").replace("org.mpris.MediaPlayer2.", "").split(".")[0];
        return id.length > 0 ? id.charAt(0).toUpperCase() + id.slice(1) : "Player";
    }
}
