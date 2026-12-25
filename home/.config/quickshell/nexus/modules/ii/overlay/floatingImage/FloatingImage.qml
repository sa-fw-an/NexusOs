pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.modules.common.effects
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.request
import qs.modules.ii.overlay

StyledOverlayWidget {
    id: root
    showClickabilityButton: false
    resizable: false
    clickthrough: true

    property string imageSource: Config.options.overlay.floatingImage.imageSource
    property real scaleFactor: Config.options.overlay.floatingImage.scale
    property int imageWidth: 0
    property int imageHeight: 0

    // Override to always save 0 size
    function savePosition(xPos = root.x, yPos = root.y, width = 0, height = 0) {
        root.persistentStateEntry.x = Math.round(xPos);
        root.persistentStateEntry.y = Math.round(yPos);
        root.persistentStateEntry.width = 0
        root.persistentStateEntry.height = 0
    }

    onImageSourceChanged: root.load()
    Component.onCompleted: root.load()
    function load() {
        if (root.imageSource === "") imageDownloader.cancel();
        else imageDownloader.fetch(root.imageSource, `${Directories.tempImages}/${Qt.md5(root.imageSource)}`);
    }
    onScaleFactorChanged: {
        setSize();
    }

    function setSize() {
        bg.implicitWidth = root.imageWidth * root.scaleFactor;
        bg.implicitHeight = root.imageHeight * root.scaleFactor;
    }

    contentItem: OverlayBackground {
        id: bg
        color: ColorUtils.transparentize(Appearance.m3colors.m3surfaceContainer, root.actuallyPinned ? 1 : 0)
        radius: root.contentRadius

        WheelHandler {
            onWheel: (event) => {
                if (event.angleDelta.y < 0) {
                    Config.options.overlay.floatingImage.scale = Math.max(0.1, Config.options.overlay.floatingImage.scale - 0.1);
                }
                else if (event.angleDelta.y > 0) {
                    Config.options.overlay.floatingImage.scale = Math.min(5.0, Config.options.overlay.floatingImage.scale + 0.1);
                }
            }
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        }

        layer.enabled: true
        layer.effect: OpacityMask {
            maskSource: Rectangle {
                width: bg.width
                height: bg.height
                radius: bg.radius
            }
        }

        AnimatedImage {
            id: animatedImage
            anchors.centerIn: parent
            width: root.imageWidth * root.scaleFactor
            height: root.imageHeight * root.scaleFactor
            sourceSize: {
                const dpr = (QsWindow.window as QsWindow)?.devicePixelRatio ?? 1;
                return Qt.size(width * dpr, height * dpr);
            }

            playing: visible
            asynchronous: true
            source: ""

            PictureRequest {
                id: imageDownloader
                options: ["--connect-timeout", "15", "--speed-limit", "1", "--speed-time", "30"] // a large one may take its time

                onFetched: (path, info) => {
                    const size = info.match(/\d+\s*x\s*\d+/g)?.pop().split("x"); // the last one: a JPEG names its density first
                    if (path === "" || !size) return;
                    root.imageWidth = Number(size[0]);
                    root.imageHeight = Number(size[1]);
                    root.setSize();
                    animatedImage.source = Qt.resolvedUrl(path);
                }
            }
        }
    }
}
