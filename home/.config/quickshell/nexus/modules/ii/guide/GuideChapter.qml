import QtQuick
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.widgets.states

// A chapter in the list at the left; narrow, only its sign.
Item {
    id: root
    required property var modelData
    required property int index
    property bool current: false
    property bool focused: false // the keyboard is here
    property bool narrow: false
    signal chosen()
    implicitHeight: Math.max(Appearance.sizes.controlHeight, label.visible ? label.implicitHeight + Appearance.spacing.s : 0)
    Accessible.role: Accessible.ListItem
    Accessible.name: root.modelData.title
    Accessible.selected: root.current
    Accessible.onPressAction: root.chosen()

    Rectangle {
        anchors.fill: parent
        radius: Appearance.rounding.verysmall
        color: root.current ? Appearance.colors.colCurrent : "transparent"
        HoverLayer { hovered: mouse.containsMouse; pressed: mouse.containsPress }
        Rectangle {
            anchors.fill: parent
            visible: root.focused
            radius: parent.radius
            color: "transparent"
            border.width: 2
            border.color: Appearance.colors.colFocus
        }
    }
    MaterialSymbol {
        id: sign
        x: root.narrow ? (parent.width - width) / 2 : Appearance.spacing.m
        anchors.verticalCenter: parent.verticalCenter
        text: root.modelData.icon
        iconSize: 20
        fill: root.current ? 1 : 0
        color: root.current ? Appearance.colors.colCurrentIcon : Appearance.colors.colSubtext
    }
    StyledText {
        id: label
        visible: !root.narrow
        anchors.verticalCenter: parent.verticalCenter
        x: sign.x + 20 + Appearance.spacing.m
        width: parent.width - x - Appearance.spacing.s
        text: root.modelData.title
        wrapMode: Text.Wrap
        maximumLineCount: 2
        elide: Text.ElideRight
        font.pixelSize: Appearance.font.pixelSize.smallie
        color: root.current ? Appearance.colors.colOnCurrent : Appearance.colors.colOnLayer1
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.chosen()
    }
    StyledToolTip {
        text: root.modelData.title
        extraVisibleCondition: root.narrow && mouse.containsMouse
    }
}
