import QtQuick
import qs.modules.common
import qs.modules.common.functions
import qs.modules.ii.background.widgets.kit

// The tokens one tile hands to its parts. "flat" = the Settings card; "ink" = paper and ink, square, mono.
// A widget is written once; only these values (and the frame in Tile.qml) change with the style.
QtObject {
    property bool ink: false
    readonly property color surface: ink ? Kit.paper : Kit.colourful ? Kit.card : Kit.c.colCard
    readonly property color line: ink ? Kit.ink : Kit.c.colCardBorder
    readonly property color fg: ink ? Kit.ink : Kit.text
    readonly property color sub: ink ? ColorUtils.mix(Kit.ink, Kit.paper, 0.72) : Kit.subtext
    readonly property color accent: ink ? Kit.ink : Kit.c.colPrimary
    readonly property color accent2: ink ? ColorUtils.mix(Kit.ink, Kit.paper, 0.6) : sub
    readonly property color accentText: ink ? Kit.paper : Kit.c.colOnPrimary
    readonly property color bad: Kit.c.colError
    readonly property color track: Qt.alpha(fg, ink ? 0.16 : 0.12)
    readonly property color hover: Qt.alpha(fg, 0.10)
    readonly property int radius: ink ? 0 : Appearance.rounding.card
    readonly property int inner: ink ? 0 : Appearance.rounding.verysmall
    readonly property string font: ink ? Kit.fontMono : Kit.fontUi
    readonly property string num: ink ? Kit.fontMono : Kit.fontNum
    // one type scale: caption, body, value, display, hero
    readonly property int caption: Appearance.font.pixelSize.smaller
    readonly property int body: Appearance.font.pixelSize.smallie
    readonly property int value: Appearance.font.pixelSize.huge
    readonly property int display: ink ? 40 : 44
    function level(name) { return name === "bad" ? bad : name === "warn" ? accent2 : fg; }
}
