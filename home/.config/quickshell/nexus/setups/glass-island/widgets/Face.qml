// From iNiR by snowarch (https://github.com/snowarch/inir), GPL-3.0-only
// (families/iris/widgets/IrisWidgetFace.qml): a card of glass, lit by the wallpaper behind it.
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Widgets
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.motion
import ".."

Item {
    id: root
    property string size: "m"
    property bool live: false
    property bool preview: false
    readonly property bool small: size === "s"
    readonly property bool medium: size === "m"
    readonly property bool large: size === "l"
    property real padding: 15
    readonly property Look look: Look {}
    default property alias content: body.data

    function enter() { arrive.restart(); }
    transform: Translate { id: rise }
    ParallelAnimation {
        id: arrive
        Anim { target: root; property: "opacity"; from: 0; to: 1; type: Anim.SlowEffects }
        Anim { target: rise; property: "y"; from: 8; to: 0; type: Anim.EmphasizedDecel }
    }

    // where the card is on the screen; every step up is read, so the picture under it follows a drag
    readonly property point at: {
        let x = 0, y = 0;
        for (let p = root; p; p = p.parent) { x += p.x; y += p.y; }
        return Qt.point(x, y);
    }
    readonly property var screen: root.QsWindow.window?.screen ?? null
    readonly property real screenW: screen?.width ?? 1920
    readonly property real screenH: screen?.height ?? 1080

    ClippingRectangle {
        anchors.fill: parent
        radius: root.look.radius
        color: root.look.surface
        // blurred at a fifth of the size and drawn large: soft, and next to nothing to render
        Item {
            id: picture
            readonly property int part: 5
            width: Math.ceil(root.screenW / part)
            height: Math.ceil(root.screenH / part)
            x: root.preview ? -width : -root.at.x
            y: root.preview ? -height : -root.at.y
            scale: part
            transformOrigin: Item.TopLeft
            Image {
                id: wall
                anchors.fill: parent
                visible: false
                autoTransform: true // a photo held upright, as on the desktop
                source: FileUtils.fileUrl(/\.(mp4|webm|mkv|avi|mov)$/i.test(Config.options.background.wallpaperPath) ? Config.options.background.thumbnailPath : Config.options.background.wallpaperPath)
                sourceSize: Qt.size(width, height)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                retainWhileLoading: true
            }
            MultiEffect {
                anchors.fill: parent
                source: wall
                autoPaddingEnabled: false
                blurEnabled: true
                blur: 1
                blurMax: 10
                saturation: 0.25
            }
        }
        Rectangle { anchors.fill: parent; color: Qt.alpha(root.look.surface, 0.78) }
    }
    Rectangle { // the lit edge
        anchors.fill: parent
        radius: root.look.radius
        color: "transparent"
        border.width: 1
        border.color: Qt.alpha(root.look.dark ? "#ffffff" : root.look.ink, 0.1)
    }
    Item {
        id: body
        anchors { fill: parent; margins: root.padding }
    }
}
