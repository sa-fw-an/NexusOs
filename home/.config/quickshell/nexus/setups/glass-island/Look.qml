// From iNiR by snowarch (https://github.com/snowarch/inir), GPL-3.0-only
// (families/iris/style). Colours and type come from the shell's theme.
import QtQuick
import qs.modules.common
import qs.modules.common.functions

QtObject {
    readonly property bool dark: Appearance.m3colors.darkmode
    readonly property color ground: Qt.alpha(Appearance.m3colors.m3surfaceContainerLowest, 1) // the glass style makes it see-through
    readonly property color surface: dark ? ColorUtils.mix(ColorUtils.mix(ground, "#000000", 0.86), accent, 0.95) : ground
    readonly property color ink: Appearance.m3colors.m3onSurface
    readonly property var grounds: [surface, ColorUtils.mix(ink, surface, 0.12)] // a card, and a field on it
    readonly property color second: Appearance.readableInk(ColorUtils.mix(ink, surface, 0.74), grounds)
    readonly property color third: Appearance.readableInk(ColorUtils.mix(ink, surface, dark ? 0.55 : 0.62), grounds)
    readonly property color quiet: Qt.alpha(ink, 0.07)
    readonly property color fill: Qt.alpha(ink, 0.12)
    readonly property color fillHover: Qt.alpha(ink, 0.18)
    readonly property color fillDown: Qt.alpha(ink, 0.26)
    readonly property color hairline: Qt.alpha(ink, 0.12)
    readonly property color accent: Appearance.m3colors.m3primary
    readonly property color overAccent: Appearance.m3colors.m3onPrimary
    readonly property color warm: Appearance.readableInk(dark ? "#f5a524" : "#a85f00", grounds) // the sun, whatever the wallpaper
    readonly property color danger: Appearance.m3colors.m3error
    readonly property string font: Appearance.font.family.main
    readonly property string numbers: Appearance.font.family.numbers
    readonly property int radius: Appearance.rounding.normal
    readonly property real k: Math.min(1.25, Appearance.fontScale) // as Appearance.cardPx: the cards and pages keep their size
    function px(v: real): int { return Math.round(v * k); }
    function cap(s: string): string { return s.charAt(0).toUpperCase() + s.slice(1); }
}
