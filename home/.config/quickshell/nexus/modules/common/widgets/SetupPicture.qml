import QtQuick
import Quickshell.Widgets
import qs.services
import qs.modules.common
import qs.modules.common.motion

// The picture of a desktop setup (services/Setups.qml), 16:9. The standard desktop shows its wallpaper.
ClippingRectangle {
    id: root
    required property var setup
    property int pixels: 480 // how wide it is loaded
    readonly property string wanted: Setups.picture(root.setup)
    property bool spare: false
    onWantedChanged: root.spare = false

    color: Appearance.m3colors.m3surfaceContainer
    radius: Appearance.rounding.small
    Image {
        anchors.fill: parent
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        sourceSize.width: root.pixels
        source: root.spare ? Setups.sparePicture(root.setup) : root.wanted
        onStatusChanged: if (status === Image.Error && !root.spare) root.spare = true
        opacity: status === Image.Ready ? 1 : 0
        Behavior on opacity {
            Anim { type: Anim.FastEffects }
        }
    }
}
