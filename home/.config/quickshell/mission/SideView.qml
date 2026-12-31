pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.wall

// another screen while Mission Control is open (not the one you're on): its current desktop spread
// out the same way, live enough (one capture per open), click a window to go to it, and a drop target
Item {
    id: sv
    required property var mission
    property WallHold wall: null
    property var m: null
    property string screenName: ""
    readonly property real pc: Math.min(1, Math.max(0, sv.mission.p))
    readonly property int wsId: m?.activeWorkspace?.id ?? -1
    readonly property var wins: m ? sv.mission.allClients.filter(c => c.monitor === sv.m.id && c.workspace.id === sv.wsId)
                                           .sort((a, b) => b.focusHistoryID - a.focusHistoryID) : []
    readonly property var gridMap: sv.mission.computeGrid(wins, false, m, true)
    readonly property bool hot: sv.mission.dropScreen === screenName || sv.mission.pulseScreen === screenName
    opacity: !sv.mission.ready ? 0 : sv.mission.warmed ? sv.mission.fadeOpacity : 0.004
    Backdrop { mission: sv.mission; anchors.fill: parent; wall: sv.wall; m: sv.m; ws: sv.wsId; pc: sv.pc }
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: sv.mission.close()
    }
    // header: which screen this is (and the drop hint while a window is dragged)
    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        y: 40 - 18 * (1 - sv.pc)
        opacity: sv.pc
        width: svLabel.implicitWidth + 28; height: 36
        radius: 12
        color: sv.hot ? sv.mission.colPrimaryContainer : Qt.rgba(sv.mission.colSurfaceHigh.r, sv.mission.colSurfaceHigh.g, sv.mission.colSurfaceHigh.b, 0.88)
        Behavior on color { CAnim { baseDuration: 160 } }
        Row {
            id: svLabel
            anchors.centerIn: parent
            spacing: 8
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: sv.hot ? "move_down" : "desktop_windows"
                font.family: Tokens.font.icon; font.pixelSize: 18
                color: sv.hot ? sv.mission.colOnPrimaryContainer : sv.mission.colOnSurface
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: sv.mission.dragAddr !== "" ? "Move to " + sv.mission.screenLabel(sv.m) : sv.mission.screenLabel(sv.m)
                textFormat: Text.PlainText
                font.family: Tokens.font.main; font.pixelSize: Tokens.pixelSize.smallie; font.weight: Font.Medium
                color: sv.hot ? sv.mission.colOnPrimaryContainer : sv.mission.colOnSurface
            }
        }
    }
    Repeater {
        model: ScriptModel { values: sv.wins.map(c => c.address) }
        delegate: SideCard { mission: sv.mission; gridMap: sv.gridMap; m: sv.m }
    }
    // ready from the start of the drag, so that its picture is there when it comes over the edge
    Loader {
        active: sv.visible && !!sv.mission.hand
        sourceComponent: HandCard { mission: sv.mission; hand: sv.mission.hand; m: sv.m }
    }
    // drop highlight around the whole screen
    Rectangle {
        anchors.fill: parent; anchors.margins: 10
        radius: 16
        color: "transparent"
        border.width: 3
        border.color: sv.mission.colPrimary
        opacity: sv.hot ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { Anim { type: Anim.DefaultEffects } }
    }
}
