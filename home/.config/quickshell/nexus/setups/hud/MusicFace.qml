// From caelestia-desktop-hud, modules/background/DesktopLyrics.qml and DesktopNowPlaying.qml (GPL-3.0)
pragma ComponentBehavior: Bound
import QtQuick
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.motion
import qs.modules.common.widgets
import "../fluid/media"
import "."

// What is playing, at the lower edge of the box, and the words of the song above it.
Item {
    id: root
    property string size: "m"
    property bool live: true
    property bool preview: false
    readonly property var player: MprisController.activePlayer
    readonly property bool words: root.size !== "s" && lyrics.status === "ready"
    function enter(): void { now.enter(); if (root.words) verse.enter(); }

    Lyrics { id: lyrics; live: root.live && !root.preview && root.size !== "s" }
    Timer { running: root.live && MprisController.isPlaying; interval: 1000; repeat: true; triggeredOnStart: true; onTriggered: root.player?.positionChanged() }

    Block {
        id: verse
        visible: root.words
        anchors { left: parent.left; bottom: now.top; bottomMargin: 22 }
        width: Math.min(parent.width, Appearance.room(300))
        height: Math.min(lines.implicitHeight, root.height - now.height - 22)
        clip: false
        Column {
            id: lines
            anchors.bottom: parent.bottom
            width: parent.width
            spacing: 7
            Line { text: lyrics.line(-2); opacity: 0.45; font.pixelSize: Appearance.cardPx(13) }
            Line { text: lyrics.line(-1); opacity: 0.7; font.pixelSize: Appearance.cardPx(15) }
            Line {
                id: current
                readonly property string wanted: lyrics.line(0) || "·  ·  ·"
                onWantedChanged: turn.restart()
                Component.onCompleted: text = wanted
                color: Appearance.m3colors.m3primary
                maximumLineCount: 3
                font { pixelSize: Appearance.cardPx(19); weight: Font.Bold }
                SequentialAnimation {
                    id: turn
                    Anim { target: current; property: "opacity"; to: 0; type: Anim.FastEffects; baseDuration: 90 }
                    ScriptAction { script: current.text = current.wanted }
                    Anim { target: current; property: "opacity"; to: 1; type: Anim.FastEffects; baseDuration: 200 }
                }
            }
            Line { text: lyrics.line(1); opacity: 0.7; font.pixelSize: Appearance.cardPx(15) }
            Line { text: lyrics.line(2); opacity: 0.45; font.pixelSize: Appearance.cardPx(13) }
        }
    }

    Block {
        id: now
        anchors.bottom: parent.bottom
        width: parent.width
        height: 128
        heading: Translation.tr("Now playing")
        Cover { id: cover; y: 6; width: 64; height: 64 }
        Column {
            x: 80
            width: parent.width - x
            spacing: 4
            Words { width: parent.width; text: StringUtils.oneLine(root.player?.trackTitle) || (MprisController.isPlaying ? Translation.tr("Unknown title") : Translation.tr("Nothing playing")); font { pixelSize: Appearance.cardPx(18); weight: Font.Bold } }
            Words {
                width: parent.width
                text: [root.player?.trackArtist, root.player?.trackAlbum].map(t => StringUtils.oneLine(t)).filter(t => t).join(" • ") || (MprisController.isPlaying ? "" : Translation.tr("Start some music and it shows here"))
                color: Appearance.m3colors.m3onSurfaceVariant
                font.pixelSize: Appearance.cardPx(13)
            }
            Item {
                width: parent.width
                height: 8
                visible: MprisController.lengthOf(root.player) > 0
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    height: 4
                    radius: 2
                    color: Qt.alpha(Appearance.m3colors.m3onSurface, 0.18)
                    Rectangle {
                        height: 4
                        radius: 2
                        width: parent.width * Math.min(1, (root.player?.position ?? 0) / Math.max(1, root.player?.length ?? 1))
                        color: Appearance.m3colors.m3primary
                    }
                }
            }
            Row {
                visible: root.player !== null
                spacing: 8
                x: -4
                Key { symbol: "skip_previous"; name: Translation.tr("Previous"); enabled: MprisController.canGoPrevious; onClicked: MprisController.previous() }
                Key { symbol: MprisController.isPlaying ? "pause" : "play_arrow"; name: Translation.tr("Play or pause"); ink: Appearance.m3colors.m3primary; enabled: MprisController.canTogglePlaying; onClicked: MprisController.togglePlaying() }
                Key { symbol: "skip_next"; name: Translation.tr("Next"); enabled: MprisController.canGoNext; onClicked: MprisController.next() }
            }
        }
    }
    component Line: Words { width: parent.width; visible: text !== ""; wrapMode: Text.Wrap; maximumLineCount: Appearance.fontScale > 1 ? 1 : 2 }
    component Key: RoundButton { width: 28; height: 28; iconSize: 21; activeFocusOnTab: false }
}
