import qs.modules.common
import qs.modules.common.widgets
import qs.services
import qs
import qs.modules.common.functions

import QtQuick
import QtQuick.Layouts
import Quickshell.Services.Mpris

import qs.modules.ii.bar as Bar

MouseArea {
    id: root
    property bool borderless: Config.options.bar.borderless
    readonly property MprisPlayer activePlayer: MprisController.activePlayer
    readonly property string cleanedTitle: StringUtils.cleanMusicTitle(activePlayer?.trackTitle) || (activePlayer?.isPlaying ? Translation.tr("Unknown title") : Translation.tr("No media"))

    Layout.fillHeight: true
    implicitHeight: mediaCircProg.implicitHeight
    implicitWidth: Appearance.sizes.verticalBarWidth

    Timer {
        running: activePlayer?.playbackState == MprisPlaybackState.Playing && HyprlandData.screensOn
        interval: Config.options.resources.updateInterval
        repeat: true
        onTriggered: activePlayer.positionChanged()
    }

    acceptedButtons: Qt.MiddleButton | Qt.BackButton | Qt.ForwardButton | Qt.RightButton | Qt.LeftButton
    hoverEnabled: !Config.options.bar.tooltips.clickToShow
    cursorShape: Qt.PointingHandCursor
    Accessible.role: Accessible.Button
    Accessible.name: activePlayer?.trackArtist ? `${root.cleanedTitle} – ${activePlayer.trackArtist}` : root.cleanedTitle
    Accessible.description: Translation.tr("Media controls")
    Accessible.onPressAction: panelPress.click()
    Bar.PanelPress {
        id: panelPress
        open: GlobalStates.mediaControlsOpen
        onShow: GlobalStates.mediaControlsOpen = true
        onHide: GlobalStates.mediaControlsOpen = false
    }
    onPressed: panelPress.press()
    onClicked: (event) => {
        if (event.button === Qt.MiddleButton) {
            activePlayer?.togglePlaying();
        } else if (event.button === Qt.BackButton) {
            activePlayer?.previous();
        } else if (event.button === Qt.ForwardButton || event.button === Qt.RightButton) {
            activePlayer?.next();
        } else if (event.button === Qt.LeftButton) {
            panelPress.click();
        }
    }

    ClippedFilledCircularProgress {
        id: mediaCircProg
        anchors.centerIn: parent
        implicitSize: 20

        lineWidth: Appearance.rounding.unsharpen
        value: MprisController.lengthOf(activePlayer) > 0 ? activePlayer.position / activePlayer.length : 0
        colPrimary: Appearance.colors.colOnTrack
        enableAnimation: false

        Item {
            anchors.centerIn: parent
            width: mediaCircProg.implicitSize
            height: mediaCircProg.implicitSize
            
            MaterialSymbol {
                anchors.centerIn: parent
                fill: activePlayer?.isPlaying ? 1 : 0
                text: activePlayer?.isPlaying ? "pause" : "music_note"
                iconSize: Appearance.font.pixelSize.normal
                color: Appearance.m3colors.m3onSecondaryContainer
            }
        }
    }

    Bar.StyledPopup {
        hoverTarget: root
        active: GlobalStates.mediaControlsOpen ? false : root.containsMouse

        Column {
            anchors.centerIn: parent
            spacing: 4

            Bar.StyledPopupHeaderRow {
                icon: "music_note"
                label: Translation.tr("Media")
            }

            StyledText {
                width: Math.min(implicitWidth, 400)
                wrapMode: Text.Wrap
                color: Appearance.colors.colOnSurfaceVariant
                text: `${cleanedTitle}${activePlayer?.trackArtist ? '\n' + activePlayer.trackArtist : ''}`
            }
        }
    }

}
