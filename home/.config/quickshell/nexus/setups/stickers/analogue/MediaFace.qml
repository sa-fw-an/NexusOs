// From impasto (github.com/andreumassanet/impasto), desktop/faces/analogue/MediaFace.qml. GPL-3.0.
import QtQuick

import "../theme"
import "../services"
import "../components"

Instrument {
    id: face

    media: true

    readonly property bool something: MediaService.available

    line: MediaService.title !== "" ? MediaService.title
        : (face.something ? MediaService.identity : Tr.t("Nothing playing"))
    reading: MediaService.title !== "" ? MediaService.title
        : (face.something ? MediaService.identity : Tr.t("Nothing playing"))
    note: face.something
        ? `${MediaService.artist !== "" ? MediaService.artist + " · " : ""}${MediaService.playing ? Tr.t("playing") : Tr.t("paused")}`
        : Tr.t("play something")
    filled: true

    Record {
        anchors.centerIn: parent
        ink: face.ink
        size: Math.min(parent.width, parent.height)
        playing: MediaService.playing
        spinning: MediaService.playing && face.live
        art: MediaService.artUrl
    }

    extra: [
        Column {
            visible: !face.large
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            spacing: 8

            UsageBar {
                width: parent.width
                progress: MediaService.progress
                fillColor: face.ink.accent
                trackColor: face.ink.raised
            }

            Row {
                spacing: 2
                enabled: face.something
                opacity: face.something ? 1 : 0.4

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
        }
    ]

    body: [
        Column {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 14

            Text {
                width: parent.width
                text: MediaService.album !== "" ? MediaService.album : MediaService.identity
                textFormat: Text.PlainText
                elide: Text.ElideRight
                horizontalAlignment: Text.AlignHCenter
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeRegular
                color: face.ink.muted
            }

            UsageBar {
                width: parent.width
                progress: MediaService.progress
                fillColor: face.ink.accent
                trackColor: face.ink.raised
            }

            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 28
                enabled: face.something
                opacity: face.something ? 1 : 0.4

                IconButton {
                    iconColor: face.ink.text
                    icon: "󰒮"; name: Tr.t("Previous")
                    iconSize: 22
                    onClicked: MediaService.previous()
                }

                IconButton {
                    iconColor: face.ink.text
                    icon: MediaService.playing ? "󰏤" : "󰐊"; name: MediaService.playing ? Tr.t("Pause") : Tr.t("Play")
                    iconSize: 26
                    onClicked: MediaService.toggle()
                }

                IconButton {
                    iconColor: face.ink.text
                    icon: "󰒭"; name: Tr.t("Next")
                    iconSize: 22
                    onClicked: MediaService.next()
                }
            }
        }
    ]
}
