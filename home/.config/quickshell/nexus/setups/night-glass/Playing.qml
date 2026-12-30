import QtQuick
import qs.services
import qs.services.media
import qs.modules.common.functions

// Where the song is. Asked for once a second, only while somebody looks.
QtObject {
    id: root
    property bool live: false
    readonly property var player: MediaIsland.player
    readonly property bool has: MediaIsland.hasMedia
    readonly property bool playing: MediaIsland.playing
    readonly property string title: has ? MediaIsland.mediaTitle || Translation.tr("Unknown title") : Translation.tr("Nothing playing")
    readonly property string artist: has ? player?.trackArtist ?? "" : ""
    readonly property string source: has ? player?.identity ?? "" : ""
    readonly property real length: has && player?.lengthSupported ? player.length : 0
    property real position: 0
    readonly property real share: length > 0 ? Math.max(0, Math.min(1, position / length)) : 0
    function read() { position = player?.position ?? 0; }
    function clock(s) { return StringUtils.friendlyTimeForSeconds(s); }
    property Timer ticker: Timer { interval: 1000; repeat: true; triggeredOnStart: true; running: root.live && root.playing; onTriggered: root.read() }
    property Connections track: Connections { target: root.player; function onPostTrackChanged() { root.read(); } function onPositionChanged() { root.read(); } }
    onLiveChanged: if (live) read()
    onPlayerChanged: if (live) read() // a paused one does not say it by itself
}
