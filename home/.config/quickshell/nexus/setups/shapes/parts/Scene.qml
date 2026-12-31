// From end4-pC (https://github.com/pctrade/end4-pC, GPL-3.0), modules/ii/background/CenteredWallpaper.qml
import QtQuick
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import "../faces"

// The wallpaper in a large Material shape on a plain background; a click makes it jump a little.
// `dim` > 0 shows the whole wallpaper behind the shape as well, darkened that much.
Item {
    id: root
    property int shape: MaterialShape.Shape.Sunny
    property real share: 0.735 // of the screen's height
    property real dim: 0
    property real lift: 0 // px above the middle
    readonly property string file: /\.(mp4|webm|mkv|avi|mov)$/i.test(Config.options.background.wallpaperPath) ? Config.options.background.thumbnailPath : Config.options.background.wallpaperPath
    readonly property real side: Math.round(height * root.share)

    function clicked(x: real, y: real): void { if (Math.hypot(x - whole.x - whole.width / 2, y - whole.y - whole.height / 2) < root.side / 2) whole.thump(); }

    // Decoded at the size on screen. A new wallpaper replaces the old one when it is ready; only the very first fades in.
    component Picture: Image {
        id: shown
        property bool seen: false
        autoTransform: true // a photo held upright, as on the desktop
        source: FileUtils.fileUrl(root.file)
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        retainWhileLoading: true
        onStatusChanged: if (status === Image.Ready) seen = true
    }

    Rectangle { anchors.fill: parent; color: Appearance.colors.colLayer0Base }
    Loader {
        anchors.fill: parent
        active: root.dim > 0
        sourceComponent: Item {
            Picture {
                anchors.fill: parent
                sourceSize: Qt.size(root.width, root.height)
                opacity: seen ? 1 : 0
                Behavior on opacity { animation: Appearance.animation.elementMoveEnter.numberAnimation.createObject(this) }
            }
            Rectangle { anchors.fill: parent; color: Qt.alpha(Appearance.colors.colLayer0Base, root.dim) }
        }
    }

    Item {
        id: whole
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -root.lift
        width: root.side
        height: root.side
        property real zoom: 1
        scale: zoom
        MaterialShape { id: outline; anchors.fill: parent; shape: root.shape; color: Appearance.colors.colPrimaryContainer; layer.enabled: true }
        Masked {
            anchors.fill: parent
            opacity: picture.seen ? 1 : 0
            Behavior on opacity { animation: Appearance.animation.elementMoveEnter.numberAnimation.createObject(this) }
            mask: outline
            Picture {
                id: picture
                property real zoom: 1
                anchors.fill: parent
                sourceSize: root.dim > 0 ? Qt.size(root.width, root.height) : Qt.size(Math.ceil(root.side * 1.08), Math.ceil(root.side * 1.08)) // the same picture as behind it, so both change at once
                scale: 1.02 / whole.zoom * zoom
            }
        }
        SequentialAnimation {
            id: jump
            NumberAnimation { target: whole; property: "zoom"; to: 1.06; duration: 300; easing.type: Easing.OutQuad }
            NumberAnimation { target: whole; property: "zoom"; to: 1; duration: 500; easing.type: Easing.InOutQuad }
        }
        SequentialAnimation {
            id: follow
            PauseAnimation { duration: 200 }
            NumberAnimation { target: picture; property: "zoom"; to: 1.08; duration: 250; easing.type: Easing.OutQuad }
            NumberAnimation { target: picture; property: "zoom"; to: 1; duration: 350; easing.type: Easing.InOutQuad }
        }
        function thump(): void { if (!jump.running && !follow.running && !Appearance.reduceMotion) { jump.start(); follow.start(); } }
    }
}
