import QtQuick

// The wallpaper at screen size, kept on the graphics card only: Qt also keeps every decoded Image in normal memory
// (9.5 MB here), so the picture is drawn once into a texture and the Image is let go. It sits outside the content,
// so this happens right after start, under the shell's own wallpaper, and the first opening finds it ready.
// A new window (a screen that was off comes back) has no textures: load it again.
Item {
    id: wh
    property bool held: false
    property real natW: 1
    property real natH: 1
    readonly property bool ready: held || pix.status === Image.Ready
    readonly property alias texture: tex
    readonly property var win: wh.Window.window
    required property string wallpaper
    required property real zoom // the desktop's parallax zoom
    readonly property int px: Math.round((wh.win?.width ?? 1920) * wh.zoom)
    onWinChanged: held = false
    onPxChanged: held = false
    onWallpaperChanged: held = false
    width: 1; height: 1
    Image {
        id: pix
        visible: false
        cache: false
        autoTransform: true // a photo held upright, as on the desktop
        source: wh.held ? "" : wh.wallpaper
        sourceSize.width: wh.px
        onStatusChanged: if (status === Image.Ready) { wh.natW = implicitWidth; wh.natH = implicitHeight; tex.scheduleUpdate(); }
    }
    ShaderEffectSource {
        id: tex
        visible: false
        sourceItem: pix
        live: false
        width: wh.natW; height: wh.natH
        textureSize: Qt.size(wh.natW, wh.natH)
        onScheduledUpdateCompleted: if (pix.status === Image.Ready) wh.held = true
    }
    ShaderEffect { width: 1; height: 1; visible: !wh.held && pix.status === Image.Ready; property var source: tex } // asks for that one drawing
}
