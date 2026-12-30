pragma Singleton
import QtQuick
import qs.services as Nexus

QtObject {
    id: root
    readonly property bool available: Nexus.Audio.ready && !!Nexus.Audio.sink?.audio
    readonly property int volume: root.available ? Math.round(Nexus.Audio.sink.audio.volume * 100) : 0
    readonly property bool muted: root.available && Nexus.Audio.sink.audio.muted
    readonly property string device: root.available ? Nexus.Audio.friendlyDeviceName(Nexus.Audio.sink) : ""
    readonly property var outputs: Nexus.Audio.outputDevices
    readonly property bool micMuted: Nexus.Audio.source?.audio?.muted ?? false
    readonly property bool micAvailable: !!Nexus.Audio.source?.audio
    readonly property string icon: !root.available || root.muted ? "󰝟" : root.volume === 0 ? "󰕿" : root.volume < 50 ? "󰖀" : "󰕾"
    function setVolume(percent: real): void { if (root.available) Nexus.Audio.setLevel(Nexus.Audio.sink.audio, Math.max(0, Math.min(Nexus.Audio.volumeCeiling * 100, percent)) / 100) }
    function toggleMute(): void { Nexus.Audio.toggleMute() }
    function toggleMic(): void { Nexus.Audio.toggleMicMute() }
    function nameOf(node: var): string { return Nexus.Audio.friendlyDeviceName(node) }
    function isUsed(node: var): bool { return Nexus.Audio.sink === node }
    function use(node: var): void { Nexus.Audio.setDefaultSink(node) }
}
