pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Widgets

// another screen in the strip: shows its current desktop; drop a window on it to send it there,
// click it to go to that screen
Item {
    id: scr
    required property var mission
    required property string modelData
    required property int index
    readonly property string dropMon: modelData
    Accessible.role: Accessible.Button
    Accessible.name: scr.mission.screenLabel(m)
    Accessible.onPressAction: if (wsId > 0) scr.mission.gotoWs(wsId)
    readonly property Item frame: scrFrame
    readonly property var m: scr.mission.monByName(modelData)
    readonly property int wsId: m?.activeWorkspace?.id ?? -1
    readonly property bool hot: scr.mission.dropScreen === modelData || scr.mission.pulseScreen === modelData || (scrMouse.containsMouse && scr.mission.dragAddr === "")
    readonly property real st: scr.mission.stag(Math.min(1, Math.max(0, scr.mission.p)), scr.mission.workspaces.length + 1 + index, scr.mission.workspaces.length + 1 + scr.mission.otherScreens.length)
    width: 176; height: 99 + 30
    opacity: st
    transform: Translate { y: -18 * (1 - scr.st) }
    Rectangle {
        id: scrFrame
        width: 176; height: 99
        radius: 12
        color: "transparent"
        border.width: scr.hot ? 3 : 1
        border.color: scr.hot ? scr.mission.colPrimary : Qt.rgba(scr.mission.colOnSurface.r, scr.mission.colOnSurface.g, scr.mission.colOnSurface.b, 0.18)
        Behavior on border.width { Anim { type: Anim.FastEffects } }
        ClippingRectangle {
            anchors.fill: parent
            anchors.margins: scrFrame.border.width
            radius: 10
            color: scr.mission.colSurface
            Image {
                anchors.fill: parent
                autoTransform: true // a photo held upright, as on the desktop
                source: scr.mission.wallpaper
                fillMode: Image.PreserveAspectCrop
                sourceSize: Qt.size(320, 180)
            }
            MiniDesk {
                mission: scr.mission
                anchors.fill: parent
                wsId: scr.wsId
                dm: scr.m
            }
        }
        MouseArea {
            id: scrMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: if (scr.wsId > 0) scr.mission.gotoWs(scr.wsId)
        }
    }
    Rectangle {
        anchors.centerIn: scrLabel
        width: scrLabel.width + 14; height: 26
        radius: 8
        color: Qt.rgba(scr.mission.colSurfaceHigh.r, scr.mission.colSurfaceHigh.g, scr.mission.colSurfaceHigh.b, 0.88)
    }
    Row {
        id: scrLabel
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
                fill: scr.hot ? scr.mission.colPrimary : Qt.rgba(scr.mission.colOnSurface.r, scr.mission.colOnSurface.g, scr.mission.colOnSurface.b, 0.14)
                rotation: scr.hot ? 0 : -20
                Behavior on rotation { enabled: !Tokens.reduceMotion; Anim { type: Anim.FastSpatial } }
            }
            Text {
                anchors.centerIn: parent
                text: "desktop_windows"
                font.family: Tokens.font.icon; font.pixelSize: 13
                color: scr.hot ? scr.mission.colOnPrimary : scr.mission.colOnSurface
            }
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: scr.mission.screenLabel(scr.m)
            textFormat: Text.PlainText
            elide: Text.ElideRight
            width: Math.min(implicitWidth, 140)
            color: scr.mission.colOnSurface
            font.family: Tokens.font.main; font.pixelSize: Tokens.pixelSize.smaller
        }
    }
}
