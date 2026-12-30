// From impasto (github.com/andreumassanet/impasto), desktop/faces/{Squares,Wides,Larges}.qml. GPL-3.0.
import QtQuick

import "../theme"
import "../services"
import "../components"

Card {
    id: face

    readonly property string title: MediaService.title !== "" ? MediaService.title : Tr.t("Nothing playing")

    media: true

    component Transport: Row {
        enabled: MediaService.available
        opacity: MediaService.available ? 1 : 0.4

        IconButton {
            iconColor: face.ink.text
            icon: "󰒮"; name: Tr.t("Previous")
            iconSize: 16
            onClicked: MediaService.previous()
        }

        IconButton {
            iconColor: face.ink.text
            icon: MediaService.playing ? "󰏤" : "󰐊"; name: MediaService.playing ? Tr.t("Pause") : Tr.t("Play")
            iconSize: 18
            onClicked: MediaService.toggle()
        }

        IconButton {
            iconColor: face.ink.text
            icon: "󰒭"; name: Tr.t("Next")
            iconSize: 16
            onClicked: MediaService.next()
        }
    }

    WidgetFace {
        anchors.fill: parent
        visible: face.family !== "4x4"
        plain: true
        size: face.size
        ink: face.ink
        label: MediaService.artist !== "" ? MediaService.artist : Tr.t("Music")
        reading: face.title
        readingSize: 20
        note: !MediaService.available ? Tr.t("play something") : MediaService.playing ? Tr.t("playing") : Tr.t("paused")
        extraShare: face.family === "4x2" ? 0.36 : 0

        CoverArt { anchors.fill: parent; ink: face.ink }

        extra: [
            Transport {
                visible: face.family === "4x2"
                anchors.bottom: parent.bottom
                anchors.right: parent.right
            }
        ]
    }

    Loader {
        anchors.fill: parent
        anchors.margins: 18
        active: face.family === "4x4"
        sourceComponent: Item {
            CoverArt {
                anchors.horizontalCenter: parent.horizontalCenter
                ink: face.ink
                width: words.y - 14
                height: width
            }

            Column {
                id: words
                y: buttons.y - height - 8
                width: parent.width
                spacing: 2

                Text {
                    width: parent.width
                    textFormat: Text.PlainText
                    text: face.title
                    elide: Text.ElideRight
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeMedium
                    font.weight: Font.DemiBold
                    color: face.ink.text
                }

                Text {
                    width: parent.width
                    textFormat: Text.PlainText
                    text: MediaService.available ? MediaService.artist : Tr.t("play something")
                    elide: Text.ElideRight
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    color: face.ink.muted
                }
            }

            Transport {
                id: buttons
                spacing: 14
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
            }
        }
    }
}
