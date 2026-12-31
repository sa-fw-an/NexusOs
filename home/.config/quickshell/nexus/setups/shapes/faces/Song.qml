// From end4-pC (https://github.com/pctrade/end4-pC, GPL-3.0), modules/ii/background/widgets/media/MediaWidget.qml
import QtQuick
import QtQuick.Layouts
import qs.services
import qs.services.media
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets

// Artist, title, previous, play and next in the layouts of the media card
Item {
    id: root
    property bool compact: false
    property string size: "m"
    readonly property var player: MprisController.activePlayer
    readonly property real buttonSize: root.compact ? 30 : 36

    component RoundButton: RippleButton {
        property string glyph: ""
        implicitWidth: root.buttonSize
        implicitHeight: root.buttonSize
        buttonRadius: height / 2
        colBackground: ColorUtils.transparentize(Appearance.colors.colPrimaryContainerHover, 1)
        colBackgroundHover: Appearance.colors.colPrimaryContainerHover
        colRipple: Appearance.colors.colPrimaryContainerActive
        contentItem: MaterialSymbol {
            horizontalAlignment: Text.AlignHCenter
            text: parent.glyph
            iconSize: 20
            fill: 1
            color: Appearance.colors.colOnPrimaryContainer
        }
    }

    Column {
        anchors { left: parent.left; right: parent.right; top: parent.top }
        spacing: 2
        StyledText {
            width: parent.width
            text: MediaIsland.hasMedia ? (MediaIsland.mediaArtist || MediaIsland.songTitle) : Translation.tr("Nothing is playing")
            font.pixelSize: Appearance.cardPx(root.compact ? 15 : 17)
            fontSizeMode: MediaIsland.hasMedia ? Text.FixedSize : Text.HorizontalFit
            minimumPixelSize: 12
            font.weight: Font.DemiBold
            shouldUseNumberFont: false
            color: Appearance.colors.colOnPrimaryContainer
            elide: Text.ElideRight
        }
        StyledText {
            width: parent.width
            text: MediaIsland.hasMedia ? (MediaIsland.mediaArtist ? MediaIsland.songTitle : "") : Translation.tr("Start a song")
            font.pixelSize: Appearance.cardPx(root.compact ? 13 : 15)
            shouldUseNumberFont: false
            color: Appearance.colors.colOnPrimaryContainer
            opacity: 0.9
            elide: Text.ElideRight
        }
    }

    Rectangle {
        anchors { right: parent.right; bottom: parent.bottom }
        width: controls.implicitWidth + 12
        height: root.buttonSize + 8
        radius: height / 2
        color: Qt.alpha(Appearance.colors.colOnPrimaryContainer, 0.1)
        opacity: root.player ? 1 : 0.45
        enabled: !!root.player

        RowLayout {
            id: controls
            anchors.centerIn: parent
            spacing: 4
            RoundButton { glyph: "skip_previous"; enabled: root.player?.canGoPrevious ?? false; Accessible.name: Translation.tr("Previous"); onClicked: MprisController.previous() }
            MaterialShapeWrappedMaterialSymbol {
                shape: MaterialShape.Shape.Cookie12Sided
                color: playArea.containsMouse ? Appearance.colors.colPrimaryHover : Appearance.colors.colPrimary
                colSymbol: Appearance.colors.colOnPrimary
                text: MprisController.isPlaying ? "pause" : "play_arrow"
                iconSize: root.compact ? 24 : 30
                font.variableAxes: ({ FILL: 1 })
                padding: root.compact ? 7 : 9
                scale: playArea.pressed ? 0.93 : 1
                Behavior on scale { animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this) }
                Accessible.role: Accessible.Button
                Accessible.name: MprisController.isPlaying ? Translation.tr("Pause") : Translation.tr("Play")
                MouseArea { id: playArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: MprisController.togglePlaying() }
            }
            RoundButton { glyph: "skip_next"; enabled: root.player?.canGoNext ?? false; Accessible.name: Translation.tr("Next"); onClicked: MprisController.next() }
        }
    }
}
