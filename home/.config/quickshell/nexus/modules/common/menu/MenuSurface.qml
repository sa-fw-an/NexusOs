import QtQuick
import qs.modules.common
import qs.modules.common.widgets

// The box of every shell menu (desktop, widgets, tray, Dock): flat panel colour, card radius, 1 px border, soft shadow.
// Size it (or let it take implicitWidth / implicitHeight) and put a MenuColumn or MenuList inside.
Item {
    id: root
    default property alias content: box.data
    readonly property real padding: Appearance.spacing.xs
    property alias box: box

    StyledRectangularShadow { target: box }
    Rectangle {
        id: box
        anchors.fill: parent
        radius: Appearance.rounding.small
        color: Appearance.colors.colLayer0
        border.width: 1
        border.color: Appearance.colors.colCardBorder
    }
}
