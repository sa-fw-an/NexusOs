pragma ComponentBehavior: Bound
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.widgets.states
import QtQuick
import Quickshell
import Quickshell.Services.SystemTray
import Quickshell.Widgets

// The tray apps that have no place in the bar: a click as the app wants it, the arrow or a right click for the menu.
Column {
    id: root
    property int skip: 7 // so many have a place in the bar
    signal done()
    signal menuWanted(SystemTrayItem item)
    width: Appearance.room(240)
    spacing: 2
    Repeater {
        model: ScriptModel { values: TrayService.pinnedItems.concat(TrayService.unpinnedItems).slice(root.skip) }
        Item {
            id: row
            required property SystemTrayItem modelData
            readonly property string name: row.modelData.title || row.modelData.tooltipTitle || row.modelData.id
            function press(): void {
                if (row.modelData.onlyMenu) { root.menuWanted(row.modelData); return; }
                row.modelData.activate();
                root.done();
            }
            width: root.width
            height: Appearance.room(36)
            HoverLayer { radius: 10; hovered: mouse.containsMouse; pressed: mouse.pressed }
            IconImage { id: icon; x: 8; anchors.verticalCenter: parent.verticalCenter; implicitSize: 20; source: row.modelData.icon; mipmap: true }
            StyledText {
                anchors { left: icon.right; leftMargin: 12; right: arrow.left; rightMargin: 4; verticalCenter: parent.verticalCenter }
                text: row.name
                textFormat: Text.PlainText
                elide: Text.ElideRight
                font.pixelSize: Appearance.px(14)
                color: Appearance.m3colors.m3onSurface
            }
            MouseArea {
                id: mouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                onClicked: event => {
                    if (event.button === Qt.RightButton) { if (row.modelData.hasMenu) root.menuWanted(row.modelData); }
                    else if (event.button === Qt.MiddleButton) row.modelData.secondaryActivate();
                    else row.press();
                }
                Accessible.role: Accessible.Button
                Accessible.name: row.name
                Accessible.onPressAction: row.press()
            }
            Item {
                id: arrow
                anchors.right: parent.right
                visible: row.modelData.hasMenu
                width: visible ? height : 0
                height: parent.height
                HoverLayer { radius: 10; hovered: arrowMouse.containsMouse; pressed: arrowMouse.pressed }
                MaterialSymbol { anchors.centerIn: parent; text: Translation.rightToLeft ? "chevron_left" : "chevron_right"; iconSize: 20; color: Appearance.m3colors.m3onSurfaceVariant }
                MouseArea {
                    id: arrowMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.menuWanted(row.modelData)
                    Accessible.role: Accessible.Button
                    Accessible.name: Translation.tr("Menu")
                }
            }
        }
    }
}
