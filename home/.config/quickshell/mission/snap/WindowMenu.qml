// The menu of a window: right-click on its title bar, or Alt+Space (as on Windows and GNOME).
// Drawn inside the snap overlay (SnapOverlay.qml), which also knows what each entry does.
import QtQuick
import qs

Rectangle {
    id: menu
    property var entries: []        // { id, icon, text, off, on } or { line: true }
    property int current: -1
    property bool shown: false
    signal picked(string id)
    signal pointed(int index)

    implicitWidth: 268
    implicitHeight: list.implicitHeight + 12
    radius: Tokens.card.radius
    color: Tokens.card.color
    border.width: 1
    border.color: Tokens.m3outline
    opacity: shown ? 1 : 0
    visible: opacity > 0
    scale: shown || Tokens.reduceMotion ? 1 : 0.97
    transformOrigin: Item.TopLeft
    Behavior on opacity { Anim { type: Anim.DefaultEffects } }
    Behavior on scale { Anim { type: Anim.StandardSmall; baseDuration: 140 } }
    Accessible.role: Accessible.PopupMenu
    Accessible.name: "Window menu"

    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }     // between the entries: nothing

    Column {
        id: list
        x: 6; y: 6
        width: parent.width - 12
        Repeater {
            model: menu.entries
            delegate: Item {
                id: row
                required property var modelData
                required property int index
                readonly property bool line: modelData.line ?? false
                readonly property bool off: modelData.off ?? false
                readonly property bool hot: menu.current === index && !off
                width: list.width
                height: line ? 9 : 34
                opacity: off ? 0.4 : 1
                Accessible.role: line ? Accessible.Separator : Accessible.MenuItem
                Accessible.name: modelData.text ?? ""
                Accessible.selected: hot
                Accessible.onPressAction: if (!row.line && !row.off) menu.picked(row.modelData.id)
                Rectangle {
                    visible: row.line
                    anchors.verticalCenter: parent.verticalCenter
                    x: 8; width: parent.width - 16; height: 1
                    color: Tokens.colHairline
                }
                Rectangle {
                    visible: !row.line
                    anchors.fill: parent
                    radius: Tokens.radius.verysmall
                    color: row.hot ? Tokens.colPrimary : "transparent"
                }
                Text {
                    id: sign
                    visible: !row.line
                    x: 10
                    anchors.verticalCenter: parent.verticalCenter
                    text: row.modelData.icon ?? ""
                    color: row.hot ? Tokens.colOnPrimary : Tokens.colOnLayer1
                    font.family: Tokens.font.icon
                    font.pixelSize: Tokens.iconSize.small
                }
                Text {
                    visible: !row.line
                    anchors { left: parent.left; leftMargin: 38; right: parent.right; rightMargin: tick.visible ? 36 : 10; verticalCenter: parent.verticalCenter }
                    text: row.modelData.text ?? ""
                    elide: Text.ElideRight
                    color: row.hot ? Tokens.colOnPrimary : Tokens.m3onSurface
                    font.family: Tokens.font.main
                    font.pixelSize: Tokens.pixelSize.small
                }
                Text {
                    id: tick
                    visible: row.modelData.on ?? false
                    anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                    text: "check"
                    color: sign.color
                    font.family: Tokens.font.icon
                    font.pixelSize: Tokens.iconSize.small
                }
                MouseArea {
                    anchors.fill: parent
                    enabled: !row.line
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onPositionChanged: menu.pointed(row.index)
                    onExited: if (menu.current === row.index) menu.pointed(-1)
                    onClicked: if (!row.off) menu.picked(row.modelData.id)
                }
            }
        }
    }
}
