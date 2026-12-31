// From iNiR by snowarch (https://github.com/snowarch/inir), GPL-3.0-only
// (families/ansi/modules/MediaPane.qml).
import QtQuick
import qs.services
import qs.services.media
import ".."
import "../../shared"

Pane {
    id: root
    Playing { id: song; live: root.live }
    readonly property bool narrow: cols < 30
    readonly property bool covered: MediaIsland.artUrl !== "" && cover.status !== Image.Error && !narrow
    readonly property int spare: rows - 6 // rows between the words and the keys
    title: Tui.say(Translation.tr("Music"))
    status: narrow ? "" : song.source
    empty: song.has ? "" : Tui.say(Translation.tr("Nothing playing"))
    Pixels { id: cover; visible: root.covered; height: root.rows * Tui.ch; width: Math.min(Math.round(height / Tui.cw) * Tui.cw, Math.floor(root.cols * 0.44) * Tui.cw); cells: Math.max(12, root.rows * 2); source: MediaIsland.artUrl }
    Item {
        x: root.covered ? cover.width + 2 * Tui.cw : 0
        width: root.cols * Tui.cw - x
        height: parent.height
        Column {
            width: parent.width
            T { width: parent.width; text: song.title; font.bold: true }
            T { width: parent.width; text: song.artist; visible: text !== ""; color: Tui.accent }
            T { width: parent.width; text: song.player?.trackAlbum ?? ""; visible: text !== "" && root.spare > 0; color: Tui.dim }
        }
        Item { // the sound; a dotted floor while it is quiet
            id: sound
            visible: root.spare >= 3
            anchors { bottom: parent.bottom; bottomMargin: 2 * Tui.ch + 4 }
            width: Tui.cols(parent.width) * Tui.cw
            height: Math.min(5, root.spare) * Tui.ch
            readonly property int bars: Math.floor(Tui.cols(width) / 2)
            readonly property bool on: root.live && song.playing && AudioLevels.active && AudioLevels.bars.length > 0
            Repeater {
                model: sound.bars
                Rectangle {
                    required property int index
                    readonly property real level: sound.on ? AudioLevels.bars[Math.floor(index / sound.bars * AudioLevels.bars.length)] ?? 0 : 0
                    x: index * 2 * Tui.cw
                    anchors.bottom: parent.bottom
                    width: Tui.cw * 2 - 2; height: Math.max(1, Math.round(Math.min(1, level) * sound.height / 4) * 4)
                    color: height > 1 ? Tui.accent : Tui.track
                }
            }
        }
        Gauge {
            visible: song.length > 0
            anchors { bottom: parent.bottom; bottomMargin: Tui.ch }
            width: Tui.cols(parent.width) * Tui.cw
            value: song.share
            MouseArea { anchors.fill: parent; enabled: song.player?.canSeek ?? false; cursorShape: Qt.PointingHandCursor; onClicked: mouse => { const at = mouse.x / width * song.length; MediaIsland.seekTo(at); song.position = at; } }
        }
        Item {
            anchors.bottom: parent.bottom
            width: Tui.cols(parent.width) * Tui.cw; height: Tui.ch
            T { visible: song.length > 0 && !root.narrow; text: song.clock(song.position); color: Tui.dim }
            T { visible: song.length > 0 && !root.narrow; anchors.right: parent.right; text: song.clock(song.length); color: Tui.dim }
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                Do { say: "<<"; name: Translation.tr("Previous"); enabled: MprisController.canGoPrevious; onPressed: MprisController.previous() }
                Do { say: song.playing ? "||" : "|>"; on: true; name: song.playing ? Translation.tr("Pause") : Translation.tr("Play"); enabled: MprisController.canTogglePlaying; onPressed: MprisController.togglePlaying() }
                Do { say: ">>"; name: Translation.tr("Next"); enabled: MprisController.canGoNext; onPressed: MprisController.next() }
            }
        }
    }
}
