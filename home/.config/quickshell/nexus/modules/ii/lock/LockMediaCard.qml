import QtQuick
import QtQuick.Layouts
import qs.modules.common.effects
import qs
import qs.services
import qs.services.media
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

/**
 * NexusOS lock screen: now playing. Art cut into a cookie, title / artist, play-pause and next.
 * Shares the shell's MediaIsland / MPRIS state (no polling); loaded on its own (LockSurface) so a
 * problem here can never take the password field with it.
 *   fake: preview data ({ title, artist, playing }) or null for the real player
 */
Item {
    id: root

    property var fake: null
    readonly property bool hasMedia: root.fake !== null || MediaIsland.hasMedia
    readonly property string title: root.fake?.title ?? MediaIsland.songTitle
    readonly property string artist: root.fake?.artist ?? MediaIsland.mediaArtist
    readonly property bool playing: root.fake?.playing ?? MediaIsland.playing
    readonly property string art: root.fake !== null ? "" : MediaIsland.artSource
    readonly property bool canNext: root.fake !== null || (MediaIsland.player?.canGoNext ?? false)

    // ask MediaIsland to fetch web cover art while the card is on screen
    property bool counted: false
    function count(on) {
        if (on === root.counted) return;
        root.counted = on;
        MediaIsland.viewers += on ? 1 : -1;
        if (on) MediaIsland.resolveArt();
    }
    readonly property bool wantsArt: root.visible && root.fake === null && root.hasMedia
    onWantsArtChanged: root.count(root.wantsArt)
    Component.onCompleted: root.count(root.wantsArt)
    Component.onDestruction: root.count(false)

    implicitWidth: 368
    implicitHeight: 72

    Rectangle {
        id: card
        anchors.fill: parent
        radius: Appearance.style.radius(16)
        color: Appearance.m3colors.m3surfaceContainer
        border.width: 1
        border.color: ColorUtils.transparentize(Appearance.colors.colOnSurface, 0.9)

        RowLayout {
            anchors {
                fill: parent
                leftMargin: 12
                rightMargin: 12
            }
            spacing: 12

            // art in the cookie (falls back to a tonal cookie with a note)
            Item {
                Layout.alignment: Qt.AlignVCenter
                implicitWidth: 48
                implicitHeight: 48
                MaterialShape {
                    id: cookie
                    anchors.fill: parent
                    implicitSize: 48
                    shape: MaterialShape.Shape.Cookie12Sided
                    color: Appearance.colors.colSecondaryContainer
                }
                MaterialSymbol {
                    anchors.centerIn: parent
                    visible: artImg.status !== Image.Ready
                    text: "music_note"
                    iconSize: 22
                    fill: 1
                    color: Appearance.colors.colOnSecondaryContainer
                }
                Image {
                    id: artImg
                    anchors.fill: parent
                    source: root.art
                    sourceSize: Qt.size(96, 96)
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    cache: true
                    visible: false
                }
                OpacityMask {
                    anchors.fill: parent
                    visible: artImg.status === Image.Ready
                    source: artImg
                    maskSource: cookie
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 2
                StyledText {
                    Layout.fillWidth: true
                    text: root.title || Translation.tr("Unknown title")
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    font.pixelSize: Appearance.font.pixelSize.normal
                    font.weight: Font.Medium
                    color: Appearance.colors.colOnSurface
                }
                StyledText {
                    Layout.fillWidth: true
                    visible: root.artist.length > 0
                    text: root.artist
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    font.pixelSize: Appearance.font.pixelSize.smallie
                    color: Appearance.colors.colOnSurfaceVariant
                }
            }

            RowLayout {
                Layout.alignment: Qt.AlignVCenter
                spacing: 8
                RippleButton {
                    implicitWidth: 40
                    implicitHeight: 40
                    buttonRadius: 20
                    colBackground: Appearance.colors.colPrimary
                    colBackgroundHover: Appearance.colors.colPrimaryHover
                    colRipple: Appearance.colors.colPrimaryActive
                    onClicked: if (root.fake === null) MediaIsland.player?.togglePlaying()
                    contentItem: MaterialSymbol {
                        anchors.centerIn: parent
                        horizontalAlignment: Text.AlignHCenter
                        text: root.playing ? "pause" : "play_arrow"
                        iconSize: 22
                        fill: 1
                        color: Appearance.colors.colOnPrimary
                        animateChange: true
                    }
                }
                RippleButton {
                    implicitWidth: 40
                    implicitHeight: 40
                    buttonRadius: 20
                    enabled: root.canNext
                    opacity: enabled ? 1 : 0.4
                    colBackground: Appearance.colors.colSecondaryContainer
                    colBackgroundHover: Appearance.colors.colSecondaryContainerHover
                    colRipple: Appearance.colors.colSecondaryContainerActive
                    onClicked: if (root.fake === null) MediaIsland.player?.next()
                    contentItem: MaterialSymbol {
                        anchors.centerIn: parent
                        horizontalAlignment: Text.AlignHCenter
                        text: "skip_next"
                        iconSize: 22
                        fill: 1
                        color: Appearance.colors.colOnSecondaryContainer
                    }
                }
            }
        }
    }
}
