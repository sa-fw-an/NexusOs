// From iNiR by snowarch (https://github.com/snowarch/inir), GPL-3.0-only
// (families/nihil/media/NihilMedia.qml): the cover, its colours spilt over the glass, and the keys.
import QtQuick
import QtQuick.Effects
import Quickshell.Services.Mpris
import qs.services
import qs.services.media
import ".."
import "../../shared"

Item {
    id: root
    property bool live: false
    Playing { id: song; live: root.live }
    Empty { anchors.centerIn: parent; width: 300; visible: !song.has; icon: "music"; title: Translation.tr("Nothing playing"); note: Translation.tr("Music and videos you play show up here") }
    Image {
        id: haze
        x: root.width * 0.1; y: root.height * 0.2
        width: root.width * 0.62; height: root.height * 0.6
        source: MediaIsland.artUrl
        sourceSize: Qt.size(96, 96)
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        visible: false
    }
    MultiEffect { anchors.fill: haze; source: haze; visible: song.has; blurEnabled: true; blur: 1; blurMax: 64; blurMultiplier: 1; saturation: 0.35; opacity: Look.dark ? 0.32 : 0.16 }
    Item {
        anchors { fill: parent; margins: 14 }
        visible: song.has
        Art { id: cover; width: Math.min(parent.height, 310); height: width; radius: Look.card; anchors.verticalCenter: parent.verticalCenter }
        Column {
            anchors { left: cover.right; leftMargin: 30; right: parent.right; verticalCenter: parent.verticalCenter }
            spacing: 18
            Column {
                width: parent.width
                spacing: 4
                Words { width: parent.width; text: song.source; size: 12; font.weight: Font.Medium; color: Look.third }
                Words { width: parent.width; text: song.title; size: 30; wrapMode: Text.Wrap; maximumLineCount: 2; lineHeight: 0.95 }
                Words { width: parent.width; text: [song.artist, song.player?.trackAlbum ?? ""].filter(x => x !== "").join(" · "); visible: text !== ""; color: Look.second }
            }
            Column {
                width: parent.width
                visible: song.length > 0
                Rail { width: parent.width; thick: 4; value: song.share; enabled: song.player?.canSeek ?? false; name: Translation.tr("Position"); onDropped: v => { MediaIsland.seekTo(v * song.length); song.position = v * song.length; } }
                Item {
                    width: parent.width; height: 16
                    Words { text: song.clock(song.position); size: 12; figures: true; color: Look.third }
                    Words { anchors.right: parent.right; text: "-" + song.clock(song.length - song.position); size: 12; figures: true; color: Look.third }
                }
            }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 12
                Key { anchors.verticalCenter: parent.verticalCenter; bare: true; icon: "shuffle"; iconSize: 16; enabled: MprisController.shuffleSupported; on: song.player?.shuffle ?? false; name: Translation.tr("Shuffle"); onPressed: song.player.shuffle = !song.player.shuffle }
                Key { anchors.verticalCenter: parent.verticalCenter; width: 42; height: 42; icon: "previous"; enabled: MprisController.canGoPrevious; name: Translation.tr("Previous"); onPressed: MprisController.previous() }
                Key { width: 58; height: 58; on: true; icon: song.playing ? "pause" : "play"; iconSize: 22; enabled: MprisController.canTogglePlaying; name: song.playing ? Translation.tr("Pause") : Translation.tr("Play"); onPressed: MprisController.togglePlaying() }
                Key { anchors.verticalCenter: parent.verticalCenter; width: 42; height: 42; icon: "next"; enabled: MprisController.canGoNext; name: Translation.tr("Next"); onPressed: MprisController.next() }
                Key {
                    readonly property var loop: MprisController.loopState
                    anchors.verticalCenter: parent.verticalCenter
                    bare: true; iconSize: 16
                    icon: loop === MprisLoopState.Track ? "repeat_one" : "repeat"
                    enabled: MprisController.loopSupported
                    on: enabled && loop !== MprisLoopState.None
                    name: Translation.tr("Repeat")
                    onPressed: song.player.loopState = loop === MprisLoopState.None ? MprisLoopState.Playlist : loop === MprisLoopState.Playlist ? MprisLoopState.Track : MprisLoopState.None
                }
            }
        }
    }
}
