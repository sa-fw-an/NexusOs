// Layout from caelestia-dots/shell, modules/dashboard/Media.qml and modules/dashboard/media (GPL-3.0).
pragma ComponentBehavior: Bound
import qs.services
import qs.services.media
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.motion
import qs.modules.common.widgets
import QtQuick
import QtQuick.Shapes
import "../media"
import "."

Item {
    id: root
    implicitWidth: Appearance.room(842)
    implicitHeight: Appearance.room(330)
    readonly property var player: MprisController.activePlayer
    readonly property real length: MprisController.lengthOf(root.player)
    readonly property bool live: root.visible && MprisController.isPlaying
    Timer { running: root.live; interval: 1000; repeat: true; triggeredOnStart: true; onTriggered: root.player?.positionChanged() }
    function clock(s: real): string { return StringUtils.friendlyTimeForSeconds(s); }

    Item { // the cover in a ring of the sound's bars; at rest the ring is dots
        id: ring
        width: Appearance.room(300); height: parent.height
        readonly property int count: 48
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                fillColor: "transparent"
                strokeColor: Appearance.m3colors.m3primary
                strokeWidth: 5
                capStyle: ShapePath.RoundCap
                PathMultiline {
                    paths: {
                        const out = [], bars = AudioLevels.bars, half = ring.count / 2, cx = ring.width / 2, cy = ring.height / 2;
                        for (let i = 0; i < ring.count; i++) { // the same 24 values up both sides
                            const v = root.live ? bars[i < half ? i : ring.count - 1 - i] ?? 0 : 0;
                            const a = Math.PI / 2 + (i + 0.5) * 2 * Math.PI / ring.count, from = Appearance.room(107), to = from + 0.5 + v * Appearance.room(38);
                            out.push([Qt.point(cx + from * Math.cos(a), cy + from * Math.sin(a)), Qt.point(cx + to * Math.cos(a), cy + to * Math.sin(a))]);
                        }
                        return out;
                    }
                }
            }
        }
        Cover { anchors.centerIn: parent; width: Appearance.room(190); height: Appearance.room(190) }
    }

    Column {
        x: Appearance.room(312)
        width: Appearance.room(250)
        anchors.verticalCenter: parent.verticalCenter
        spacing: Appearance.room(8)
        Words { text: root.player?.trackTitle || (MprisController.isPlaying ? Translation.tr("Unknown title") : Translation.tr("Nothing playing")); font.pixelSize: Appearance.px(21); font.weight: Font.Medium; color: Appearance.m3colors.m3primary; wrapMode: Text.WordWrap; maximumLineCount: 2 }
        Words { visible: text !== ""; text: root.player?.trackAlbum ?? ""; font.pixelSize: Appearance.px(14); color: Appearance.m3colors.m3outline }
        Words { visible: text !== ""; text: root.player?.trackArtist ?? ""; font.pixelSize: Appearance.px(16); color: Appearance.m3colors.m3secondary }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            topPadding: Appearance.room(10)
            spacing: Appearance.room(12)
            RoundButton { anchors.verticalCenter: play.verticalCenter; symbol: "skip_previous"; name: Translation.tr("Previous"); width: Appearance.room(42); height: Appearance.room(42); iconSize: Appearance.room(26); enabled: MprisController.canGoPrevious; onClicked: MprisController.previous() }
            RoundButton { id: play; symbol: MprisController.isPlaying ? "pause" : "play_arrow"; name: Translation.tr("Play or pause"); width: Appearance.room(56); height: Appearance.room(56); iconSize: Appearance.room(32); color: Appearance.m3colors.m3primary; ink: Appearance.m3colors.m3onPrimary; enabled: MprisController.canTogglePlaying; onClicked: MprisController.togglePlaying() }
            RoundButton { anchors.verticalCenter: play.verticalCenter; symbol: "skip_next"; name: Translation.tr("Next"); width: Appearance.room(42); height: Appearance.room(42); iconSize: Appearance.room(26); enabled: MprisController.canGoNext; onClicked: MprisController.next() }
        }
        StyledSlider {
            Accessible.name: Translation.tr("Position")
            width: parent.width
            visible: root.length > 0
            configuration: StyledSlider.Configuration.XS
            usePercentTooltip: false
            tooltipContent: root.clock(value * root.length)
            enabled: root.player?.canSeek ?? false
            stopIndicatorValues: []
            value: root.length > 0 ? root.player.position / root.length : 0
            onMoved: root.player.position = value * root.length
        }
        Item {
            width: parent.width; height: Appearance.room(16)
            visible: root.length > 0
            StyledText { text: root.clock(root.player?.position ?? 0); font.pixelSize: Appearance.px(13); color: Appearance.m3colors.m3onSurfaceVariant }
            StyledText { anchors.right: parent.right; text: root.clock(root.length); font.pixelSize: Appearance.px(13); color: Appearance.m3colors.m3onSurfaceVariant }
        }
    }

    Card {
        x: Appearance.room(588)
        width: Appearance.room(254); height: parent.height
        Lyrics { id: lyrics; live: root.visible }
        ListView {
            id: words
            anchors { fill: parent; margins: Appearance.room(14) }
            visible: lyrics.status === "ready"
            clip: true
            interactive: false
            model: lyrics.lines
            currentIndex: lyrics.index
            preferredHighlightBegin: height / 2 - Appearance.room(20)
            preferredHighlightEnd: height / 2 + Appearance.room(20)
            highlightRangeMode: ListView.StrictlyEnforceRange
            highlightMoveDuration: Appearance.animation.motion.scaled(400)
            highlightMoveVelocity: -1
            spacing: Appearance.room(10)
            delegate: StyledText {
                id: line
                required property var modelData
                required property int index
                readonly property int away: Math.abs(line.index - words.currentIndex)
                width: words.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: line.modelData.text
                font.pixelSize: Appearance.px(15)
                font.weight: line.away === 0 ? Font.DemiBold : Font.Normal
                color: line.away === 0 ? Appearance.m3colors.m3primary : Appearance.m3colors.m3onSurfaceVariant
                opacity: line.away === 0 ? 1 : line.away === 1 ? 0.75 : 0.45
                Behavior on opacity { Anim { type: Anim.DefaultEffects } }
                Behavior on color { CAnim {} }
                MouseArea { anchors.fill: parent; enabled: root.player?.canSeek ?? false; cursorShape: Qt.PointingHandCursor; onClicked: { root.player.position = line.modelData.at; lyrics.follow(); } }
            }
        }
        Column {
            anchors.centerIn: parent
            visible: lyrics.status !== "ready"
            spacing: Appearance.room(8)
            MaterialSymbol { anchors.horizontalCenter: parent.horizontalCenter; text: "lyrics"; iconSize: Appearance.room(40); color: Appearance.m3colors.m3outline }
            StyledText { anchors.horizontalCenter: parent.horizontalCenter; text: lyrics.status === "loading" ? Translation.tr("Looking for lyrics…") : lyrics.status === "none" ? Translation.tr("No lyrics found") : Translation.tr("Lyrics show up here"); font.pixelSize: Appearance.px(14); color: Appearance.m3colors.m3onSurfaceVariant }
        }
    }
    component Words: StyledText { width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight }
}
