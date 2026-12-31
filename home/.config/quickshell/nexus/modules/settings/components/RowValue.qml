import QtQuick
import qs.modules.common
import qs.modules.common.widgets

// What is set, at the right of a row that opens a list.
StyledText {
    width: Math.min(implicitWidth, 260)
    elide: Text.ElideRight
    font.pixelSize: Appearance.font.pixelSize.small
    color: Appearance.colors.colSubtext
}
