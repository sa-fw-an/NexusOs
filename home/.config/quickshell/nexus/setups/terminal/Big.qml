// From iNiR by snowarch (https://github.com/snowarch/inir), GPL-3.0-only
// (families/ansi/style/TBig.qml): words as tall as a poster, built from half cells.
import QtQuick
import "Letters.js" as Letters

Canvas {
    id: root
    property string text: ""
    property color tone: Tui.accent
    property int size: 1
    readonly property int unitW: Tui.cw * size
    readonly property int unitH: Math.round(Tui.ch / 2) * size
    readonly property var glyphs: Array.from(text.toUpperCase()).map(c => Letters.of(c))
    readonly property int dots: glyphs.reduce((sum, g) => sum + g[0].length + 1, -1)
    function fit(w, h) { return Math.max(1, Math.min(Math.floor(w / Math.max(1, dots * Tui.cw)), Math.floor(h / (Math.round(Tui.ch / 2) * 5)))); }
    width: Math.max(1, dots * unitW)
    height: unitH * 5
    readonly property var watched: [text, tone, unitW, unitH]
    onWatchedChanged: requestPaint()
    onAvailableChanged: requestPaint()
    onVisibleChanged: requestPaint()
    onPaint: {
        const ctx = getContext("2d");
        ctx.reset();
        ctx.fillStyle = root.tone;
        let left = 0;
        for (const g of root.glyphs) {
            for (let y = 0; y < 5; y++)
                for (let x = 0; x < g[0].length; x++)
                    if (g[y][x] === "#") ctx.fillRect((left + x) * root.unitW, y * root.unitH, root.unitW, root.unitH);
            left += g[0].length + 1;
        }
    }
    Accessible.role: Accessible.StaticText
    Accessible.name: text
}
