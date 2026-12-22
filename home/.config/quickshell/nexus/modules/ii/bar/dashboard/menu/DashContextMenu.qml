import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.widgets.states
import qs.modules.common.motion
import QtQuick
import QtQuick.Layouts

// a small right-click menu for Dashboard items (GNOME Files bookmarks / macOS Reminders: right-click
// gives Edit, Move, Delete). Put one in a tab filling it; open(entries, x, y) in its coordinates.
// entry: { icon, label, act: () => {}, danger: bool }. Esc, a click outside or a choice closes it.
Item {
    id: root
    anchors.fill: parent
    z: 100
    visible: menu.opacity > 0
    property var entries: []
    property bool shown: false
    function open(entries, x, y) {
        root.entries = entries;
        menu.x = Math.max(4, Math.min(root.width - menu.width - 4, x));
        menu.y = Math.max(4, Math.min(root.height - menu.implicitHeight - 4, y));
        root.shown = true;
        menu.forceActiveFocus();
    }
    function close() { root.shown = false; }

    MouseArea { // click outside closes
        anchors.fill: parent
        enabled: root.shown
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onPressed: root.close()
    }
    Rectangle {
        id: menu
        width: 200
        implicitHeight: col.implicitHeight + 8
        height: implicitHeight
        radius: Appearance.rounding.small
        color: Appearance.m3colors.m3surfaceContainerHigh
        border.width: 1
        border.color: Appearance.colors.colCardBorder
        opacity: root.shown ? 1 : 0
        scale: root.shown ? 1 : 0.96
        transformOrigin: Item.TopLeft
        Behavior on opacity { Anim { type: Anim.FastEffects } }
        Behavior on scale { Anim { type: Anim.FastSpatial } }
        Keys.onEscapePressed: root.close()
        ColumnLayout {
            id: col
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 4
            spacing: 0
            Repeater {
                model: root.entries
                Item {
                    id: entry
                    required property var modelData
                    Layout.fillWidth: true
                    implicitHeight: 34
                    HoverLayer { hovered: eMouse.containsMouse; pressed: eMouse.pressed; radius: Appearance.rounding.verysmall }
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: Appearance.spacing.s
                        MaterialSymbol {
                            text: entry.modelData.icon ?? ""
                            iconSize: 18
                            color: entry.modelData.danger ? Appearance.m3colors.m3error : Appearance.colors.colOnSurfaceVariant
                        }
                        StyledText {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: entry.modelData.label
                            color: entry.modelData.danger ? Appearance.m3colors.m3error : Appearance.colors.colOnSurface
                            font.pixelSize: Appearance.font.pixelSize.smallie
                        }
                    }
                    MouseArea {
                        id: eMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { root.close(); entry.modelData.act(); }
                    }
                }
            }
        }
    }
}
