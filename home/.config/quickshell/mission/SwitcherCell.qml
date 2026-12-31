pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.themeicons

// one window in the ALT+Tab panel
Item {
    id: cell
    required property var mission
    required property string modelData
    readonly property var cl: cell.mission.byAddr[modelData] ?? null
    readonly property var g: cell.mission.switchGrid.cells[modelData] ?? null
    readonly property bool selected: cell.mission.selAddr === modelData
    readonly property bool hasBar: !!cl && cell.mission.hasBarFor(cl)
    readonly property bool isMin: cl?.workspace?.name === "special:minimized"
    readonly property string where: isMin ? "Minimised" : cl && cl.workspace.id !== cell.mission.activeWs ? cell.mission.deskName(cl.workspace.id) : ""
    visible: !!g && !!cl
    x: g?.x ?? 0; y: g?.y ?? 0; width: g?.w ?? 0; height: g?.h ?? 0
    Accessible.role: Accessible.ListItem
    Accessible.name: cl ? cell.mission.a11yWindow(cl) : ""
    Accessible.selectable: true
    Accessible.selected: selected
    Accessible.onPressAction: cell.mission.switchTake(modelData)
    Rectangle {
        anchors.fill: parent
        radius: 8
        color: cell.selected ? cell.mission.colPrimaryContainer : "transparent"
        border.width: cell.selected ? 2 : 0
        border.color: cell.mission.colPrimary
    }
    IconImage {
        id: appIcon
        x: 10; y: 8
        implicitSize: 20
        source: ThemeIcons.path(DesktopEntries.heuristicLookup(cell.cl?.class ?? "")?.icon || "application-x-executable")
    }
    Text {
        anchors.left: appIcon.right; anchors.leftMargin: 8
        anchors.right: parent.right; anchors.rightMargin: 10
        anchors.verticalCenter: appIcon.verticalCenter
        elide: Text.ElideRight
        text: (cell.cl?.title || cell.mission.appNameFor(cell.cl)).replace(/\s+/g, " ")
        textFormat: Text.PlainText
        color: cell.selected ? cell.mission.colOnPrimaryContainer : cell.mission.colOnSurface
        font.family: Tokens.font.main; font.pixelSize: Tokens.pixelSize.smaller; font.weight: Font.Medium
    }
    ClippingRectangle {
        id: pic
        x: 10; y: 34
        width: parent.width - 20; height: cell.mission.switchGrid.th
        radius: 6
        color: cell.mission.colBar
        // the window at its own size, scaled into the cell (title bar drawn as in Mission)
        Item {
            id: real
            readonly property real rw: cell.cl?.size[0] ?? 1
            readonly property real rh: (cell.cl?.size[1] ?? 1) + (cell.hasBar ? cell.mission.barH : 0)
            width: rw; height: rh
            anchors.centerIn: parent
            scale: Math.min(pic.width / rw, pic.height / rh)
            FakeBar { mission: cell.mission; visible: cell.hasBar; width: parent.width; title: cell.cl?.title ?? ""; big: (cell.cl?.fullscreen & 1) === 1 }
            WindowShot {
                id: shot
                y: cell.hasBar ? cell.mission.barH : 0
                width: real.rw; height: cell.cl?.size[1] ?? 1
                follow: cell.selected && cell.mission.switchShown
                window: cell.mission.toplevelFor(cell.modelData)
            }
        }
        IconImage {
            anchors.centerIn: parent
            implicitSize: Math.min(parent.width, parent.height) * 0.4
            visible: !shot.hasContent
            source: appIcon.source
        }
        Rectangle {
            visible: cell.where !== ""
            anchors.left: parent.left; anchors.bottom: parent.bottom; anchors.margins: 6
            width: Math.min(whereText.implicitWidth + 14, parent.width - 12); height: 22; radius: 4
            color: cell.mission.colSurfaceHigh
            Text {
                id: whereText
                anchors.centerIn: parent
                width: Math.min(implicitWidth, parent.width - 14)
                elide: Text.ElideRight
                text: cell.where
                textFormat: Text.PlainText
                color: cell.mission.colOnSurface
                font.family: Tokens.font.main; font.pixelSize: Tokens.pixelSize.smallest
            }
        }
    }
    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
        onPositionChanged: ev => {
            // real pointer motion only (a panel opening under a still pointer does not choose)
            const q = mapToItem(null, ev.x, ev.y);
            if (cell.mission.lastPtr && (Math.abs(q.x - cell.mission.lastPtr.x) > 2 || Math.abs(q.y - cell.mission.lastPtr.y) > 2) && cell.mission.selAddr !== cell.modelData) cell.mission.switchPick(cell.modelData);
            cell.mission.lastPtr = q;
        }
        onClicked: ev => {
            if (ev.button === Qt.MiddleButton) { cell.mission.closeNow(cell.modelData); return; }
            cell.mission.switchTake(cell.modelData);
        }
    }
}
