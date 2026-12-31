// From end4-pC (https://github.com/pctrade/end4-pC, GPL-3.0), modules/common/widgets/PlayerContent.qml
import QtQuick
import qs.services
import qs.services.media
import qs.modules.common
import qs.modules.common.effects
import qs.modules.common.functions
import qs.modules.common.widgets
import "../lyrics"

// The player over its own blurred cover: lyrics beside the cover, a wave for the time below
Item {
    id: root
    property string size: "l"
    property bool live: true
    property bool preview: false
    readonly property var player: MprisController.activePlayer
    readonly property real length: MediaIsland.hasMedia ? MprisController.lengthOf(root.player) : 0
    readonly property real pad: 14
    readonly property color ink: Appearance.colors.colOnLayer0
    property real position: 0
    readonly property bool wide: root.size === "l"

    Timer {
        interval: 1000
        repeat: true
        running: root.live && MprisController.isPlaying
        onTriggered: root.read()
    }
    function read(): void { root.player?.positionChanged(); root.position = root.player?.position ?? 0; }
    onLiveChanged: if (root.live) root.read()
    onPlayerChanged: root.read()
    Component.onCompleted: root.read()
    Connections { target: root.player; function onPostTrackChanged() { root.read(); } function onPlaybackStateChanged() { root.read(); } function onPositionChanged() { root.position = root.player.position; } }

    component Skip: RippleButton {
        property string glyph: ""
        implicitWidth: 30
        implicitHeight: 30
        buttonRadius: 15
        contentItem: MaterialSymbol { horizontalAlignment: Text.AlignHCenter; text: parent.glyph; fill: 1; iconSize: 22; color: root.ink }
    }

    StyledRectangularShadow { target: outline }
    Rectangle { id: outline; anchors.fill: parent; radius: Appearance.rounding.large; color: Appearance.colors.colLayer1Base; layer.enabled: true }
    Masked {
        anchors.fill: parent
        visible: art.status === Image.Ready
        mask: outline
        Image {
            id: art
            visible: false
            anchors.fill: parent
            source: MediaIsland.hasMedia ? MediaIsland.artSource : ""
            sourceSize: Qt.size(96, 96)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
        }
        GaussianBlur { anchors.fill: parent; source: art; radius: 40; samples: 81; cached: true }
        Rectangle { anchors.fill: parent; color: Qt.alpha(Appearance.m3colors.m3background, Appearance.m3colors.darkmode ? 0.55 : 0.68) }
    }

    Cover {
        id: cover
        live: root.live
        x: root.pad
        y: root.pad
        width: root.height - 2 * root.pad - 108 + (root.wide ? 0 : 8)
        height: width
        topLeft: 16; topRight: 16; bottomLeft: 16; bottomRight: 16
    }
    LyricsView {
        anchors { left: cover.right; right: parent.right; top: cover.top; bottom: cover.bottom; leftMargin: 14; rightMargin: root.pad }
        live: root.live && !root.preview
        align: Text.AlignLeft
        fontScale: 0.94
        textColor: root.ink
        activeColor: root.ink
        shapeColor: Appearance.colors.colPrimaryContainer
    }

    StyledText {
        id: title
        anchors { left: cover.left; right: play.left; rightMargin: 12; top: cover.bottom; topMargin: 6 }
        text: MediaIsland.hasMedia ? MediaIsland.songTitle : Translation.tr("Nothing is playing")
        shouldUseNumberFont: false
        font.pixelSize: Appearance.cardPx(17)
        font.weight: Font.Medium
        color: root.ink
        elide: Text.ElideRight
    }
    StyledText {
        id: artist
        anchors { left: title.left; right: title.right; top: title.bottom }
        text: MediaIsland.hasMedia ? MediaIsland.mediaArtist : Translation.tr("Start a song")
        shouldUseNumberFont: false
        font.pixelSize: Appearance.cardPx(13)
        color: root.ink
        opacity: 0.8
        elide: Text.ElideRight
    }
    StyledText {
        anchors { left: title.left; top: artist.bottom; topMargin: 2 }
        visible: root.length > 0
        text: `${StringUtils.friendlyTimeForSeconds(root.position)} / ${StringUtils.friendlyTimeForSeconds(root.length)}`
        font.pixelSize: Appearance.cardPx(13)
        font.features: ({ tnum: 1 })
        color: root.ink
        opacity: 0.8
    }
    RippleButton {
        id: play
        anchors { right: parent.right; rightMargin: root.pad; bottom: bar.top; bottomMargin: 6 }
        implicitWidth: 44
        implicitHeight: 44
        enabled: !!root.player
        buttonRadius: MprisController.isPlaying ? Appearance.rounding.normal : 22
        colBackground: Appearance.colors.colPrimary
        colBackgroundHover: Appearance.colors.colPrimaryHover
        colRipple: Appearance.colors.colPrimaryActive
        Accessible.name: MprisController.isPlaying ? Translation.tr("Pause") : Translation.tr("Play")
        onClicked: MprisController.togglePlaying()
        contentItem: MaterialSymbol { horizontalAlignment: Text.AlignHCenter; text: MprisController.isPlaying ? "pause" : "play_arrow"; fill: 1; iconSize: 24; color: Appearance.colors.colOnPrimary }
    }

    Item {
        id: bar
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: root.pad - 4 }
        height: 30
        Skip { id: back; glyph: "skip_previous"; enabled: root.player?.canGoPrevious ?? false; Accessible.name: Translation.tr("Previous"); onClicked: MprisController.previous() }
        Skip { id: forth; anchors.right: parent.right; glyph: "skip_next"; enabled: root.player?.canGoNext ?? false; Accessible.name: Translation.tr("Next"); onClicked: MprisController.next() }
        SeekWave {
            anchors { left: back.right; right: forth.left; leftMargin: 8; rightMargin: 8; verticalCenter: parent.verticalCenter }
            color: root.ink
            moving: root.live && MprisController.isPlaying
            canSeek: root.length > 0 && (root.player?.canSeek ?? false)
            value: root.length > 0 ? root.position / root.length : 0
            Accessible.role: Accessible.ProgressBar
            Accessible.name: Translation.tr("Position")
            onSeek: to => { MediaIsland.seekTo(to * root.length); root.position = to * root.length; }
        }
    }
}
