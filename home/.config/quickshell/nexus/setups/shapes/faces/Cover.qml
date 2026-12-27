import QtQuick
import qs.services.media
import qs.modules.common
import qs.modules.common.widgets

// The cover of what plays, a note without one
Item {
    id: root
    property bool live: true
    property int pixels: 240
    property real topLeft: 0
    property real topRight: 0
    property real bottomLeft: 0
    property real bottomRight: 0
    Uses { service: MediaIsland; key: "viewers"; active: root.live }

    Rectangle {
        id: outline
        anchors.fill: parent
        topLeftRadius: root.topLeft
        topRightRadius: root.topRight
        bottomLeftRadius: root.bottomLeft
        bottomRightRadius: root.bottomRight
        color: Appearance.colors.colSecondaryContainer
        layer.enabled: true
    }
    MaterialSymbol {
        anchors.centerIn: parent
        visible: picture.status !== Image.Ready
        text: "music_note"
        fill: 1
        iconSize: Math.min(root.width, root.height) / 3
        color: Appearance.colors.colOnSecondaryContainer
    }
    Masked {
        anchors.fill: parent
        visible: picture.status === Image.Ready
        mask: outline
        Image {
            id: picture
            anchors.fill: parent
            asynchronous: true
            retainWhileLoading: true
            source: MediaIsland.hasMedia ? MediaIsland.artSource : ""
            fillMode: Image.PreserveAspectCrop
            sourceSize: Qt.size(root.pixels, root.pixels)
        }
    }
}
