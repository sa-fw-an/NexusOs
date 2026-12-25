import QtQuick
import Quickshell
import qs.modules.common.request

// A QR code (libqrencode's `qrencode`, text on stdin, nothing written to a file) with the light border of 4 dots the
// standard asks for. The picture has one pixel per dot and is enlarged unsmoothed by a whole number of screen pixels,
// so no edge is grey. It fills a square of at most `size`.
Image {
    id: root
    property string text: ""
    property real size: 264
    signal failed

    readonly property real ratio: root.QsWindow.window?.devicePixelRatio ?? Screen.devicePixelRatio
    readonly property int dots: root.implicitWidth // border included
    readonly property int dot: Math.max(1, Math.floor(root.size * root.ratio / Math.max(1, root.dots)))

    function clear() { request.cancel(); root.source = ""; }
    function draw(s) { root.clear(); root.text = s; request.ask(); }

    visible: root.status === Image.Ready
    width: root.dots * root.dot / root.ratio
    height: root.width
    smooth: false
    cache: false

    Request {
        id: request
        environment: ({ PAYLOAD: root.text })
        command: ["bash", "-c", 'set -o pipefail; printf "%s" "$PAYLOAD" | qrencode -t PNG -s 1 -m 4 -l M -o - | base64 -w0']
        onAnswered: (text, code) => {
            root.text = "";
            if (code === 0) root.source = "data:image/png;base64," + text.trim();
            else root.failed();
        }
    }
}
