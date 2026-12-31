// After the card of impasto (github.com/andreumassanet/impasto), desktop/Widget.qml. GPL-3.0.
import QtQuick
import QtQuick.Effects
import Quickshell.Widgets
import qs.modules.common
import qs.modules.common.functions
import "../theme"
import "../services"

// The dark glass under an Analogue or Modern widget. The glass is a tiny copy of the wallpaper stretched over the screen
// and cut out where the widget lies: it looks blurred and costs one small picture for all of them.
Item {
    id: root

    property string size: "m"
    property bool live: true
    property bool preview: false
    property bool plain: false // the content alone, for a face inside another one
    property var ink: Theme.ink

    property bool weather: false
    property bool stats: false
    property bool media: false

    default property alias content: inside.data

    readonly property string family: root.size === "s" ? "2x2" : root.size === "l" ? "4x4" : "4x2"

    readonly property Item widget: {
        for (let item = root.parent; item; item = item.parent)
            if (item.targetX !== undefined && item.scaledScreenWidth !== undefined) return item
        return null
    }

    Uses { active: root.live && !root.plain; weather: root.weather; stats: root.stats; media: root.media }

    Loader {
        anchors.fill: parent
        active: !root.plain
        sourceComponent: Item {
            RectangularShadow {
                anchors.fill: parent
                radius: Theme.desktopRadius
                blur: 18
                offset.y: 4
                color: Theme.dark ? "#66000000" : "#33000000"
            }

            ClippingRectangle {
                anchors.fill: parent
                radius: Theme.desktopRadius
                color: "transparent"

                Image {
                    visible: !root.preview
                    x: -(root.widget?.x ?? 0)
                    y: -(root.widget?.y ?? 0)
                    width: root.widget?.scaledScreenWidth ?? 1920
                    height: root.widget?.scaledScreenHeight ?? 1080
                    readonly property string path: Config.options.background.wallpaperPath
                    autoTransform: true // a photo held upright, as on the desktop
                    source: FileUtils.fileUrl(/\.(mp4|webm|mkv|avi|mov)$/i.test(path) ? Config.options.background.thumbnailPath : path)
                    sourceSize: Qt.size(48, 27)
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                }

                Rectangle {
                    anchors.fill: parent
                    color: root.ink.ground
                    opacity: root.preview ? 0.92 : root.ink.groundOpacity
                }
            }

            Rectangle {
                anchors.fill: parent
                radius: Theme.desktopRadius
                color: "transparent"
                border.color: root.ink.border
                border.width: 1
            }
        }
    }

    Item {
        id: inside
        anchors.fill: parent
    }
}
