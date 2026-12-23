import QtQuick
import QtQuick.Window

// `source` with a soft shadow under it
Item {
    id: root
    property var source: null
    property real radius: Math.floor(samples / 2)
    property int samples: 9
    property color color: "black"
    property real horizontalOffset: 0
    property real verticalOffset: 0
    property real spread: 0
    property bool cached: false
    property bool transparentBorder: true

    Item {
        anchors.fill: parent
        GaussianBlur {
            id: blur
            width: parent.width
            height: parent.height
            x: Math.round(root.horizontalOffset)
            y: Math.round(root.verticalOffset)
            source: root.source
            radius: root.radius * Screen.devicePixelRatio
            samples: root.samples * Screen.devicePixelRatio
            thickness: root.spread
            transparentBorder: root.transparentBorder
            shade: root.color
            alphaOnly: true
            ShaderEffect { // the source itself, on top
                x: blur.outputRect.x - parent.x
                y: blur.outputRect.y - parent.y
                width: root.transparentBorder ? blur.outputRect.width : blur.width
                height: root.transparentBorder ? blur.outputRect.height : blur.height
                property Item source: blur.output
            }
        }
        Loader {
            x: -blur.reach + root.horizontalOffset
            y: -blur.reach + root.verticalOffset
            width: blur.width + 2 * blur.reach
            height: blur.height + 2 * blur.reach
            active: root.cached
            sourceComponent: ShaderEffectSource { sourceItem: blur; hideSource: true; sourceRect: Qt.rect(-blur.reach, -blur.reach, width, height) }
        }
    }
}
