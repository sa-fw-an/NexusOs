// From iNiR by snowarch (https://github.com/snowarch/inir), GPL-3.0-only
// (families/iris/bar/island/IslandMediaPage.qml).
import QtQuick
import Quickshell.Services.Mpris
import qs.services
import qs.services.media
import "../.."
import "../../../shared"

Page {
    id: root
    implicitHeight: 250
    Playing { id: song; live: root.live }
    Cover { id: cover; look: root.look; width: 146; height: 146; radius: 16; visible: !song.has; }
    Item { // the cover melts into the island to its right
        visible: song.has
        width: 146; height: 146
        Cover { look: root.look; anchors.fill: parent; radius: 16 }
        Rectangle {
            anchors { fill: parent; leftMargin: 84; rightMargin: -1; topMargin: -1; bottomMargin: -1 }
            gradient: Gradient { orientation: Gradient.Horizontal; GradientStop { position: 0; color: Qt.alpha(root.look.surface, 0) } GradientStop { position: 0.92; color: root.look.surface } }
        }
    }
    Column {
        x: 162
        width: parent.width - x
        anchors.verticalCenter: cover.verticalCenter
        spacing: 2
        Label { look: root.look; width: parent.width; text: song.title; size: 17; font.weight: Font.DemiBold; wrapMode: Text.Wrap; maximumLineCount: 2 }
        Label { look: root.look; width: parent.width; text: song.artist; size: 14; color: root.look.second; visible: text !== "" }
        Item { width: 1; height: 6 }
        Row { // the sound itself; flat while nothing sounds
            height: 14
            spacing: 3
            visible: song.has
            Repeater {
                model: 5
                Rectangle {
                    required property int index
                    readonly property real level: root.live && AudioLevels.bars.length > 0 ? AudioLevels.bars[index * 4 + 1] ?? 0 : 0
                    anchors.verticalCenter: parent.verticalCenter
                    width: 3; radius: 1.5
                    height: 3 + 11 * Math.min(1, level)
                    color: root.look.accent
                }
            }
        }
    }
    Item {
        id: bar
        y: 162
        width: parent.width
        height: 22
        opacity: song.length > 0 ? 1 : 0.4
        Label { id: gone; look: root.look; anchors.verticalCenter: parent.verticalCenter; text: song.clock(song.position); size: 12; color: root.look.second }
        Label { id: left; look: root.look; anchors { right: parent.right; verticalCenter: parent.verticalCenter } text: song.length > 0 ? "\u2212" + song.clock(song.length - song.position) : ""; size: 12; color: root.look.second }
        Rectangle {
            id: rail
            anchors { left: gone.right; right: left.left; leftMargin: 14; rightMargin: 14; verticalCenter: parent.verticalCenter }
            height: 5; radius: 3
            color: root.look.fillHover
            readonly property real share: seek.pressed ? seek.at : song.share
            Rectangle { width: Math.max(5, parent.width * rail.share); height: 5; radius: 3; color: root.look.ink }
            Rectangle { width: 14; height: 14; radius: 7; x: (rail.width - 14) * rail.share; anchors.verticalCenter: parent.verticalCenter; color: root.look.ink; visible: song.length > 0 }
            MouseArea {
                id: seek
                property real at: 0
                anchors { fill: parent; margins: -9 }
                enabled: song.length > 0 && (song.player?.canSeek ?? false)
                cursorShape: Qt.PointingHandCursor
                function read(x) { at = Math.max(0, Math.min(1, (x - 9) / rail.width)); }
                onPressed: mouse => read(mouse.x)
                onPositionChanged: mouse => read(mouse.x)
                onReleased: { MediaIsland.seekTo(at * song.length); song.position = at * song.length; }
            }
        }
    }
    Row {
        y: 196
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 14
        Press { look: root.look; bare: true; anchors.verticalCenter: parent.verticalCenter; symbol: "shuffle"; enabled: MprisController.shuffleSupported; name: Translation.tr("Shuffle"); on: song.player?.shuffle ?? false; onActivated: song.player.shuffle = !song.player.shuffle }
        Press { look: root.look; anchors.verticalCenter: parent.verticalCenter; width: 40; height: 40; symbol: "skip_previous"; symbolSize: 22; enabled: MprisController.canGoPrevious; name: Translation.tr("Previous"); onActivated: MprisController.previous() }
        Press { look: root.look; width: 50; height: 50; color: hovered ? root.look.fillDown : root.look.fillHover; symbol: song.playing ? "pause" : "play_arrow"; symbolSize: 28; enabled: MprisController.canTogglePlaying; name: song.playing ? Translation.tr("Pause") : Translation.tr("Play"); onActivated: MprisController.togglePlaying() }
        Press { look: root.look; anchors.verticalCenter: parent.verticalCenter; width: 40; height: 40; symbol: "skip_next"; symbolSize: 22; enabled: MprisController.canGoNext; name: Translation.tr("Next"); onActivated: MprisController.next() }
        Press {
            readonly property var loop: MprisController.loopState
            look: root.look; bare: true
            anchors.verticalCenter: parent.verticalCenter
            enabled: MprisController.loopSupported
            symbol: loop === MprisLoopState.Track ? "repeat_one" : "repeat"
            on: enabled && loop !== MprisLoopState.None
            name: Translation.tr("Repeat")
            onActivated: song.player.loopState = loop === MprisLoopState.None ? MprisLoopState.Playlist : loop === MprisLoopState.Playlist ? MprisLoopState.Track : MprisLoopState.None
        }
    }
}
