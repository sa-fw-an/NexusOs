import QtQuick
import qs.services
import qs.modules.common
import qs.modules.common.motion
import qs.modules.common.widgets

// One setup in the switcher: its picture and name, a ring when it is selected and a tick when it is in use
Item {
    id: root
    required property var setup
    property bool selected: false
    readonly property bool inUse: Setups.current === root.setup.id
    signal pointed(at: point) // in the window
    signal picked()

    Accessible.role: Accessible.RadioButton
    Accessible.name: root.setup.name
    Accessible.checked: root.inUse
    Accessible.focused: root.selected
    Accessible.onPressAction: root.picked()

    Item {
        id: frame
        width: parent.width
        height: Math.round(width * 9 / 16)
        scale: area.pressed ? 0.98 : 1
        Behavior on scale {
            Anim { type: Anim.FastSpatial }
        }
        SetupPicture {
            anchors.fill: parent
            setup: root.setup
            pixels: 960
            radius: Appearance.rounding.normal
        }
        Rectangle {
            anchors.fill: parent
            radius: Appearance.rounding.normal
            color: "transparent"
            border.width: 1
            border.color: Qt.alpha(Appearance.colors.colOnLayer0, 0.16)
        }
        Rectangle { // the ring grows out of the picture's edge
            anchors.fill: parent
            anchors.margins: root.selected ? -6 : 0
            radius: Appearance.rounding.normal > 0 ? Appearance.rounding.normal - anchors.margins : 0
            color: "transparent"
            border.width: 3
            border.color: Appearance.colors.colFocus
            opacity: root.selected ? 1 : 0
            Behavior on anchors.margins {
                Anim { type: Anim.FastSpatial }
            }
            Behavior on opacity {
                Anim { type: Anim.FastEffects }
            }
        }
    }
    Row {
        id: line
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: Appearance.spacing.xs
        MaterialSymbol {
            id: tick
            anchors.verticalCenter: parent.verticalCenter
            visible: root.inUse
            text: "check_circle"
            fill: 1
            iconSize: 20
            color: Appearance.colors.colFocus
        }
        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, root.width - (tick.visible ? tick.width + line.spacing : 0))
            text: root.setup.name
            textFormat: Text.PlainText
            elide: Text.ElideRight
            font.pixelSize: Appearance.font.pixelSize.large
            font.weight: root.selected ? Font.DemiBold : Font.Normal
            color: Appearance.colors.colOnLayer0
        }
    }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onPositionChanged: event => root.pointed(area.mapToItem(null, event.x, event.y))
        onClicked: root.picked()
    }
}
