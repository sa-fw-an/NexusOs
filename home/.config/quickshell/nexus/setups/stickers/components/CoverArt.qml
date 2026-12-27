// From impasto (github.com/andreumassanet/impasto), components/CoverArt.qml. GPL-3.0.
import QtQuick
import Quickshell.Widgets

import "../theme"
import "../services"

Item {
    id: root

    property real cornerScale: 1
    property var ink: Theme.islandInk
    property int sourceEdge: 0

    readonly property real size: Math.min(root.width, root.height)
    readonly property bool ready: MediaService.artUrl !== "" && art.status === Image.Ready

    ClippingRectangle {
        anchors.fill: parent
        radius: width * Theme.pictureCorner * root.cornerScale
        color: root.ready ? "transparent" : root.ink.raised

        Image {
            id: art

            anchors.fill: parent
            source: MediaService.artUrl
            visible: root.ready
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            sourceSize.width: root.sourceEdge > 0 ? root.sourceEdge : Math.ceil(root.size * 2 / 64) * 64
            sourceSize.height: root.sourceEdge > 0 ? root.sourceEdge : Math.ceil(root.size * 2 / 64) * 64

        }

        Text {
            anchors.centerIn: parent
            visible: !root.ready
            text: "󰎇"
            font.family: Theme.fontMono
            font.pixelSize: Math.round(root.size * 0.38)
            color: root.ink.muted
        }
    }
}
