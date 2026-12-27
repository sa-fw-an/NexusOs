import QtQuick
import Quickshell.Widgets
import qs.services.media

// The cover of what plays.
ClippingRectangle {
    id: root
    property real noteSize: width * 0.4
    readonly property bool there: picture.status === Image.Ready
    color: there ? "transparent" : Look.fillHover
    Image {
        id: picture
        anchors.fill: parent
        source: MediaIsland.artUrl
        sourceSize: Qt.size(width * 2, height * 2)
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
    }
    Icon { visible: !root.there; anchors.centerIn: parent; text: "music"; size: root.noteSize; color: Look.second }
}
