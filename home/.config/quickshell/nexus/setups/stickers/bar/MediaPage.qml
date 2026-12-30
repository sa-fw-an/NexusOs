// From impasto (github.com/andreumassanet/impasto), bar/modules/MediaModule.qml. GPL-3.0.
import QtQuick
import QtQuick.Layouts
import "../theme"
import "../services"
import "../components"

Page {
    id: root

    function clock(seconds: real): string {
        const total = Math.max(0, Math.floor(seconds)), minutes = Math.floor(total / 60)
        return `${minutes >= 60 ? Math.floor(minutes / 60) + ":" + String(minutes % 60).padStart(2, "0") : minutes}:${String(total % 60).padStart(2, "0")}`
    }

    Uses { media: true }

    RowLayout {
        Layout.fillWidth: true
        spacing: 13

        CoverArt {
            implicitWidth: 52
            implicitHeight: 52
        }
        Words {
            title: MediaService.available ? MediaService.title : Tr.t("Nothing playing")
            line: MediaService.available ? (MediaService.artist || MediaService.identity) : Tr.t("Music and videos show up here")
        }
        Spectrum {
            visible: MediaService.available
            Layout.preferredHeight: 18
            active: MediaService.playing
            minimum: 2
            barColor: Theme.indicator
        }
    }

    RowLayout {
        Layout.fillWidth: true
        visible: MediaService.seekable
        spacing: 10

        Time { text: root.clock(seek.held >= 0 ? seek.held * MediaService.length : MediaService.position) }
        Track {
            id: seek
            name: Tr.t("Position")
            Layout.fillWidth: true
            thickness: 4
            fill: Theme.indicator
            live: MediaService.canSeek
            value: MediaService.progress
            onReleased: value => MediaService.seek(value)
        }
        Time { text: root.clock(MediaService.length) }
    }

    Row {
        Layout.alignment: Qt.AlignHCenter
        visible: MediaService.available
        spacing: 10

        IconButton { round: true; icon: "󰒮"; name: Tr.t("Previous"); iconSize: 19; enabled: MediaService.canPrevious; onClicked: MediaService.previous() }
        IconButton { round: true; icon: MediaService.playing ? "󰏤" : "󰐊"; name: MediaService.playing ? Tr.t("Pause") : Tr.t("Play"); iconSize: 26; onClicked: MediaService.toggle() }
        IconButton { round: true; icon: "󰒭"; name: Tr.t("Next"); iconSize: 19; enabled: MediaService.canNext; onClicked: MediaService.next() }
    }

    component Time: Text {
        font.family: Theme.fontMono
        font.pixelSize: Theme.fontSizeLabel
        color: Theme.textMuted
    }
}
