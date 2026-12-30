pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.services
import qs.modules.common.effects
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.request
import qs.modules.common.widgets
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
    property bool failed: false
    function load() {
        root.failed = false;
        probe.path = "";
        const file = root.localFile(root.imageSource);
        if (root.imageSource === "") { imageDownloader.cancel(); root.show("", 0, 0); }
        else if (file !== "") { // a picture on this computer needs no download
            imageDownloader.path = file;
            imageDownloader.ask(["sh", "-c", '[ -f "$1" ] && file -b -- "$1"', "nexus", file]);
        } else imageDownloader.fetch(root.imageSource, `${Directories.tempImages}/${Qt.md5(root.imageSource)}`);
    }
    function localFile(address: string): string {
        if (/^file:\/\//.test(address)) { try { return decodeURIComponent(address.slice(7)); } catch (e) { return address.slice(7); } }
        return /^(\/|~\/)/.test(address) ? address.replace(/^~/, Quickshell.env("HOME")) : "";
    }
    function show(path: string, w: int, h: int): void { // "" = none
        root.imageWidth = w;
        root.imageHeight = h;
        root.setSize();
        animatedImage.source = path === "" ? "" : FileUtils.fileUrl(path);
    }
    function giveUp(): void {
        root.failed = true;
        root.show("", 0, 0);
    }
    onScaleFactorChanged: {
        setSize();
    }

    function setSize() {
        const none = root.imageWidth === 0;
        bg.implicitWidth = none ? note.implicitWidth + 32 : root.imageWidth * root.scaleFactor;
        bg.implicitHeight = none ? note.implicitHeight + 32 : root.imageHeight * root.scaleFactor;
    }

    contentItem: OverlayBackground {
        id: bg
        color: ColorUtils.transparentize(Appearance.m3colors.m3surfaceContainer, root.actuallyPinned ? 1 : 0)
        radius: root.contentRadius

        WheelHandler {
            onWheel: (event) => {
                const n = ScrollUtils.amounts("floatingImage", event);
                if (n !== 0) Config.options.overlay.floatingImage.scale = Math.max(0.1, Math.min(5.0, Config.options.overlay.floatingImage.scale + 0.1 * n));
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

        StyledText { // instead of the picture
            id: note
            anchors.centerIn: parent
            visible: root.imageWidth === 0 && OverlayContext.present // not on the desktop, when it is pinned
            text: root.imageSource === "" ? Translation.tr("No picture is set") : root.failed ? Translation.tr("The picture can't be used.") : ""
            color: Appearance.colors.colSubtext
        }
        Image { // tells the size when `file` does not (AVIF, SVG, lossless WebP)
            id: probe
            property string path: ""
            visible: false
            asynchronous: true
            source: path === "" ? "" : FileUtils.fileUrl(path)
            onStatusChanged: {
                if (status === Image.Ready) root.show(path, implicitWidth, implicitHeight);
                else if (status === Image.Error) root.giveUp();
                else return;
                path = "";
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
                    if (path === "") return root.giveUp();
                    if (!size) { probe.path = ""; probe.path = path; return; }
                    root.show(path, Number(size[0]), Number(size[1]));
                }
            }
        }
    }
}
