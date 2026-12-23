import QtQuick
import qs.modules.common
import qs.modules.common.widgets

// A short line on a small flat card.
Rectangle {
    property alias text: label.text
    width: label.implicitWidth + 24
    height: label.implicitHeight + 14
    radius: Appearance.rounding.verysmall
    color: Appearance.colors.colLayer0
    border.width: 1
    border.color: Appearance.colors.colCardBorder
    StyledText { id: label; anchors.centerIn: parent; color: Appearance.colors.colOnLayer0; font.pixelSize: Appearance.font.pixelSize.smallie }
}
