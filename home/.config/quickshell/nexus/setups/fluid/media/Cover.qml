import qs.services
import qs.modules.common
import qs.modules.common.motion
import qs.modules.common.widgets
import QtQuick
import Quickshell.Widgets

// The playing song's cover in a circle; a note while there is none.
ClippingRectangle {
    id: root
    radius: width / 2
    color: Appearance.m3colors.m3surfaceContainerHighest
    MaterialSymbol {
        anchors.centerIn: parent
        text: "art_track"
        iconSize: root.width * 0.35
        color: Appearance.m3colors.m3onSurfaceVariant
        visible: art.status !== Image.Ready
    }
    Image {
        id: art
        anchors.fill: parent
        source: MprisController.activePlayer?.trackArtUrl ?? ""
        sourceSize: Qt.size(root.width * 1.5, root.width * 1.5)
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        opacity: status === Image.Ready ? 1 : 0
        Behavior on opacity { Anim { type: Anim.DefaultEffects } }
    }
}
