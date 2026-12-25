import QtQuick
import QtQuick.Layouts
import QtQuick.Window
import qs.modules.common
import qs.modules.common.widgets

// NexusOS surface header (the Settings header): 48 px row, 22 px icon in colPrimary + title
// (title font, pixelSize.large, Medium) on the left, plain HeaderIconButtons on the right.
// Children go to the right-hand slot. `movesWindow` makes the header a drag handle for a floating window.
Item {
    id: root
    property string icon: ""
    property bool iconFill: true
    property string title: ""
    property string subtitle: ""
    property real leftPadding: Appearance.spacing.s
    property real rightPadding: Appearance.spacing.xxs
    property bool movesWindow: false
    default property alias actions: actionSlot.data
    property alias leading: leadingSlot.data
    property bool showLeading: true // false: no place kept for it
    signal doubleClicked()

    Layout.fillWidth: true
    implicitHeight: Appearance.sizes.headerHeight

    MouseArea { // drag to move (optional), double-click signal
        anchors.fill: parent
        property point pressPos
        property bool moving: false
        onPressed: mouse => {
            pressPos = Qt.point(mouse.x, mouse.y);
            moving = false;
        }
        onPositionChanged: mouse => {
            if (root.movesWindow && !moving && pressed && Math.abs(mouse.x - pressPos.x) + Math.abs(mouse.y - pressPos.y) > 4) {
                moving = true;
                root.Window.window?.startSystemMove();
            }
        }
        onDoubleClicked: root.doubleClicked()
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: root.leftPadding
        anchors.rightMargin: root.rightPadding
        spacing: Appearance.spacing.s

        RowLayout {
            id: leadingSlot
            spacing: Appearance.spacing.s
            visible: root.showLeading && children.length > 0
        }
        MaterialSymbol {
            visible: root.icon.length > 0
            text: root.icon
            iconSize: 22
            fill: root.iconFill ? 1 : 0
            color: Appearance.colors.colPrimary
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            StyledText {
                Layout.fillWidth: true
                text: root.title
                elide: Text.ElideRight
                font.family: Appearance.font.family.title
                font.pixelSize: Appearance.font.pixelSize.large
                font.weight: Font.Medium
                color: Appearance.colors.colOnLayer0
            }
            StyledText {
                Layout.fillWidth: true
                visible: root.subtitle.length > 0
                text: root.subtitle
                elide: Text.ElideRight
                font.pixelSize: Appearance.font.pixelSize.smallie
                color: Appearance.colors.colSubtext
            }
        }
        RowLayout {
            id: actionSlot
            spacing: Appearance.spacing.s
        }
    }
}
