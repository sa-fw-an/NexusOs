import QtQuick
import qs.modules.ii.background.widgets.kit

// History graph: line on a light flat fill (flat) or dot columns (ink). Repaints only when its data changes.
Canvas {
    id: cv
    required property Look look
    property var values: []
    property var values2: []             // optional second line
    property real fixedMax: 1            // 0 = scale to the data, never below `floor`
    property real floor: 1
    property int slots: 60
    property color tint: look.accent
    property color tint2: look.accent2
    onValuesChanged: requestPaint()
    onTintChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
    onPaint: {
        const ctx = getContext("2d");
        ctx.reset();
        const a = Array.from(values).slice(-slots), b = Array.from(values2).slice(-slots);
        const w = width, h = height, n = a.length;
        ctx.fillStyle = look.track;
        ctx.fillRect(0, h - 1, w, 1);
        if (n < 2) return;
        let max = fixedMax;
        if (max <= 0) {
            max = floor;
            for (let i = 0; i < n; i++) max = Math.max(max, a[i], b[i] ?? 0);
            max *= 1.1;
        }
        const step = w / (slots - 1), x0 = w - (n - 1) * step; // newest at the right edge
        const yOf = v => h - 1.5 - Math.min(1, v / max) * (h - 4);
        if (look.ink) {
            ctx.fillStyle = tint;
            for (let i = 0; i < n; i++) {
                const x = Math.round(x0 + i * step), top = yOf(a[i]);
                for (let y = h - 4; y >= top; y -= 4) ctx.fillRect(x - 1, y, 2, 2);
            }
        } else {
            ctx.beginPath();
            ctx.moveTo(x0, h);
            for (let i = 0; i < n; i++) ctx.lineTo(x0 + i * step, yOf(a[i]));
            ctx.lineTo(w, h);
            ctx.closePath();
            ctx.fillStyle = Qt.alpha(tint, 0.16);
            ctx.fill();
        }
        ctx.lineJoin = "round";
        const line = (s, c, lw) => {
            ctx.beginPath();
            for (let i = 0; i < s.length; i++) i === 0 ? ctx.moveTo(x0, yOf(s[0])) : ctx.lineTo(x0 + i * step, yOf(s[i]));
            ctx.strokeStyle = c; ctx.lineWidth = lw; ctx.stroke();
        };
        if (b.length > 1) line(b, tint2, 1.5);
        if (!look.ink) line(a, tint, 2);
    }
}
