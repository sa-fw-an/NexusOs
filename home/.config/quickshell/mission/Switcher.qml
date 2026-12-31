pragma ComponentBehavior: Bound

import QtQuick
import Quickshell

// ALT+Tab panel
FocusScope {
    id: sw
    required property var mission
    focus: true
    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onClicked: sw.mission.switchDrop() }
    Rectangle {
        id: box
        readonly property var g: sw.mission.switchGrid
        anchors.centerIn: parent
        width: sw.mission.mru.length ? g.w : nothing.implicitWidth + 56; height: sw.mission.mru.length ? Math.min(g.h, sw.height * 0.8) : 64
        radius: 14
        color: sw.mission.colCardBg
        border.width: 1
        border.color: Qt.rgba(sw.mission.colOnSurface.r, sw.mission.colOnSurface.g, sw.mission.colOnSurface.b, 0.12)
        opacity: sw.mission.switchShown ? 1 : 0.004           // nearly unseen before: pictures are uploaded by the time it shows
        visible: sw.mission.haveData
        Text {
            id: nothing
            anchors.centerIn: parent
            visible: sw.mission.mru.length === 0
            text: sw.mission.switchHere ? "No windows on this desktop" : "No open windows"
            color: sw.mission.colOnSurface
            font.family: Tokens.font.main; font.pixelSize: Tokens.pixelSize.normal
        }
        Behavior on opacity {
            Anim { type: Anim.DefaultEffects; baseDuration: sw.mission.switchShown ? 120 : 90 }
        }
        focus: true
        Accessible.role: Accessible.List
        Accessible.name: "Windows"
        readonly property string a11yCur: sw.mission.switchShown && sw.mission.byAddr[sw.mission.selAddr] ? sw.mission.a11yWindow(sw.mission.byAddr[sw.mission.selAddr]) : ""
        onA11yCurChanged: if (a11yCur.length > 0) Accessible.announce(a11yCur)
        Keys.onEscapePressed: sw.mission.switchDrop()
        Keys.onPressed: ev => sw.mission.handleKey(ev)
        MouseArea { anchors.fill: parent }              // the space between cells does nothing
        Flickable {
            id: flick
            anchors.fill: parent
            contentWidth: width; contentHeight: box.g.h
            interactive: contentHeight > height
            clip: interactive
            // keep the chosen row in view
            readonly property var cur: box.g.cells[sw.mission.selAddr] ?? null
            onCurChanged: if (cur && interactive) contentY = Math.max(0, Math.min(contentHeight - height, cur.y + cur.h / 2 - height / 2))
            Repeater {
                model: ScriptModel { values: sw.mission.mru }
                delegate: SwitcherCell { mission: sw.mission }
            }
        }
    }
}
