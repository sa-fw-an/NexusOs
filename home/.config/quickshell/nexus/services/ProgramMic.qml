import QtQuick
import Quickshell
import Quickshell.Io

// The default microphone when a program makes it (noise filter, virtual cable; media class Audio/Source/Virtual). Quickshell gives
// such a node no `audio`, so its volume and mute are read and set with wpctl. Same two properties as PwNodeAudio: read or write them.
Scope {
    id: root
    property bool on: false        // the default microphone is such a one
    property string node: ""       // which one: another is read afresh
    readonly property alias audio: values
    readonly property bool known: root.on && values.read // before the first answer nothing is claimed
    property string tool: "wpctl"
    property var watcher: ["pactl", "subscribe"]

    QtObject {
        id: values
        property real volume: 0
        property bool muted: false
        property bool read: false
        property real gotVolume: 0 // as last heard; anything else was set here
        property bool gotMuted: false
        onVolumeChanged: if (volume !== gotVolume) root.send()
        onMutedChanged: if (muted !== gotMuted) root.send()
    }
    function look(): void {
        if (!root.on || setter.running) return;
        if (getter.running) getter.again = true;
        else getter.running = true;
    }
    function send(): void {
        if (!root.on || !values.read) return;
        if (setter.running) { setter.again = true; return; }
        values.gotVolume = values.volume; values.gotMuted = values.muted;
        setter.command = ["sh", "-c", '"$1" set-volume @DEFAULT_AUDIO_SOURCE@ "$2"; "$1" set-mute @DEFAULT_AUDIO_SOURCE@ "$3"', "mic",
            root.tool, Math.max(0, values.volume).toFixed(4), values.muted ? "1" : "0"];
        setter.running = true;
    }
    function restart(): void { values.read = false; getter.again = getter.running; root.look(); }
    onOnChanged: root.restart()
    onNodeChanged: root.restart()

    Process {
        id: getter
        property bool again: false
        command: [root.tool, "get-volume", "@DEFAULT_AUDIO_SOURCE@"]
        environment: ({ LC_ALL: "C" })
        stdout: StdioCollector {
            onStreamFinished: {
                const m = text.match(/([0-9.]+)( \[MUTED\])?/);
                if (!m || getter.again || setter.running) return; // asked before the last change
                values.gotVolume = parseFloat(m[1]); values.gotMuted = !!m[2];
                values.volume = values.gotVolume; values.muted = values.gotMuted;
                values.read = true;
            }
        }
        onExited: if (getter.again) { getter.again = false; root.look(); }
    }
    Process {
        id: setter
        property bool again: false
        onExited: { if (setter.again) { setter.again = false; root.send(); } else root.look(); }
    }
    Process { // says when a source changes; runs only for such a microphone
        id: listener
        running: root.on
        command: root.watcher
        environment: ({ LC_ALL: "C" })
        onStarted: late.restart()
        stdout: SplitParser { onRead: line => { if (/ on source #/.test(line)) settle.restart(); } }
        onExited: if (root.on) retry.start()
    }
    Timer { id: late; interval: 700; onTriggered: root.look() } // what changed before it listened
    Timer { id: settle; interval: 40; onTriggered: root.look() }
    Timer { id: retry; interval: 3000; onTriggered: if (root.on) { listener.running = Qt.binding(() => root.on); root.look(); } }
}
