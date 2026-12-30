// Values from impasto (github.com/andreumassanet/impasto), theme/Theme.qml. GPL-3.0.
pragma Singleton
import QtQuick
import qs.modules.common

QtObject {
    id: root

    readonly property bool dark: Appearance.m3colors.darkmode
    readonly property bool lively: !Appearance.reduceMotion

    // the wallpaper's hue, held at a depth that reads on a card, on paper and under white text
    readonly property color primary: Appearance.m3colors.m3primary
    readonly property bool grey: root.primary.hslSaturation < 0.06
    function hued(saturation: real, lightness: real): color {
        return Qt.hsla(Math.max(0, root.primary.hslHue), root.grey ? 0 : saturation, lightness, 1)
    }
    readonly property color accent: Appearance.readableInk(root.hued(0.55, 0.42), [root.accentText, root.stickerPaper]) // yellow and green are lighter than blue at the same depth
    readonly property color accentHover: Qt.darker(root.accent, 1.15)
    readonly property color accentLine: Appearance.readableInk(root.hued(0.62, 0.62), [root.island, root.surfaceHover]) // thin strokes and words on black
    readonly property color accentText: "#ffffff"

    readonly property color red: "#f38ba8"
    readonly property color green: "#a6e3a1"
    readonly property color yellow: "#f9e2af"
    readonly property color blue: "#89b4fa"

    // the island and its capsules: black in light mode too
    readonly property color island: "#000000"
    readonly property color surface: "#141414"
    readonly property color surfaceHover: "#1f1f1f"
    readonly property color border: "#262626"
    readonly property color text: "#ffffff"
    readonly property color textMuted: "#98989d"
    readonly property color indicator: "#ffffff"
    readonly property color indicatorDim: "#4d4d4d"
    readonly property color indicatorGood: "#32d74b"
    readonly property color indicatorWarn: "#ffd60a"
    readonly property color indicatorBad: "#ff453a"
    readonly property color indicatorTimer: "#64d2ff"

    readonly property color paperWash: "#c4ffffff"
    readonly property color paperInk: "#1c1c1e"
    readonly property color paperInkMuted: "#a61c1c1e"
    readonly property real paperRadius: 10

    readonly property color stickerPaper: "#fbf7ee"
    readonly property real stickerWash: 0.45
    readonly property real stickerDeep: 0.62
    readonly property real stickerEdge: 0.028
    readonly property real stickerLean: 5

    // what a widget is drawn with
    readonly property var ink: ({
        ground: root.dark ? "#000000" : "#fbfbfd",
        groundOpacity: root.dark ? 0.76 : 0.8,
        border: root.dark ? "#33ffffff" : "#1f000000",
        text: root.dark ? "#f2f2f5" : "#1c1c1e",
        muted: root.dark ? "#a1a1a8" : "#5c5c62",
        accent: root.dark ? Appearance.readableInk(Appearance.readableInk(root.hued(0.55, 0.5), [Qt.rgba(0, 0, 0, 1)], 4.5), [root.accentText]) : root.accent, // seen on black, and under white words
        accentText: root.accentText,
        raised: root.dark ? "#2a2a2c" : "#e4e4e8",
        dim: root.dark ? "#55555a" : "#c3c3c9",
        red: root.red, green: root.green, yellow: root.yellow, blue: root.blue,
        paper: root.stickerPaper
    })
    readonly property var stickerInk: Object.assign({}, root.ink, { accent: root.accent, muted: "#6a6a70" })

    readonly property var islandInk: ({
        text: root.text, muted: root.textMuted, accent: root.accent, accentText: root.accentText,
        raised: root.surface, border: root.border, dim: root.indicatorDim
    })

    readonly property string fontFamily: Appearance.font.family.main
    readonly property string fontMono: Appearance.font.family.iconNerd
    readonly property real textScale: Math.min(1.25, Appearance.fontScale) // Large text; the capsules and rows hold no more
    readonly property int fontSizeLabel: Math.round(11 * root.textScale)
    readonly property int fontSizeSmall: Math.round(12 * root.textScale)
    readonly property int fontSizeRegular: Math.round(13 * root.textScale)
    readonly property int fontSizeMedium: Math.round(14 * root.textScale)
    readonly property int fontSizeLarge: Math.round(16 * root.textScale)
    readonly property int fontSizeWidget: 28

    readonly property real radiusSmall: 8
    readonly property real radiusMedium: 12
    readonly property real radiusPill: 999
    readonly property real radiusNotch: 6
    readonly property real desktopRadius: 22
    readonly property real pictureCorner: 0.24

    readonly property int cardMark: 44
    readonly property int cardRow: 22

    readonly property int capsuleHeight: 30
    readonly property int barTop: 5 // above a capsule; the island takes it above and below
    readonly property int capsuleSpacing: 8

    readonly property int durationFast: Appearance.animation.motion.scaled(140)
    readonly property int durationMedium: Appearance.animation.motion.scaled(200)
    readonly property int durationMorph: Appearance.animation.motion.scaled(380)
    readonly property int easing: Easing.OutCubic
}
