pragma Singleton
pragma ComponentBehavior: Bound

import qs.services
import qs.modules.common
import qs.modules.common.functions
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import Quickshell.Services.Mpris

/**
 * NexusOS shared audio levels: ONE cava process for every visualizer in the shell (bar pill, media
 * card ring, desktop widgets). It reacts to whatever the laptop is playing (cava reads the default
 * PipeWire sink's monitor), not only MPRIS players.
 *
 * Cost rules:
 *  - PipeWire stream nodes (native) + MPRIS playback changes tell us when playback streams
 *    appear / pause / stop; cava runs only while at least one stream is uncorked, and stops 2 s
 *    after the last one goes quiet.
 *  - if cava reads pure silence for 4 s (e.g. a muted tab) it is stopped and re-sampled every 10 s.
 *
 * API (keep it simple, other modules depend on it):
 *   property bool active          cava is running and data is live
 *   property var bars             array of 24 values 0..1 (low -> high frequencies); [] when inactive.
 *                                 15 fps, or 24 fps while fullRateUsers > 0 (cava restarts with
 *                                 ~/.cache/nexus/cava/audio_levels_{15,24}.conf, written at startup).
 *   property int fullRateUsers    a big visualizer on screen does `fullRateUsers++` (and -- when hidden)
 *   signal frame()                emitted per published frame (drive motion from it, not from timers)
 *   property real level           0..1 overall loudness (mean of bars)
 *   property bool flowing         some app is playing audio right now
 *   property string streamApp     application name of the (first) playing stream, e.g. "Brave"
 *   property var streams          [{ app, binary, mediaName }] of uncorked playback streams
 */
Singleton {
    id: root

    readonly property int barCount: 24
    property var bars: []
    property int fullRateUsers: 0
    signal frame()
    property real level: 0
    readonly property bool active: cava.running && root.bars.length > 0

    property var streams: []
    readonly property bool flowing: root.streams.length > 0
    readonly property string streamApp: root.streams.length > 0 ? root.streams[0].app : ""

    // ---- stream detection --------------------------------------------------------------------
    // no long-lived `pactl subscribe` (5 MB process for the whole session). The playback-stream set
    // comes from Quickshell's native PipeWire node list (caelestia services/Audio.qml, DMS
    // PipewireAudioBackend: node.isStream); a change in it, or any MPRIS player starting / pausing,
    // re-reads the uncorked streams once with `pactl list` (corked state is not exposed natively).
    // A paused stream without MPRIS is caught by cava's 4 s silence stop below.
    readonly property string streamKey: Pipewire.nodes.values.filter(n => n?.isStream).map(n => n.id).join(",")
    onStreamKeyChanged: refreshDebounce.restart()
    Instantiator {
        model: Mpris.players
        delegate: Connections {
            required property var modelData
            target: modelData
            function onPlaybackStateChanged() { refreshDebounce.restart(); }
        }
    }
    Timer { id: refreshDebounce; interval: 250; onTriggered: root.refresh() }
    Component.onCompleted: root.refresh()

    function refresh() {
        if (lister.running) { refreshDebounce.restart(); return; }
        lister.running = true;
    }
    Process {
        id: lister
        command: ["timeout", "5", "pactl", "-f", "json", "list", "sink-inputs"]
        stdout: StdioCollector {
            onStreamFinished: {
                let list = [];
                try {
                    list = JSON.parse(text || "[]");
                } catch (e) {
                    list = [];
                }
                const out = [];
                for (const i of list) {
                    if (i.corked) continue;
                    const p = i.properties ?? {};
                    if ((p["media.role"] ?? "") === "event") continue; // notification sounds
                    const bin = p["application.process.binary"] ?? "";
                    let app = p["application.name"] || bin || "Audio";
                    app = app.charAt(0).toUpperCase() + app.slice(1);
                    out.push({ app: app, binary: bin, mediaName: p["media.name"] ?? "" });
                }
                root.streams = out;
            }
        }
    }

    // ---- cava ---------------------------------------------------------------------------------
    property bool holding: false // keeps cava alive 2 s after the last stream stops
    onFlowingChanged: {
        if (flowing) { holdTimer.stop(); root.holding = false; root.silenced = false; }
        else { root.holding = true; holdTimer.restart(); }
    }
    Timer { id: holdTimer; interval: 2000; onTriggered: root.holding = false }

    property bool silenced: false
    property int silentFrames: 0
    Timer { // re-sample a silent stream now and then
        running: root.silenced && root.flowing
        interval: 10000
        onTriggered: root.silenced = false
    }

    property bool restarting: false

    // cava configs live in ~/.cache/nexus/cava (runtime files stay out of the shell folder, whose file
    // watcher would reload the shell). Written once at startup; `source` can be overridden in
    // ~/.cache/nexus/cava/source (one line, e.g. a sink monitor name) for testing.
    readonly property string cfgDir: `${FileUtils.trimFileProtocol(Directories.home)}/.cache/nexus/cava`
    function cavaConfig(fps) {
        return `[general]\nframerate = ${fps}\nautosens = 1\nbars = ${root.barCount}\nsleep_timer = 0\n\n`
            + `[input]\nmethod = pipewire\nsource = SOURCE\n\n`
            + `[output]\nmethod = raw\nraw_target = /dev/stdout\ndata_format = ascii\nascii_max_range = 100\nbar_delimiter = 59\nframe_delimiter = 10\nchannels = mono\nmono_option = average\n\n`
            + `[smoothing]\nnoise_reduction = 77\n`;
    }
    Process {
        id: cfgWriter
        running: true
        command: ["bash", "-c", 'd="$1"; mkdir -p "$d"; src=auto; [ -s "$d/source" ] && src=$(head -1 "$d/source"); '
            + 'for f in 15 24; do printf "%s" "$([ $f = 15 ] && echo "$2" || echo "$3")" | sed "s/SOURCE/$src/" > "$d/.audio_levels_$f.tmp" && mv -f "$d/.audio_levels_$f.tmp" "$d/audio_levels_$f.conf"; done',
            "cfg", root.cfgDir, root.cavaConfig(15), root.cavaConfig(24)]
        onExited: root.configReady = true
    }
    property bool configReady: false
    Timer { id: cavaRestart; interval: 150; onTriggered: root.restarting = false }
    Timer {
        id: cavaAgain
        property int tries: 0 // without a single picture in between
        interval: 3000
        onTriggered: if (cava.wanted && !cava.running) { cavaAgain.tries++; root.restarting = true; cavaRestart.restart(); }
    }

    Process {
        id: cava
        readonly property bool wanted: root.configReady && (root.flowing || root.holding) && !root.silenced && !root.restarting && HyprlandData.screensOn
        running: cava.wanted
        readonly property bool fast: root.fullRateUsers > 0
        onFastChanged: if (running) { root.restarting = true; cavaRestart.restart(); } // pick up the other rate
        command: ["cava", "-p", `${root.cfgDir}/audio_levels_${fast ? 24 : 15}.conf`]
        onRunningChanged: {
            root.silentFrames = 0;
            if (!running) { root.bars = []; root.level = 0; }
        }
        onExited: if (cava.wanted && cavaAgain.tries < 5) cavaAgain.restart() // it ended by itself: the sound server started again, or it crashed
        stdout: SplitParser {
            onRead: data => {
                const parts = data.split(";");
                const out = [];
                let sum = 0;
                for (let i = 0; i < parts.length; i++) {
                    if (parts[i] === "") continue;
                    const v = parseInt(parts[i]);
                    if (isNaN(v)) continue;
                    out.push(v / 100);
                    sum += v;
                }
                if (out.length === 0) return;
                root.bars = out;
                cavaAgain.tries = 0;
                root.level = sum / out.length / 100;
                root.frame();
                if (sum === 0) {
                    if (++root.silentFrames > (cava.fast ? 96 : 60)) root.silenced = true; // ~4 s
                } else {
                    root.silentFrames = 0;
                }
            }
        }
    }
}
