pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.themeicons

Item {
    id: sc
    required property var mission
    required property string modelData
    property var gridMap: ({})
    property var m: null
    readonly property var cl: sc.mission.byAddr[modelData] ?? ({ at: [0, 0], size: [1, 1], title: "", class: "", fullscreen: 0 })
    readonly property bool hasBar: sc.mission.hasBarFor(cl)
    readonly property real rx: cl.at[0] - (m?.x ?? 0)
    readonly property real ry: cl.at[1] - (m?.y ?? 0) - (hasBar ? sc.mission.barH : 0)
    readonly property real rw: Math.max(1, cl.size[0])
    readonly property real rh: cl.size[1] + (hasBar ? sc.mission.barH : 0)
    Accessible.role: Accessible.Button
    Accessible.name: sc.mission.a11yWindow(cl)
    Accessible.onPressAction: sc.mission.activate(modelData)
    readonly property var g: gridMap[modelData]
    readonly property real pp: Math.max(0, sc.mission.p)
    readonly property real s: (rw + ((g?.w ?? rw) - rw) * pp) / rw
    readonly property real corner: sc.mission.winRadius * (cl.fullscreen ? Math.min(1, pp) : 1)
    x: rx + ((g?.x ?? rx) - rx) * pp
    y: ry + ((g?.y ?? ry) - ry) * pp
    width: rw * s
    height: rh * s
    Rectangle {
        anchors.fill: parent; anchors.margins: -5
        radius: sc.corner * sc.s + 5
        color: "transparent"
        border.width: 3; border.color: sc.mission.colPrimary
        opacity: scMouse.containsMouse ? 1 : 0
        Behavior on opacity { Anim { type: Anim.FastEffects } }
    }
    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.bottom; anchors.topMargin: 8
        width: Math.min(scTitle.implicitWidth + 20, Math.max(sc.width, 160)); height: 24; radius: 6
        color: Qt.rgba(sc.mission.colSurfaceHigh.r, sc.mission.colSurfaceHigh.g, sc.mission.colSurfaceHigh.b, 0.92)
        opacity: scMouse.containsMouse ? 1 : 0
        Behavior on opacity { Anim { type: Anim.FastEffects } }
        Text {
            id: scTitle
            anchors.centerIn: parent; width: parent.width - 20
            horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
            text: sc.mission.labelFor(sc.cl, sc.hasBar)
            textFormat: Text.PlainText
            color: sc.mission.colOnSurface
            font.family: Tokens.font.main; font.pixelSize: Tokens.pixelSize.smaller; font.weight: Font.Medium
        }
    }
    Item {
        width: sc.rw; height: sc.rh
        transformOrigin: Item.TopLeft
        scale: sc.s
        ClippingRectangle {
            anchors.fill: parent
            radius: sc.corner
            color: sc.mission.colCardBg
            FakeBar { mission: sc.mission; visible: sc.hasBar; width: parent.width; title: sc.cl.title; big: (sc.cl.fullscreen & 1) === 1 }
            Item {
                y: sc.hasBar ? sc.mission.barH : 0
                width: sc.rw; height: sc.cl.size[1]
                IconImage {
                    anchors.centerIn: parent
                    implicitSize: Math.min(parent.width, parent.height) * 0.28
                    visible: !scShot.hasContent
                    source: ThemeIcons.path(DesktopEntries.heuristicLookup(sc.cl.class ?? "")?.icon || "application-x-executable")
                }
                // one frame per open: other screens don't need a live recording
                WindowShot {
                    id: scShot
                    anchors.fill: parent
                    window: sc.mission.shown && sc.mission.mode === "mc" ? sc.mission.toplevelFor(sc.modelData) : null
                }
            }
        }
    }
    MouseArea {
        id: scMouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
        enabled: sc.mission.p > 0.5 && !sc.mission.tracking
        onClicked: ev => { if (ev.button === Qt.MiddleButton) sc.mission.closeNow(sc.modelData); else sc.mission.activate(sc.modelData); }
    }
}
