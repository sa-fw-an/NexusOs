import QtQuick
import qs.modules.common
import qs.modules.common.widgets

/**
 * A dock icon that stays sharp at every size: at rest it is rasterised at exactly its displayed size,
 * while magnified it switches to a copy rasterised at the maximum magnified size (no upscaling).
 */
Item {
    id: root
    required property string source
    property real restSize: 56   // displayed size when not magnified
    property real maxSize: 90    // largest displayed size while magnified
    property bool dark: true
    property string symbol: "apps"       // drawn when the icon theme has nothing at all for this item
    property bool symbolWanted: true     // false while the icon list is still being read

    readonly property bool atRest: Math.abs(width - restSize) < 0.5

    MaterialSymbol {
        visible: root.source === "" && root.symbolWanted
        anchors.centerIn: parent
        text: root.symbol
        iconSize: Math.round(root.width * 0.62)
        color: Appearance.colors.colOnLayer0
    }

    // The bin is white and so is the dock in light mode: an icon whose rim is close to the dock's colour gets a flat
    // outline. Drawn once at the largest size and scaled, so magnifying never repaints it.
    Canvas {
        id: outline
        readonly property color dock: Appearance.colors.colLayer0
        readonly property color ink: Appearance.colors.colOutline
        readonly property real edge: 2
        property bool faint: false
        anchors.centerIn: parent
        width: root.maxSize + 2 * edge
        height: width
        scale: root.width / root.maxSize
        function load() { if (root.source !== "" && available) { if (isImageLoaded(root.source)) requestPaint(); else loadImage(root.source); } }
        onAvailableChanged: load()
        onImageLoaded: requestPaint()
        onDockChanged: requestPaint()
        onInkChanged: requestPaint()
        Connections {
            target: root
            function onSourceChanged() { outline.requestPaint(); outline.load(); }
        }
        onPaint: {
            const c = getContext("2d");
            c.reset();
            outline.faint = false;
            if (root.source === "" || !isImageLoaded(root.source)) return;
            const n = 24;
            c.drawImage(root.source, 1, 1, n - 2, n - 2);
            const px = c.getImageData(0, 0, n, n).data;
            const solid = (x, y) => px[(y * n + x) * 4 + 3] > 200;
            let rim = 0, lost = 0; // the rim is what separates an icon from the dock; a sign in the middle does not help
            for (let y = 1; y < n - 1; y++) for (let x = 1; x < n - 1; x++) {
                if (!solid(x, y) || (solid(x - 1, y) && solid(x + 1, y) && solid(x, y - 1) && solid(x, y + 1))) continue;
                const p = (y * n + x) * 4;
                rim++;
                if (Appearance.contrast(Qt.rgba(px[p] / 255, px[p + 1] / 255, px[p + 2] / 255, 1), outline.dock) < 1.35) lost++;
            }
            c.reset();
            outline.faint = rim > 0 && lost / rim > 0.5;
            if (!outline.faint) return;
            for (let a = 0; a < 16; a++)
                c.drawImage(root.source, edge + edge * Math.cos(a * Math.PI / 8), edge + edge * Math.sin(a * Math.PI / 8), root.maxSize, root.maxSize);
            c.globalCompositeOperation = "source-in";
            c.fillStyle = outline.ink;
            c.fillRect(0, 0, width, height);
        }
    }

    Item {
        anchors.fill: parent

        Image {
            anchors.fill: parent
            visible: root.atRest
            source: root.source
            sourceSize: Qt.size(Math.round(root.restSize), Math.round(root.restSize))
            smooth: true
            asynchronous: false
        }
        Image {
            anchors.fill: parent
            visible: !root.atRest
            source: root.source
            sourceSize: Qt.size(Math.ceil(root.maxSize), Math.ceil(root.maxSize))
            smooth: true
            mipmap: true
            asynchronous: false
        }
    }
}
