import QtQuick
import qs.modules.common
import qs.modules.common.widgets

// One key cap (the Cheatsheet look): a small rounded pill with the key name. Shared by the Cheatsheet and every
// keyboard hint (session screen, ...) so hints never fall back to bare glyph arrows.
Rectangle {
    id: cap
    property string key: ""
    height: 24
    width: Math.max(24, capText.implicitWidth + 14)
    radius: Appearance.rounding.verysmall
    color: Appearance.m3colors.m3surfaceContainerHighest
    border.width: 1
    border.color: Appearance.colors.colOutlineVariant
    StyledText {
        id: capText
        anchors.centerIn: parent
        text: cap.key
        font.pixelSize: Appearance.font.pixelSize.smaller
        font.weight: Font.Medium
        color: Appearance.colors.colOnLayer2
    }
}
