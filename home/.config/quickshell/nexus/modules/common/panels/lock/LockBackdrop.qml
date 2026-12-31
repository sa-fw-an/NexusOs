import QtQuick
import Quickshell
import qs.modules.common.effects
import qs.modules.common
import qs.modules.common.functions

/**
 * NexusOS lock backdrop: the wallpaper, blurred and dimmed. Drawn by every lock surface and by the
 * lock/unlock curtain (LockScreen.qml), so the two match pixel for pixel and the hand-over between
 * them is invisible.
 * Cheap enough to stay up for hours: the wallpaper is decoded at 1/4 of the screen size, blurred
 * once into a cached layer and scaled up (linear filtering), so a frame is one texture draw.
 * Same look as the desktop's lock blur (Config lock.blur.*: radius 100 ~ sigma 30 px, zoom 1.1).
 */
Item {
    id: root

    readonly property string wallpaper: {
        const bg = Config.options.background;
        const p = bg.wallpaperPath ?? "";
        const video = /\.(mp4|webm|mkv|avi|mov)$/i.test(p);
        return video ? (bg.thumbnailPath ?? "") : p;
    }
    readonly property int factor: 4
    readonly property real zoom: Config.options.lock.blur.extraZoom ?? 1.1
    // Qt's GaussianBlur: deviation = (radius + 1) / 3.3, at full size -> scaled to the small image
    readonly property int smallRadius: Math.max(2, Math.round((Config.options.lock.blur.radius ?? 100) / root.factor))
    // size the blur is prepared for: the screen's, so a window that is not mapped yet (the curtain)
    // still decodes the wallpaper up front and draws it on its first frame
    property size targetSize: Qt.size(width, height)
    property real dim: 0.3 // colLayer0 veil over the blur (matches the old lock)

    clip: true

    Rectangle { // shown while the image loads, and if there is no wallpaper
        anchors.fill: parent
        color: Appearance.colors.colLayer0
    }

    Item {
        id: small
        width: Math.max(1, Math.ceil(root.targetSize.width / root.factor))
        height: Math.max(1, Math.ceil(root.targetSize.height / root.factor))
        x: (root.width - width) / 2
        y: (root.height - height) / 2
        scale: root.zoom * Math.max(root.width / width, root.height / height)
        visible: img.status === Image.Ready && root.width > 0
        // rendered once into a texture; redrawn only if the wallpaper/size changes
        layer.enabled: true
        layer.smooth: true

        Image {
            id: img
            anchors.fill: parent
            autoTransform: true // a photo held upright, as on the desktop
            // only once the window has its real size: a load at 0x0 (a layer window before its
            // first configure) decodes a 1 px image, i.e. a flat colour
            source: (root.wallpaper && root.targetSize.width >= 64 && root.targetSize.height >= 64)
                ? (root.wallpaper.startsWith("/") ? FileUtils.fileUrl(root.wallpaper) : root.wallpaper) : ""
            sourceSize: Qt.size(small.width, small.height)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true // cache: true -> instant for the second user (curtain and lock share it)
            cache: true
            smooth: true
            visible: false
        }
        GaussianBlur {
            anchors.fill: parent
            source: img
            radius: root.smallRadius
            samples: root.smallRadius * 2 + 1
        }
    }

    Rectangle {
        anchors.fill: parent
        color: Appearance.colors.colLayer0
        opacity: root.dim
    }

    // faint static grain breaks up 8-bit banding in the smooth gradients (one tiled
    // 128 px texture, drawn once; invisible at normal viewing distance)
    Image {
        anchors.fill: parent
        source: Quickshell.shellPath("assets/images/lock-noise.png")
        fillMode: Image.Tile
        smooth: false
        opacity: 0.035
    }
}
