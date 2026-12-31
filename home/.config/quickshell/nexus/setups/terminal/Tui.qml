pragma Singleton
// From iNiR by snowarch (https://github.com/snowarch/inir), GPL-3.0-only
// (families/ansi/style/Tui.qml): a grid of character cells everything sits on (cw by ch), and a terminal's colours.
import QtQuick
import qs.modules.common
import qs.modules.common.functions

QtObject {
    id: root
    readonly property string font: Appearance.font.family.monospace
    readonly property int size: Math.round(13 * Appearance.fontScale)
    readonly property FontMetrics metrics: FontMetrics { font.family: root.font; font.pixelSize: root.size }
    readonly property real advance: (metrics.height, metrics.advanceWidth("00000000000000000000")) / 20 || size * 0.6 // height: a function alone is not asked again when the font changes
    readonly property int cw: Math.max(5, Math.round(advance))
    readonly property real tracking: Math.floor((cw - advance) * 64 + 0.01) / 64
    readonly property int ch: Math.max(size + 2, Math.round(metrics.height * 1.1))
    function cols(w: real): int { return Math.max(0, Math.floor((w + 0.5) / cw)); }
    function rows(h: real): int { return Math.max(0, Math.floor((h + 0.5) / ch)); }
    function say(s: var): string { return String(s ?? "").toLowerCase(); }

    readonly property var m3: Appearance.m3colors
    readonly property bool dark: m3.darkmode
    readonly property color bg: dark ? ColorUtils.mix(Qt.alpha(m3.m3surfaceContainerLowest, 1), "#0b1416", 0.6) : Qt.alpha(m3.m3surfaceContainerLowest, 1)
    readonly property color fg: m3.m3onSurface
    function light(c: color): real { const f = v => v <= 0.04045 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4); return 0.2126 * f(c.r) + 0.7152 * f(c.g) + 0.0722 * f(c.b); }
    function contrast(a: color, b: color): real { const x = light(a), y = light(b); return (Math.max(x, y) + 0.05) / (Math.min(x, y) + 0.05); }
    function readable(c: color): color {
        let out = c;
        for (let i = 0; i < 8 && contrast(out, bg) < 4.5; i++) out = ColorUtils.mix(out, fg, 0.82);
        return out;
    }
    readonly property color accent: readable(m3.m3primary)
    readonly property color overAccent: bg
    readonly property color red: readable(m3.m3error)
    readonly property color green: readable("#7bd88f")
    readonly property color yellow: readable("#d9c36a")
    readonly property color blue: readable("#5fb3e8")
    readonly property color magenta: readable(m3.m3tertiary)
    readonly property color cyan: readable("#63cdd8")
    readonly property var hues: [red, green, yellow, blue, magenta, cyan]
    readonly property color soft: ColorUtils.mix(fg, bg, 0.82)
    readonly property color dim: readable(ColorUtils.mix(fg, bg, 0.6))
    readonly property color line: ColorUtils.mix(fg, bg, dark ? 0.34 : 0.4)
    readonly property color track: ColorUtils.mix(fg, bg, 0.24)
    readonly property color hover: Qt.alpha(fg, 0.1)
    readonly property color ground: Qt.alpha(bg, 0.92)
}
