// From caelestia-dots/shell, modules/bar/components/workspaces (GPL-3.0).
pragma ComponentBehavior: Bound
import qs.services
import qs.modules.common
import qs.modules.common.models
import qs.modules.common.motion
import qs.modules.common.widgets
import QtQuick
import Quickshell
import Quickshell.Hyprland
import "."

// The desktops as a pill: a dot for an empty one, the round mark for one with windows, and the apps under it.
Rectangle {
    id: root
    required property HyprlandMonitor monitor
    property real maxHeight: 600
    readonly property int maxApps: Math.max(1, Math.min(4, Math.floor((root.maxHeight - root.count * 32) / 70)))
    // five desktops, or as many as are in use
    readonly property int count: {
        let last = Math.max(4, model.activeWorkspace - 1 - model.group * model.shownCount);
        model.occupied.forEach((has, i) => { if (has) last = Math.max(last, i); });
        return Math.min(model.shownCount, last + 1);
    }
    WorkspaceModel { id: model; monitor: root.monitor }

    implicitWidth: 40
    implicitHeight: column.implicitHeight + 8
    radius: width / 2
    color: Appearance.m3colors.m3surfaceContainer
    Behavior on implicitHeight { Anim {} }

    // the mark of the current desktop: its leading edge runs ahead of the other one
    Rectangle {
        id: mark
        readonly property Item target: { column.version; return cells.itemAt(model.activeWorkspace - 1 - model.group * model.shownCount); }
        property real start: 0
        property real end: 28
        readonly property real targetStart: target?.y ?? 0
        readonly property real targetEnd: targetStart + (target?.implicitHeight ?? 28)
        function run(): void {
            const up = targetStart < start, lead = Appearance.animation.motion.defaultSpatial;
            startAnim.stop(); endAnim.stop();
            startAnim.to = targetStart; endAnim.to = targetEnd;
            startAnim.baseDuration = up ? lead : lead * 1.5;
            endAnim.baseDuration = up ? lead * 1.5 : lead;
            startAnim.start(); endAnim.start();
        }
        onTargetStartChanged: Qt.callLater(run)
        onTargetEndChanged: Qt.callLater(run)
        Anim { id: startAnim; target: mark; property: "start" }
        Anim { id: endAnim; target: mark; property: "end" }
        anchors.horizontalCenter: parent.horizontalCenter
        visible: target !== null
        y: column.y + start
        width: 28
        height: Math.max(28, end - start)
        radius: 14
        color: Appearance.m3colors.m3primary
    }

    Column {
        id: column
        property int version: 0
        anchors.horizontalCenter: parent.horizontalCenter
        y: 4
        width: 32
        spacing: 4
        Repeater {
            id: cells
            model: root.count
            onItemAdded: column.version++
            onItemRemoved: column.version++
            Item {
                id: cell
                required property int index
                readonly property int ws: model.group * model.shownCount + cell.index + 1
                readonly property bool active: model.activeWorkspace === cell.ws
                readonly property var windows: HyprlandData.hyprlandClientsForWorkspace(cell.ws).filter(w => w.mapped !== false)
                readonly property bool occupied: cell.windows.length > 0
                readonly property color ink: cell.active ? Appearance.m3colors.m3onPrimary : cell.occupied ? Appearance.m3colors.m3onSurface : Appearance.m3colors.m3outlineVariant
                width: parent?.width ?? 0
                implicitHeight: 28 + (cell.occupied ? Math.min(cell.windows.length, root.maxApps) * 24 + 4 : 0)
                Behavior on implicitHeight { Anim {} }
                clip: true

                MouseArea {
                    id: mouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Hyprland.dispatch(`hl.dsp.focus({workspace = ${cell.ws}, on_current_monitor = true})`)
                    Accessible.role: Accessible.Button
                    Accessible.name: HyprlandData.deskName(cell.ws)
                    Accessible.onPressAction: clicked(null)
                }
                Rectangle { // hover
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 28; height: parent.height; radius: 14
                    color: Qt.alpha(Appearance.m3colors.m3onSurface, mouse.containsMouse && !cell.active ? 0.08 : 0)
                    Behavior on color { CAnim {} }
                }
                Rectangle { // empty
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 14 - height / 2
                    width: 8; height: 8; radius: 4
                    color: cell.ink
                    opacity: cell.active || cell.occupied ? 0 : 1
                    Behavior on opacity { Anim { type: Anim.DefaultEffects } }
                }
                StyledText { // in use
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 14 - height / 2
                    text: "󰮯"
                    font.family: Appearance.font.family.iconNerd
                    font.pixelSize: 16
                    color: cell.ink
                    opacity: cell.active || cell.occupied ? 1 : 0
                    Behavior on opacity { Anim { type: Anim.DefaultEffects } }
                    Behavior on color { CAnim {} }
                }
                Column {
                    y: 28
                    width: parent.width
                    Repeater {
                        model: ScriptModel { values: cell.windows.slice(0, root.maxApps).map(w => w.address) }
                        Item {
                            id: app
                            required property string modelData
                            readonly property var window: HyprlandData.windowByAddress[app.modelData] ?? null
                            width: 32; height: 24
                            AppSymbol {
                                anchors.centerIn: parent
                                appClass: app.window?.class || "?"
                                iconSize: 18
                                fill: appMouse.containsMouse ? 1 : 0
                                color: cell.active ? Appearance.m3colors.m3onPrimary : Appearance.m3colors.m3onSurfaceVariant
                                Behavior on color { CAnim {} }
                            }
                            MouseArea {
                                id: appMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Hyprland.dispatch(`function() hl.dispatch(hl.dsp.focus({ window = "address:${app.modelData}" })); hl.dispatch(hl.dsp.window.bring_to_top()) end`)
                                Accessible.role: Accessible.Button
                                Accessible.name: app.window?.title || app.window?.class || ""
                                Accessible.onPressAction: clicked(null)
                            }
                            PopupToolTip {
                                extraVisibleCondition: appMouse.containsMouse
                                anchorEdges: Edges.Right
                                text: app.window?.title || app.window?.class || ""
                            }
                        }
                    }
                }
            }
        }
    }
}
