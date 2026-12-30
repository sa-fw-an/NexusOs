import QtQuick
import qs.modules.common

/**
 * The desktop picture, kept on the graphics card only. Qt also keeps every decoded Image in normal memory (9.5 MB at
 * 1920x1080), so the picture is drawn once, pixel for pixel, into a texture and the Image is let go.
 * Textures die with their window (it is unmapped under fullscreen apps), so the picture is loaded again as soon as the
 * window goes; a small copy under it is always there, so the desktop is never empty while that load runs.
 */
Item {
    id: root
    property string source: ""
    property size pixels
    property bool shown: true  // false: nothing is drawn (a video draws instead)
    property bool mapped: true // the window is on screen
    property bool held: false  // the texture has the current picture, the Image is empty
    property bool drawn: false // the texture has a picture and belongs to this window
    property bool loaded: false // this source was ready once: from then on something is always drawn

    opacity: root.loaded && root.shown ? 1 : 0
    Behavior on opacity {
        animation: Appearance.animation.elementMoveEnter.numberAnimation.createObject(this)
    }

    function capture() { if (full.status === Image.Ready && root.mapped) tex.scheduleUpdate(); }
    function windowGone() { root.drawn = false; root.held = false; root.capture(); }
    onSourceChanged: { root.loaded = false; root.held = false; }
    onPixelsChanged: root.held = false
    onMappedChanged: root.windowGone()
    readonly property var win: root.Window.window
    onWinChanged: root.windowGone()

    Image { // the small copy
        anchors.fill: parent
        source: root.source
        sourceSize: Qt.size(480, 480)
        autoTransform: true // a photo held upright
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: false
    }
    Image {
        id: full
        visible: false
        width: root.pixels.width; height: root.pixels.height
        source: root.held ? "" : root.source
        sourceSize: root.pixels
        autoTransform: true
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        retainWhileLoading: true
        cache: false
        smooth: false
        onStatusChanged: if (status === Image.Ready) { root.loaded = true; root.capture(); }
    }
    ShaderEffectSource {
        id: tex
        visible: false
        sourceItem: full
        live: false
        smooth: false
        width: full.width; height: full.height
        textureSize: Qt.size(full.width, full.height)
        onScheduledUpdateCompleted: if (full.status === Image.Ready && root.mapped) { root.drawn = true; root.held = true; }
    }
    ShaderEffect {
        anchors.fill: parent
        visible: root.drawn || full.status === Image.Ready
        blending: root.opacity < 1
        property var source: tex
    }
}
