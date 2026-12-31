pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Widgets

// one desktop in the strip: a live thumbnail, its number and name. Click goes there, a drag onto another swaps the two,
// a double click on the name renames it, the cross closes it
Item {
    id: desk
    required property var mission
    required property Item content     // the overlay: how far it is open, and the keyboard goes back to it
    required property Item row         // all desktops, to find the one under the pointer
    required property int modelData
    required property int index
    readonly property int dropWs: modelData
    readonly property Item frame: deskFrame
    readonly property bool isActive: modelData === desk.mission.activeWs
    readonly property bool hot: desk.mission.dropTarget === modelData || desk.mission.deskDropTarget === modelData
                                || desk.mission.pulseWs === modelData || (deskMouse.containsMouse && !dragging)
    readonly property real st: desk.mission.stag(desk.content.pc, index, desk.mission.workspaces.length + 1)
    property bool dragging: false
    property real ddx: 0
    property real ddy: 0
    width: 176; height: 99 + 30
    z: dragging ? 50 : 0
    Accessible.role: Accessible.PageTab
    Accessible.name: deskText.text.replace(/\s+/g, " ") + (deskText.topCl ? "" : ", empty")
    Accessible.selectable: true
    Accessible.selected: isActive
    Accessible.onPressAction: desk.mission.gotoWs(modelData)
    opacity: st
    transform: Translate { x: desk.ddx; y: desk.ddy - 18 * (1 - desk.st) }
    // let go beside a desktop, or given up: it glides home instead of jumping there
    Behavior on ddx { enabled: !desk.dragging; Anim { type: Anim.StandardSmall; baseDuration: 220 } }
    Behavior on ddy { enabled: !desk.dragging; Anim { type: Anim.StandardSmall; baseDuration: 220 } }

    Rectangle {
        id: deskFrame
        width: 176; height: 99
        radius: 12
        color: "transparent"
        border.width: desk.hot ? 3 : desk.isActive ? 2 : 1
        border.color: desk.hot || desk.isActive ? desk.mission.colPrimary : Qt.rgba(desk.mission.colOnSurface.r, desk.mission.colOnSurface.g, desk.mission.colOnSurface.b, 0.18)
        scale: desk.dragging ? 0.92 : 1
        Behavior on scale { enabled: !Tokens.reduceMotion; Anim { type: Anim.StandardSmall; baseDuration: 180 } }
        Behavior on border.width { Anim { type: Anim.FastEffects } }
        ClippingRectangle {
            anchors.fill: parent
            anchors.margins: deskFrame.border.width
            radius: 10
            color: desk.mission.colSurface
            Image {
                anchors.fill: parent
                autoTransform: true // a photo held upright, as on the desktop
                source: desk.mission.wallpaper
                fillMode: Image.PreserveAspectCrop
                sourceSize: Qt.size(320, 180)
            }
            MiniDesk {
                mission: desk.mission
                anchors.fill: parent
                wsId: desk.modelData
                dm: desk.mission.monOf(desk.modelData)
            }
        }
        MouseArea {
            id: deskMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: desk.dragging ? Qt.ClosedHandCursor : Qt.PointingHandCursor
            property point start
            property bool moved: false
            property bool gaveUp: false
            function giveUp() {
                if (!desk.dragging) return;
                gaveUp = true;
                desk.dragging = false; desk.ddx = 0; desk.ddy = 0; desk.mission.deskDrag = -1; desk.mission.deskDropTarget = -1;
            }
            Connections { target: desk.mission; enabled: desk.dragging; function onGiveUp() { deskMouse.giveUp(); } }
            Component.onDestruction: giveUp() // the desktop went away in the hand
            onCanceled: giveUp()
            acceptedButtons: Qt.LeftButton | Qt.RightButton // a right click is taken here and does nothing: it fell through and closed Mission Control
            onPressed: ev => {
                if (pressedButtons !== ev.button) { giveUp(); return; }
                start = mapToItem(null, ev.x, ev.y); moved = false; gaveUp = false;
            }
            onPositionChanged: ev => {
                if (!pressed || gaveUp || !(pressedButtons & Qt.LeftButton)) return;
                const q = mapToItem(null, ev.x, ev.y);
                const dx = q.x - start.x, dy = q.y - start.y;
                if (!desk.dragging && Math.abs(dx) + Math.abs(dy) > 10 && desk.mission.workspaces.length > 1) {
                    desk.dragging = true; desk.mission.deskDrag = desk.modelData; moved = true;
                }
                if (desk.dragging) {
                    desk.ddx = dx; desk.ddy = dy;
                    // hit-test the strip under the pointer (the dragged desk moves by a transform)
                    const r = desk.row.mapFromItem(null, q.x, q.y); // not from here: ddx has just moved this item under the pointer
                    let hit = -1;
                    for (let ci = 0; ci < desk.row.children.length; ci++) {
                        const ch = desk.row.children[ci];
                        if (ch !== desk && ch.modelData !== undefined && r.x >= ch.x && r.x <= ch.x + ch.width && r.y >= ch.y - 20 && r.y <= ch.y + ch.height + 20) hit = ch.modelData;
                    }
                    desk.mission.deskDropTarget = hit;
                }
            }
            onReleased: ev => {
                if (!desk.dragging || ev.button !== Qt.LeftButton) return;
                const t = desk.mission.deskDropTarget;
                desk.dragging = false; desk.ddx = 0; desk.ddy = 0;
                desk.mission.deskDrag = -1; desk.mission.deskDropTarget = -1;
                if (t > 0 && t !== desk.modelData) desk.mission.swapDesktops(desk.modelData, t);
            }
            onClicked: ev => { if (!moved && ev.button === Qt.LeftButton) desk.mission.gotoWs(desk.modelData); } // the right button only gives a drag up
        }
        // close button (top-left, on hover) closes the desktop; never the last one
        Item {
            id: deskClose
            readonly property bool show: (deskMouse.containsMouse || closeMouse.containsMouse)
                                         && desk.mission.allWsIds.filter(x => desk.mission.wsMon[x] === desk.mission.wsMon[desk.modelData]).length > 1
                                         && desk.mission.dragAddr === "" && desk.mission.deskDrag < 0
            x: -8; y: -8; width: 22; height: 22
            z: 10
            opacity: show ? 1 : 0
            scale: show ? 1 : 0.6
            visible: opacity > 0
            Accessible.role: Accessible.Button
            Accessible.name: "Close " + desk.mission.deskName(desk.modelData)
            Accessible.onPressAction: desk.mission.closeDesktop(desk.modelData)
            Behavior on opacity { Anim { type: Anim.FastEffects } }
            Behavior on scale { Anim { type: Anim.StandardSmall; baseDuration: 120 } }
            Rectangle {
                anchors.fill: parent; radius: 11
                color: closeMouse.containsMouse ? desk.mission.colError : desk.mission.colSurfaceHigh
                border.width: 1
                border.color: Qt.rgba(desk.mission.colOnSurface.r, desk.mission.colOnSurface.g, desk.mission.colOnSurface.b, 0.18)
                Behavior on color { CAnim { baseDuration: 120 } }
                Text {
                    anchors.centerIn: parent
                    text: "close"
                    font.family: Tokens.font.icon
                    font.pixelSize: 15
                    font.weight: Font.DemiBold
                    color: closeMouse.containsMouse ? desk.mission.colOnError : desk.mission.colOnSurface
                }
            }
            MouseArea {
                id: closeMouse
                anchors.fill: parent; anchors.margins: -3
                hoverEnabled: true
                enabled: deskClose.visible
                cursorShape: Qt.PointingHandCursor
                onClicked: desk.mission.closeDesktop(desk.modelData)
            }
        }
    }
    // label: desktop number in a cookie (filled = the desktop you're on), then its name,
    // on a flat surface box so it reads on any wallpaper in dark and light
    Rectangle {
        anchors.centerIn: deskLabel
        width: deskLabel.width + 14; height: 26
        radius: 8
        color: Qt.rgba(desk.mission.colSurfaceHigh.r, desk.mission.colSurfaceHigh.g, desk.mission.colSurfaceHigh.b, 0.88)
    }
    Row {
        id: deskLabel
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 2
        spacing: 6
        Item {
            width: 22; height: 22
            anchors.verticalCenter: parent.verticalCenter
            Cookie {
                anchors.fill: parent
                lobes: 9
                fill: desk.isActive ? desk.mission.colPrimary : Qt.rgba(desk.mission.colOnSurface.r, desk.mission.colOnSurface.g, desk.mission.colOnSurface.b, 0.14)
                rotation: desk.isActive ? 0 : -20
                Behavior on rotation { enabled: !Tokens.reduceMotion; Anim { type: Anim.FastSpatial } }
            }
            Text {
                anchors.centerIn: parent
                text: desk.modelData
                color: desk.isActive ? desk.mission.colOnPrimary : desk.mission.colOnSurface
                font.family: Tokens.font.main; font.pixelSize: Math.round(Tokens.pixelSize.smallest * 1.1); font.weight: Font.Bold
            }
        }
        Text {
            id: deskText
            anchors.verticalCenter: parent.verticalCenter
            // macOS: "Desktop 1": the desktop's name, else "Desktop N", then the app in
            // front on it; an empty desktop simply has no app part (never the word "Empty")
            readonly property var topCl: desk.mission.allClients.filter(c => c.workspace.id === desk.modelData)
                                           .sort((a, b) => a.focusHistoryID - b.focusHistoryID)[0]
            visible: desk.mission.renameWs !== desk.modelData
            text: desk.mission.deskName(desk.modelData)
                  + (topCl ? "  ·  " + desk.mission.appNameFor(topCl) : "")
                  + (desk.mission.allScreens && Object.keys(desk.mission.monsById).length > 1 ? "  ·  " + desk.mission.screenLabel(desk.mission.monByName(desk.mission.wsMon[desk.modelData] ?? "")) : "")
            textFormat: Text.PlainText
            opacity: topCl ? 1 : 0.75
            elide: Text.ElideRight
            width: Math.min(implicitWidth, 160)
            color: desk.mission.colOnSurface
            font.family: Tokens.font.main; font.pixelSize: Tokens.pixelSize.smaller; font.weight: desk.isActive ? Font.DemiBold : Font.Normal
            // double click names the desktop
            MouseArea {
                anchors.fill: parent; anchors.margins: -4
                onDoubleClicked: desk.mission.renameWs = desk.modelData
            }
        }
        Loader {
            active: desk.mission.renameWs === desk.modelData
            visible: active
            anchors.verticalCenter: parent.verticalCenter
            sourceComponent: Rectangle {
                width: 140; height: 22; radius: 6
                color: desk.mission.colSurfaceHigh
                border.width: 1; border.color: desk.mission.colPrimary
                Keys.onPressed: ev => ev.accepted = true    // nothing falls through to the window keys
                TextInput {
                    id: nameInput
                    property bool ended: false
                    function end(save) {
                        if (ended) return;
                        ended = true;
                        if (save) desk.mission.renameDesktop(desk.modelData, text); else desk.mission.renameWs = 0;
                        desk.content.forceActiveFocus();
                    }
                    anchors.fill: parent; anchors.leftMargin: 7; anchors.rightMargin: 7
                    verticalAlignment: TextInput.AlignVCenter
                    clip: true
                    maximumLength: 40
                    text: desk.mission.deskName(desk.modelData)
                    color: desk.mission.colOnSurface
                    selectionColor: desk.mission.colPrimary; selectedTextColor: desk.mission.colOnPrimary
                    font.family: Tokens.font.main; font.pixelSize: Tokens.pixelSize.smaller
                    Accessible.role: Accessible.EditableText
                    Accessible.name: "Desktop name"
                    Component.onCompleted: { forceActiveFocus(); selectAll(); }
                    onActiveFocusChanged: if (!activeFocus) end(true)
                    // every key belongs to the field while it is open
                    Keys.onPressed: ev => {
                        if (ev.key === Qt.Key_Escape) { end(false); ev.accepted = true; }
                        else if (ev.key === Qt.Key_Return || ev.key === Qt.Key_Enter || ev.key === Qt.Key_Tab) { end(true); ev.accepted = true; }
                    }
                }
            }
        }
    }
}
