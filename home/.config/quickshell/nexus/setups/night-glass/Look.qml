pragma Singleton
// From iNiR by snowarch (https://github.com/snowarch/inir), GPL-3.0-only
// (families/nihil/style/NihilStyle.qml): neutral smoked glass, white text, and white for what is active.
import QtQuick
import qs.modules.common

QtObject {
    readonly property bool dark: Appearance.m3colors.darkmode
    readonly property color ground: dark ? "#0f1013" : "#f1f2f5"
    readonly property color ink: dark ? "#f5f6f8" : "#121317"
    readonly property color second: Qt.alpha(ink, dark ? 0.7 : 0.72)
    readonly property color third: Qt.alpha(ink, dark ? 0.5 : 0.58)
    readonly property color fill: Qt.alpha(ink, dark ? 0.06 : 0.05)
    readonly property color fillHover: Qt.alpha(ink, dark ? 0.11 : 0.09)
    readonly property color fillDown: Qt.alpha(ink, 0.16)
    readonly property color line: Qt.alpha(ink, 0.1)
    readonly property color accent: ink
    readonly property color overAccent: ground
    readonly property color danger: dark ? "#ff7b72" : "#c62f2f"
    readonly property color tint: Qt.alpha(ground, dark ? 0.62 : 0.74)
    readonly property int panel: 26
    readonly property int card: 18
    readonly property int small: 12
    readonly property string font: Appearance.font.family.main
    readonly property string numbers: Appearance.font.family.numbers
    readonly property real k: Appearance.fontScale
    function px(v: real): int { return Math.round(v * k); }
    function cap(s: string): string { return s.charAt(0).toUpperCase() + s.slice(1); }
}
