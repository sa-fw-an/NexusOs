pragma Singleton
import QtQuick
import qs.services as Nexus
import qs.services.media

Item {
    id: root
    readonly property var player: Nexus.MprisController.activePlayer
    readonly property bool available: MediaIsland.hasMedia
    readonly property bool playing: root.available && MediaIsland.playing
    readonly property string title: root.available ? MediaIsland.mediaTitle : ""
    readonly property string artist: root.available ? (root.player?.trackArtist ?? "") : ""
    readonly property string album: root.available ? (root.player?.trackAlbum ?? "") : ""
    readonly property string identity: root.player?.identity ?? ""
    readonly property string artUrl: root.available ? MediaIsland.artSource : ""
    readonly property real length: root.available ? Math.max(0, root.player?.length ?? 0) : 0
    readonly property real position: root.available ? Math.max(0, root.player?.position ?? 0) : 0
    readonly property bool seekable: root.length > 0 && (root.player?.positionSupported ?? false)
    readonly property bool canSeek: root.seekable && (root.player?.canSeek ?? false)
    readonly property real progress: root.length > 0 ? Math.min(1, root.position / root.length) : 0
    readonly property bool canPrevious: Nexus.MprisController.canGoPrevious
    readonly property bool canNext: Nexus.MprisController.canGoNext
    function toggle(): void { Nexus.MprisController.togglePlaying() }
    function previous(): void { Nexus.MprisController.previous() }
    function next(): void { Nexus.MprisController.next() }
    function seek(fraction: real): void { MediaIsland.seekTo(root.length * Math.max(0, Math.min(1, fraction))) }

    // players do not announce their position; it is asked for while something shows it
    property int refCount: 0
    Timer {
        running: root.refCount > 0 && root.playing
        interval: 1000
        repeat: true
        triggeredOnStart: true
        onTriggered: root.player?.positionChanged()
    }
}
