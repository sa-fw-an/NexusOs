// From caelestia-dots/shell, modules/session/Content.qml (GPL-3.0).
pragma ComponentBehavior: Bound
import qs
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.motion
import qs.modules.common.widgets
import qs.modules.common.widgets.states
import QtQuick
import Quickshell
import "."

// The power buttons from the right edge. Leaving asks first, in the shared session screen.
Panel {
    id: root
    signal done()
    implicitWidth: 100
    implicitHeight: column.implicitHeight + 30
    width: implicitWidth * (1 - offset)
    height: implicitHeight
    clip: true
    onOpenChanged: if (root.open) buttons.itemAt(0)?.forceActiveFocus()

    function run(id: string): void {
        root.done();
        if (["logout", "shutdown", "restart"].includes(id)) { GlobalStates.sessionArm = id; GlobalStates.sessionOpen = true; }
        else Session.powerAction(id);
    }
    Column {
        id: column
        x: 15
        y: 15
        spacing: 20
        Repeater {
            id: buttons
            model: [
                { id: "lock", icon: "lock", name: Translation.tr("Lock") },
                { id: "logout", icon: "logout", name: Translation.tr("Log out") },
                { id: "shutdown", icon: "power_settings_new", name: Translation.tr("Shut down") },
                { id: "sleep", icon: "downloading", name: Translation.tr("Sleep") },
                { id: "restart", icon: "cached", name: Translation.tr("Restart") },
            ]
            Rectangle {
                id: button
                required property var modelData
                required property int index
                width: 80; height: 80
                radius: mouse.pressed ? 12 : activeFocus ? 28 : 20
                color: activeFocus ? Appearance.m3colors.m3secondaryContainer : Appearance.m3colors.m3surfaceContainer
                Behavior on radius { Anim { type: Anim.FastSpatial } }
                Behavior on color { CAnim {} }
                HoverLayer { hovered: mouse.containsMouse; pressed: mouse.pressed }
                MaterialSymbol {
                    anchors.centerIn: parent
                    text: button.modelData.icon
                    iconSize: 34
                    color: button.activeFocus ? Appearance.m3colors.m3onSecondaryContainer : Appearance.m3colors.m3onSurface
                }
                MouseArea { id: mouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.run(button.modelData.id) }
                PopupToolTip { extraVisibleCondition: mouse.containsMouse; anchorEdges: Edges.Left; text: button.modelData.name }
                activeFocusOnTab: true
                Accessible.role: Accessible.Button
                Accessible.name: button.modelData.name
                Accessible.onPressAction: root.run(button.modelData.id)
                Keys.onPressed: event => {
                    const n = buttons.count;
                    if (event.key === Qt.Key_Escape) root.done();
                    else if (event.key === Qt.Key_Down) buttons.itemAt((button.index + 1) % n).forceActiveFocus();
                    else if (event.key === Qt.Key_Up) buttons.itemAt((button.index + n - 1) % n).forceActiveFocus();
                    else if ([Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(event.key)) root.run(button.modelData.id);
                    else return;
                    event.accepted = true;
                }
            }
        }
    }
}
