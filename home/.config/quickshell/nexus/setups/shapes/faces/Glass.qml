// From end4-pC (https://github.com/pctrade/end4-pC, GPL-3.0), modules/common/widgets/FrostedGlass.qml
import QtQuick
import Quickshell
import qs.modules.common
import qs.modules.common.functions

// The wallpaper where this item lies on the screen, soft and tinted. It follows the item while it is dragged.
ShaderEffect {
    id: root
    property real radius: 0
    property color tint: Appearance.colors.colLayer1
    property real share: Appearance.m3colors.darkmode ? 0.62 : 0.72
    property real soft: 5
    property color rim: Qt.alpha(Appearance.colors.colOnLayer1, 0.1)
    property bool ready: false
    property real shape: 16 / 9 // of the picture
    readonly property string file: /\.(mp4|webm|mkv|avi|mov)$/i.test(Config.options.background.wallpaperPath) ? Config.options.background.thumbnailPath : Config.options.background.wallpaperPath
    readonly property var origin: { // every parent's place is read here, so a move of any of them counts
        let x = 0, y = 0;
        for (let i = root; i; i = i.parent) { x += i.x; y += i.y; }
        return Qt.point(x, y);
    }
    readonly property var view: Qt.size(root.QsWindow.window?.screen?.width ?? 1920, root.QsWindow.window?.screen?.height ?? 1080)
    readonly property var crop: { // the part of the picture that a filled screen shows
        const shape = root.shape / (root.view.width / root.view.height);
        return shape > 1 ? Qt.point(1 / shape, 1) : Qt.point(1, shape);
    }
    property size size: Qt.size(width, height)
    property Image wall: Image {
        id: picture
        autoTransform: true // a photo held upright, as on the desktop
        source: FileUtils.fileUrl(root.file)
        sourceSize.height: 540 // one size for all cards: they share the texture
        asynchronous: true
        retainWhileLoading: true
        onStatusChanged: if (status === Image.Ready) { root.shape = implicitWidth / implicitHeight; root.ready = true; }
    }
    visible: root.ready
    fragmentShader: `file://${Quickshell.shellPath("setups/shapes/faces/glass.frag.qsb")}`
}
