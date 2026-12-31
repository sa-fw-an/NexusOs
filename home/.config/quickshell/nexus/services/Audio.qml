pragma Singleton
pragma ComponentBehavior: Bound
import qs.modules.common
import QtQuick
import Quickshell
import Quickshell.Services.Pipewire

/**
 * The default PipeWire sink and source.
 */
Singleton {
    id: root

    // Other properties
    property bool ready: Pipewire.defaultAudioSink?.ready ?? false
    property PwNode sink: Pipewire.defaultAudioSink
    property PwNode source: Pipewire.defaultAudioSource
    // volume and mute of the microphone in use; null when there is none or it is not read yet. Not source.audio: that is empty for one made by a program
    readonly property var mic: root.source?.audio ?? (programMic.known ? programMic.audio : null)
    ProgramMic { id: programMic; on: root.source !== null && root.source.ready && !root.source.audio; node: root.source?.name ?? "" }
    readonly property real hardMaxValue: 2.00 // Upper limit, whatever is asked for
    property string audioTheme: Config.options.sounds.theme
    property real value: sink?.audio?.volume ?? 0
    
    function friendlyDeviceName(node) {
        return (node.description || node.nickname || Translation.tr("Unknown"));
    }
    function appNodeDisplayName(node) {
        return (node.properties["application.name"] || node.description || node.name)
    }

    // Lists
    function correctType(node, isSink) {
        return (node.isSink === isSink) && node.audio
    }
    function appNodes(isSink) {
        return Pipewire.nodes.values.filter((node) => { // Should be list<PwNode> but it breaks ScriptModel
            return root.correctType(node, isSink) && node.isStream
        })
    }
    function devices(isSink) {
        return Pipewire.nodes.values.filter(node => {
            return root.correctType(node, isSink) && !node.isStream
        })
    }
    readonly property list<var> outputAppNodes: root.appNodes(true)
    readonly property list<var> inputAppNodes: root.appNodes(false)
    readonly property list<var> outputDevices: root.devices(true)
    readonly property list<var> inputDevices: { // with the one in use, also when a program makes it
        const l = root.devices(false);
        return programMic.on && !l.includes(root.source) ? l.concat([root.source]) : l;
    }

    // Signals
    signal sinkProtectionTriggered(string reason);

    // Controls
    // no output/input device (none plugged, PipeWire restarting) threw TypeErrors on every scroll/click;
    // scrolling up at 120 % with over-amplification on dropped to 100 %; scrolling down could go below 0
    // A volume set by hand is meant to be heard: it ends the mute, as the volume keys do. Not for microphones.
    function setLevel(audio, value) {
        if (!audio) return;
        if (value > 0 && audio.muted) audio.muted = false;
        audio.volume = value;
    }
    // from a slider that ends at 100 %: its end does not turn a louder one (over-amplification) down
    function slide(audio, value) { root.setLevel(audio, value >= 1 ? Math.max(1, audio?.volume ?? 1) : value); }
    function toggleMute() {
        const a = root.sink?.audio;
        if (a) a.muted = !a.muted;
    }

    function toggleMicMute() {
        const a = root.mic;
        if (a) a.muted = !a.muted;
    }

    readonly property real volumeCeiling: root.overAmplify ? 1.5 : 1 // the volume keys' `wpctl -l 1.5`
    function incrementVolume() {
        const a = root.sink?.audio;
        if (!a || isNaN(a.volume)) return;
        const step = a.volume < 0.1 ? 0.01 : 0.02;
        root.setLevel(a, Math.max(a.volume, Math.min(root.volumeCeiling, a.volume + step))); // heard again, as with the volume key
    }

    function decrementVolume() {
        const a = root.sink?.audio;
        if (!a || isNaN(a.volume)) return;
        const step = a.volume <= 0.1 ? 0.01 : 0.02;
        a.volume = Math.max(0, a.volume - step);
    }

    function setDefaultSink(node) {
        Pipewire.preferredDefaultAudioSink = node;
    }

    function setDefaultSource(node) {
        Pipewire.preferredDefaultAudioSource = node;
    }

    // Sound › Over-amplification off = a 100 % ceiling for the output, like GNOME Settings
    // (allow-volume-above-100-percent). Covers every path: shell sliders, the volume keys (wpctl -l 1.5), other apps.
    readonly property bool overAmplify: Config.options?.audio?.overAmplify ?? false
    onOverAmplifyChanged: root.capVolume()
    function capVolume() {
        const a = root.sink?.audio;
        if (!(Config.ready ?? false) || root.overAmplify || !a || isNaN(a.volume)) return;
        const top = Math.max(a.volume, ...(a.volumes ?? [])); // "volume" is the mean: with the balance at one side that side is twice as loud
        if (top > 1.001) a.volume = a.volume / top;
    }
    Connections {
        target: root.sink?.audio ?? null
        function onVolumeChanged() { root.capVolume(); }
        function onVolumesChanged() { root.capVolume(); }
    }

    // Internals
    PwObjectTracker {
        objects: [root.sink, root.source]
    }

    // another device has a volume of its own: not a jump from the one before
    onSinkChanged: {
        protection.lastVolume = root.sink?.audio?.volume ?? 0;
        protection.lastReady = (root.sink?.ready ?? false) && protection.lastVolume > 0;
    }
    Connections { // Protection against sudden volume changes
        id: protection
        target: root.sink?.audio ?? null
        property bool lastReady: false
        property real lastVolume: 0
        function onVolumeChanged() {
            const newVolume = root.sink.audio.volume;
            if (!Config.options.audio.protection.enable) { // followed all the same: switched on later, it must not go back to a volume of long ago
                lastReady = !isNaN(newVolume);
                lastVolume = lastReady ? newVolume : 0;
                return;
            }
            // when resuming from suspend, we should not write volume to avoid pipewire volume reset issues
            if (isNaN(newVolume) || newVolume === undefined || newVolume === null) {
                lastReady = false;
                lastVolume = 0;
                return;
            }
            if (!lastReady) {
                lastVolume = newVolume;
                lastReady = true;
                return;
            }
            const maxAllowedIncrease = Config.options.audio.protection.maxAllowedIncrease / 100; 
            const maxAllowed = Config.options.audio.protection.maxAllowed / 100;

            if (newVolume - lastVolume > maxAllowedIncrease) {
                root.sink.audio.volume = lastVolume;
                root.sinkProtectionTriggered(Translation.tr("Illegal increment"));
            } else if (newVolume > maxAllowed || newVolume > root.hardMaxValue) {
                root.sinkProtectionTriggered(Translation.tr("Exceeded max allowed"));
                root.sink.audio.volume = Math.min(lastVolume, maxAllowed);
            }
            lastVolume = root.sink.audio.volume;
        }
    }

    function playSystemSound(soundName) {
        // one file: a theme may have both kinds. What the theme lacks comes from the standard one, as the sound theme specification says
        Quickshell.execDetached(["bash", "-c", `for t in "$1" freedesktop; do for e in oga ogg wav; do
f="/usr/share/sounds/$t/stereo/$2.$e"; [ -f "$f" ] || continue; pw-play "$f" 2>/dev/null || ffplay -nodisp -autoexit -loglevel error "$f"; exit
done; done`, "sound", root.audioTheme, soundName]);
    }
}
