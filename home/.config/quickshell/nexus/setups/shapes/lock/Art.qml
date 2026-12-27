import QtQuick
import Quickshell.Widgets
import qs.modules.common
import qs.modules.common.widgets

// The cover of the song, a note without one
ClippingRectangle {
    id: root
    property string source: ""
    radius: width / 2
    color: Appearance.colors.colSecondaryContainer
    MaterialSymbol { anchors.centerIn: parent; visible: picture.status !== Image.Ready; text: "music_note"; fill: 1; iconSize: Math.round(root.height / 3); color: Appearance.colors.colOnSecondaryContainer }
    Image { id: picture; anchors.fill: parent; source: root.source; sourceSize: Qt.size(root.width * 1.5, root.height * 1.5); fillMode: Image.PreserveAspectCrop; asynchronous: true; retainWhileLoading: true }
}
