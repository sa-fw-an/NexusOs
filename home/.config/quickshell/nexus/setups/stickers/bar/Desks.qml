// From impasto (github.com/andreumassanet/impasto), bar/widgets/WorkspacesWidget.qml. GPL-3.0.
import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.services
import qs.modules.common.models
import qs.modules.common.widgets
import "../theme"

Capsule {
    id: root

    required property var screen

    readonly property int dotSize: 6
    readonly property int activeWidth: 22

    pad: 8

    function go(where: string): void { Hyprland.dispatch(`hl.dsp.focus({workspace = ${where}, on_current_monitor = true})`) }

    WorkspaceModel {
        id: model
        monitor: Hyprland.monitorFor(root.screen)
    }

    Repeater {
        model: model.shownCount

        Item {
            id: slot

            required property int index

            readonly property int workspace: model.getWorkspaceIdAt(slot.index)
            readonly property bool focused: model.activeWorkspace === slot.workspace
            readonly property bool occupied: model.occupied[slot.index] ?? false
            // the first five always, the rest while they hold something
            readonly property bool shown: slot.index < 5 || slot.focused || slot.occupied

            width: slot.shown ? (slot.focused ? root.activeWidth : root.dotSize) + 8 : 0
            height: root.height
            opacity: slot.shown ? 1 : 0
            visible: opacity > 0

            Accessible.role: Accessible.PageTab
            Accessible.name: HyprlandData.shortDeskName(slot.workspace)
            Accessible.onPressAction: root.go(slot.workspace)

            Behavior on width { NumberAnimation { duration: Theme.durationMedium; easing.type: Theme.easing } }
            Behavior on opacity { NumberAnimation { duration: Theme.durationFast } }

            Rectangle {
                anchors.centerIn: parent
                width: Math.max(0, slot.width - 8)
                height: root.dotSize
                radius: height / 2
                color: slot.focused || mouse.containsMouse || slot.occupied ? Theme.accentLine : Theme.indicatorDim
                opacity: slot.focused || mouse.containsMouse ? 1 : slot.occupied ? 0.55 : 1

                Behavior on color { ColorAnimation { duration: Theme.durationFast } }
                Behavior on opacity { NumberAnimation { duration: Theme.durationFast } }
            }

            MouseArea {
                id: mouse
                property real travel: 0
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.go(slot.workspace)
                onWheel: event => {
                    travel += event.angleDelta.y
                    const steps = Math.trunc(travel / 120)
                    travel -= steps * 120
                    if (steps !== 0) Hyprland.dispatch(`function() NXG.step(${steps > 0 ? -1 : 1}) end`)
                }
            }

            PopupToolTip {
                extraVisibleCondition: mouse.containsMouse
                anchorEdges: Edges.Bottom
                text: HyprlandData.shortDeskName(slot.workspace)
            }
        }
    }
}
