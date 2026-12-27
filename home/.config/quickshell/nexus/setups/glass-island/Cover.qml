import QtQuick
import Quickshell.Widgets
import qs.services.media

// The cover of what is playing, or a note when it has none.
ClippingRectangle {
    id: root
    required property Look look
    property real noteSize: height * 0.4
    radius: 10
    color: look.fill
    Symbol { anchors.centerIn: parent; look: root.look; text: "music_note"; size: root.noteSize / root.look.k; color: root.look.third; visible: art.status !== Image.Ready }
    Image {
        id: art
        anchors.fill: parent
        source: MediaIsland.hasMedia ? MediaIsland.artUrl : ""
        sourceSize: Qt.size(256, 256)
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        retainWhileLoading: true
    }
}
