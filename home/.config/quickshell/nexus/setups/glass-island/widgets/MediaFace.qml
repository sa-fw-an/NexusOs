// From iNiR by snowarch (https://github.com/snowarch/inir), GPL-3.0-only
// (families/iris/widgets/IrisNowPlayingFace.qml).
import QtQuick
import qs.services
import qs.services.media
import ".."
import "../../shared"

Face {
    id: root
    Playing { id: song; live: root.live }
    Cover {
        id: cover
        look: root.look
        width: root.small ? 62 : root.large ? 160 : parent.height
        height: width
    }
    Column {
        id: names
        x: root.small ? 0 : cover.width + 14
        y: root.small ? cover.height + 6 : root.large ? (cover.height - height) / 2 : 0
        width: parent.width - x
        Label { visible: !root.small && text !== ""; look: root.look; width: parent.width; text: song.source; size: 11.5; color: root.look.second }
        Label { look: root.look; width: parent.width; text: song.title; size: root.small ? 13 : 15; font.weight: Font.DemiBold; wrapMode: root.large ? Text.Wrap : Text.NoWrap; maximumLineCount: root.large ? 3 : 1 }
        Label { visible: text !== ""; look: root.look; width: parent.width; text: song.artist; size: 12.5; color: root.look.second }
    }
    Item {
        id: progress
        visible: !root.small && song.length > 0
        x: root.large ? 0 : names.x
        width: parent.width - x
        height: 22
        y: root.large ? cover.height + 26 : parent.height - 56
        Rectangle {
            width: parent.width; height: 4; radius: 2
            color: root.look.fill
            Rectangle { width: Math.max(4, parent.width * song.share); height: 4; radius: 2; color: root.look.ink }
        }
        MouseArea {
            anchors { fill: parent; topMargin: -8; bottomMargin: 8 }
            enabled: song.player?.canSeek ?? false
            cursorShape: Qt.PointingHandCursor
            onClicked: mouse => { MediaIsland.seekTo(mouse.x / width * song.length); song.read(); }
        }
        Label { look: root.look; y: 7; text: song.clock(song.position); size: 11; color: root.look.second }
        Label { look: root.look; y: 7; anchors.right: parent.right; text: song.clock(song.length); size: 11; color: root.look.second }
    }
    Row {
        spacing: 9
        x: root.small ? parent.width - width : root.large ? (parent.width - width) / 2 : names.x + (names.width - width) / 2
        y: root.small ? 14 : root.large ? parent.height - height - 14 : parent.height - height + 2
        Press { visible: !root.small; look: root.look; anchors.verticalCenter: parent.verticalCenter; width: root.large ? 38 : 28; height: width; symbol: "skip_previous"; symbolSize: root.large ? 21 : 16; name: Translation.tr("Previous"); enabled: MprisController.canGoPrevious; onActivated: MprisController.previous() }
        Press { look: root.look; width: root.large ? 54 : 34; height: width; on: song.has; symbol: song.playing ? "pause" : "play_arrow"; symbolSize: root.large ? 24 : 18; name: song.playing ? Translation.tr("Pause") : Translation.tr("Play"); enabled: MprisController.canTogglePlaying; onActivated: MprisController.togglePlaying() }
        Press { visible: !root.small; look: root.look; anchors.verticalCenter: parent.verticalCenter; width: root.large ? 38 : 28; height: width; symbol: "skip_next"; symbolSize: root.large ? 21 : 16; name: Translation.tr("Next"); enabled: MprisController.canGoNext; onActivated: MprisController.next() }
    }
}
