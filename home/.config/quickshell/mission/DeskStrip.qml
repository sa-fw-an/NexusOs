pragma ComponentBehavior: Bound

import QtQuick
import Quickshell

// --- desktops strip: live thumbnails, cookie marker on the current desktop, "+", drag a desktop
//     onto another to swap their contents (reorder), drag a window card onto a desktop to move it
Item {
    id: strip
    required property var mission
    required property Item content     // the overlay
    readonly property alias desks: deskRow
    readonly property alias screens: screenRow
    width: parent.width
    height: strip.mission.stripH
    y: -strip.mission.stripH * (1 - strip.content.pc)
    opacity: strip.content.pc
    Row {
        id: stripRow
        anchors.centerIn: parent
        anchors.verticalCenterOffset: 6
        spacing: 24
        // many desktops / screens: shrink to fit (clear of the screen chip on the right)
        readonly property real avail: strip.width - 2 * (strip.mission.sidePad + (allChip.visible ? allChip.width + 16 : 0))
        scale: Math.min(1, avail / Math.max(1, implicitWidth))
        Row {
            id: deskRow
            spacing: 18
            Accessible.role: Accessible.PageTabList
            Accessible.name: "Desktops"
            Repeater {
                // ScriptModel keeps the delegates of unchanged desktops (a plain array re-creates every
                // tile, and its thumbnails, on each refetch, also in the middle of a drag)
                model: ScriptModel { values: strip.mission.workspaces }
                delegate: DeskTile { mission: strip.mission; content: strip.content; row: deskRow }
            }
            // "+" add desktop (also a drop target: drop a window here to put it on a new desktop)
            Item {
                id: plusItem
                readonly property int dropWs: 0
                readonly property Item frame: plusBox
                width: 99; height: 129
                Accessible.role: Accessible.Button
                Accessible.name: "New desktop"
                Accessible.onPressAction: strip.mission.addDesktop()
                readonly property real st: strip.mission.stag(strip.content.pc, strip.mission.workspaces.length, strip.mission.workspaces.length + 1)
                opacity: st
                transform: Translate { y: -18 * (1 - plusItem.st) }
                Rectangle {
                    id: plusBox
                    width: 99; height: 99
                    radius: 12
                    readonly property bool hot: strip.mission.dropTarget === 0 || strip.mission.pulseWs === 0 || plusMouse.containsMouse
                    color: hot ? Qt.tint(strip.mission.colSurfaceHigh, Qt.rgba(strip.mission.colPrimary.r, strip.mission.colPrimary.g, strip.mission.colPrimary.b, 0.25)) : Qt.rgba(strip.mission.colSurfaceHigh.r, strip.mission.colSurfaceHigh.g, strip.mission.colSurfaceHigh.b, 0.72)
                    border.width: hot ? 2 : 1
                    border.color: hot ? strip.mission.colPrimary : Qt.rgba(strip.mission.colOnSurface.r, strip.mission.colOnSurface.g, strip.mission.colOnSurface.b, 0.22)
                    Behavior on color { CAnim { baseDuration: 120 } }
                    Text {
                        anchors.centerIn: parent
                        text: "add"
                        color: plusBox.hot ? strip.mission.colPrimary : strip.mission.colOnSurface
                        font.family: Tokens.font.icon; font.pixelSize: 34
                    }
                    MouseArea {
                        id: plusMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: strip.mission.addDesktop()
                    }
                }
            }
        }
        // --- the other screens: drop a window here to send it to that screen's current desktop
        //     (all-screens mode shows their desktops in the strip instead, so no screen tiles there)
        Rectangle {
            visible: screenRow.visible
            width: 1; height: 99
            color: Qt.rgba(strip.mission.colOnSurface.r, strip.mission.colOnSurface.g, strip.mission.colOnSurface.b, 0.12)
            opacity: strip.content.pc
        }
        Row {
            id: screenRow
            spacing: 18
            visible: !strip.mission.allScreens && strip.mission.otherScreens.length > 0
            Repeater {
                model: ScriptModel { values: strip.mission.otherScreens.map(m => m.name) }
                delegate: ScreenTile { mission: strip.mission }
            }
        }
    }
    // screen chip: the screen you're on, plus an "all screens" toggle (A)
    Rectangle {
        id: allChip
        anchors.right: parent.right
        anchors.rightMargin: strip.mission.sidePad
        anchors.top: parent.top
        anchors.topMargin: 18
        height: 32
        width: chipRow.implicitWidth + 8 + 12
        radius: 8
        color: Qt.rgba(strip.mission.colSurfaceHigh.r, strip.mission.colSurfaceHigh.g, strip.mission.colSurfaceHigh.b, 0.85)
        visible: Quickshell.screens.length > 1
        Row {
            id: chipRow
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left; anchors.leftMargin: 12
            spacing: 8
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "desktop_windows"
                font.family: Tokens.font.icon; font.pixelSize: 17
                color: strip.mission.colOnSurface
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: strip.mission.screenLabel(strip.mission.mon)
                textFormat: Text.PlainText
                font.family: Tokens.font.main; font.pixelSize: Tokens.pixelSize.smaller; font.weight: Font.Medium
                color: strip.mission.colOnSurface
            }
            // toggle: filled primary when every screen is shown
            Rectangle {
                id: allToggle
                anchors.verticalCenter: parent.verticalCenter
                width: 24; height: 24; radius: 6
                Accessible.role: Accessible.CheckBox
                Accessible.name: "All screens"
                Accessible.checkable: true
                Accessible.checked: strip.mission.allScreens
                Accessible.onPressAction: strip.mission.setAllScreens(!strip.mission.allScreens)
                color: strip.mission.allScreens ? strip.mission.colPrimary
                     : allMouse.containsMouse ? Qt.rgba(strip.mission.colOnSurface.r, strip.mission.colOnSurface.g, strip.mission.colOnSurface.b, 0.12) : "transparent"
                Behavior on color { CAnim { baseDuration: 140 } }
                Text {
                    anchors.centerIn: parent
                    text: "select_window"
                    font.family: Tokens.font.icon; font.pixelSize: 17
                    color: strip.mission.allScreens ? strip.mission.colOnPrimary : strip.mission.colOnSurface
                }
                MouseArea {
                    id: allMouse
                    anchors.fill: parent; anchors.margins: -4
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: strip.mission.setAllScreens(!strip.mission.allScreens)
                }
            }
        }
        // tooltip
        Rectangle {
            anchors.top: parent.bottom; anchors.topMargin: 8
            anchors.right: parent.right
            width: tipText.implicitWidth + 20; height: 26; radius: 8
            color: strip.mission.colSurfaceHigh
            opacity: allMouse.containsMouse ? 1 : 0
            visible: opacity > 0
            Behavior on opacity { Anim { type: Anim.FastEffects } }
            Text {
                id: tipText
                anchors.centerIn: parent
                text: "Ctrl+A  ·  " + (strip.mission.allScreens ? "this screen only" : "all screens")
                font.family: Tokens.font.main; font.pixelSize: Tokens.pixelSize.smaller
                color: strip.mission.colOnSurface
            }
        }
    }
}
