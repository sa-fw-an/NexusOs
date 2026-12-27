// From iNiR by snowarch (https://github.com/snowarch/inir), GPL-3.0-only
// (families/ansi/style/TGraph.qml): the last readings in braille dots, newest at the right.
import QtQuick

Canvas {
    id: root
    property var values: []
    readonly property var look: [Tui.green, Tui.yellow, Tui.red, Tui.track, Tui.cw, Tui.ch, width, height, visible]
    onLookChanged: requestPaint()
    onValuesChanged: if (visible) requestPaint()
    onPaint: {
        const ctx = getContext("2d");
        ctx.reset();
        const count = Tui.cols(width) * 2, levels = Tui.rows(height) * 4;
        if (count < 1 || levels < 1) return;
        const wide = Tui.cw / 2, tall = Tui.ch / 4, dot = Math.max(1, Math.floor(Math.min(wide, tall) * 0.62));
        const list = root.values ?? [], from = list.length - count;
        for (let i = 0; i < count; i++) {
            const v = Number(list[from + i]), n = isNaN(v) ? 0 : Math.round(Math.max(0, Math.min(1, v)) * levels), x = Math.round(i * wide + (wide - dot) / 2);
            if (n === 0) { ctx.fillStyle = Tui.track; ctx.fillRect(x, height - tall * 0.75, 1, 1); }
            for (let l = 0; l < n; l++) {
                const share = l / Math.max(1, levels - 1);
                ctx.fillStyle = share > 0.8 ? Tui.red : share > 0.5 ? Tui.yellow : Tui.green;
                ctx.fillRect(x, Math.round(height - (l + 1) * tall + (tall - dot) / 2), dot, dot);
            }
        }
    }
}
