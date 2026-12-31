import QtQuick
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.ii.background.widgets.kit
import qs.modules.ii.background.widgets.tile
import Quickshell.Widgets
import qs.services.media
import qs.modules.ii.background.widgets.desk.cookie

// Music. S: cover + play; M: cover, track, controls; L adds a visualiser.
// Levels come from the shared AudioLevels service (one cava, runs only while audio plays); the large
// size asks for the full rate only while it is on show.
DeskWidget {
    id: root
    type: "beat"
    icon: "music_note"
    title: Translation.tr("Music")
    header: false

    property var player: MprisController.activePlayer
    property bool playing: MprisController.isPlaying
    readonly property string track: StringUtils.oneLine(player?.trackTitle) || MediaIsland.mediaTitle || AudioLevels.streamApp || Translation.tr("Nothing playing")
    readonly property string artist: StringUtils.oneLine(player?.trackArtist) || (player ? (player.identity ?? "") : "")

    readonly property bool bars: large && !useCookie && live && AudioLevels.active
    property bool fullRate: false
    onBarsChanged: { if (bars !== fullRate) { AudioLevels.fullRateUsers += bars ? 1 : -1; fullRate = bars; } }
    Component.onDestruction: if (fullRate) AudioLevels.fullRateUsers -= 1

    cookie: Component { BeatCookie {} }
    body: Component {
        Item {
            id: b
            readonly property bool idle: root.large && root.player === null && !AudioLevels.flowing
            Column { // L, nothing playing: the same empty state as Weather
                visible: b.idle
                anchors.centerIn: parent
                spacing: 8
                KitIcon { anchors.horizontalCenter: parent.horizontalCenter; text: "music_note"; iconSize: 32; color: root.look.sub }
                KitText { text: root.track; font.family: root.look.font; font.pixelSize: root.look.body; color: root.look.sub }
            }
            Rectangle {
                id: cover
                visible: !b.idle
                width: root.small ? 72 : root.large ? 148 : Math.min(112, parent.height)
                height: width
                y: root.small || root.large ? 0 : (parent.height - height) / 2
                radius: root.look.inner
                color: root.look.track
                border.width: root.look.ink ? 1 : 0
                border.color: root.look.line
                KitIcon { anchors.centerIn: parent; visible: art.status !== Image.Ready; text: "music_note"; iconSize: 32; color: root.look.sub }
                ClippingRectangle {
                    anchors.fill: parent
                    anchors.margins: root.look.ink ? 1 : 0
                    visible: art.status === Image.Ready
                    radius: root.look.inner
                    color: "transparent"
                    Image {
                        id: art
                        anchors.fill: parent
                        source: root.player ? MediaIsland.artUrl : ""
                        fillMode: Image.PreserveAspectCrop
                        sourceSize: Qt.size(224, 224)
                        asynchronous: true
                        cache: false
                    }
                }
            }
            TileButton { // S: one button
                visible: root.small && root.player !== null
                look: root.look
                anchors.right: parent.right
                y: (cover.height - height) / 2
                size: 40
                primary: true
                glyph: root.playing ? "pause" : "play_arrow"
                onActivated: MprisController.togglePlaying()
            }
            Column {
                id: names
                visible: !b.idle
                x: root.small ? 0 : cover.width + 16
                width: parent.width - x
                y: root.small ? parent.height - height : root.player ? cover.y + (root.large ? 2 : 10) : cover.y + (cover.height - height) / 2
                MorphText {
                    width: parent.width
                    text: root.track
                    wrapMode: root.large ? Text.Wrap : Text.NoWrap
                    maximumLineCount: root.large ? 3 : 1
                    elide: Text.ElideRight
                    font.family: root.look.font
                    font.pixelSize: root.small ? root.look.body : Appearance.font.pixelSize.small
                    font.weight: Font.Medium
                    color: root.look.fg
                }
                KitText {
                    visible: text.length > 0
                    width: parent.width
                    text: root.artist
                    elide: Text.ElideRight
                    font.family: root.look.font
                    font.pixelSize: root.small ? root.look.caption : root.look.body
                    color: root.look.sub
                }
            }
            Row {
                visible: !root.small && root.player !== null
                x: names.x - (root.look.ink ? 0 : 6)
                y: cover.y + cover.height - height - (root.large ? 0 : 8)
                spacing: 8
                TileButton { look: root.look; glyph: "skip_previous"; enabled: MprisController.canGoPrevious; onActivated: MprisController.previous() }
                TileButton { look: root.look; glyph: root.playing ? "pause" : "play_arrow"; primary: true; enabled: MprisController.canTogglePlaying; onActivated: MprisController.togglePlaying() }
                TileButton { look: root.look; glyph: "skip_next"; enabled: MprisController.canGoNext; onActivated: MprisController.next() }
            }
            Item { // L: visualiser
                id: vis
                visible: root.large && !b.idle
                y: cover.height + 16
                width: parent.width
                height: parent.height - y
                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: root.look.track }
                Repeater {
                    model: root.large ? AudioLevels.barCount : 0
                    Rectangle {
                        id: bar
                        required property int index
                        readonly property real slot: vis.width / AudioLevels.barCount
                        readonly property real lv: root.bars ? Math.min(1, AudioLevels.bars[index] ?? 0) : 0
                        x: index * slot + 1.5
                        width: slot - 3
                        height: vis.height
                        radius: root.look.ink ? 0 : 2
                        color: root.look.accent
                        opacity: root.bars ? 1 : 0.3
                        // a transform, not a height: bars only move on the GPU
                        transform: Scale { origin.y: bar.height; yScale: Math.max(4 / bar.height, bar.lv); Behavior on yScale { enabled: root.bars; NumberAnimation { duration: 90; easing.type: Easing.OutCubic } } }
                    }
                }
            }
        }
    }
}
