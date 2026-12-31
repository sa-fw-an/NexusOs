pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Widgets

// one app tile (used by the frequently-used row and the grid)
Item {
    id: cell
    required property var spot
    required property string name
    required property string icon
    property int uIndex: 0
    readonly property bool selected: cell.spot.gridSel === uIndex
    // noctalia LauncherGridDelegate `ignoreMouseHover`, DMS DLauncherV2 TileItem: the pointer gets its
    // own light hover tile and no longer moves the keyboard selection; press squeezes the icon (springs back)
    readonly property bool hovered: cellMouse.containsMouse
    Accessible.role: Accessible.Button
    Accessible.name: name
    Accessible.selectable: true
    Accessible.selected: selected
    Accessible.onPressAction: cell.spot.launchEntry(cell.spot.entryAt(uIndex))
    width: cell.spot.cellW
    height: cell.spot.cellH

    Rectangle {
        anchors.fill: parent
        anchors.margins: 3
        radius: Tokens.radius.small
        color: cell.selected ? cell.spot.cSel : cellMouse.pressed ? Tokens.colLayer1Active : Tokens.colLayer1Hover
        opacity: cell.selected || cell.hovered ? 1 : 0
        Behavior on opacity { Anim { type: Anim.FastEffects } }
        Behavior on color { CAnim { baseDuration: Tokens.motion.fastEffects } }
    }
    IconImage {
        id: cellIcon
        anchors.horizontalCenter: parent.horizontalCenter
        y: 9
        implicitSize: 46
        source: cell.icon
        asynchronous: true
        scale: cellMouse.pressed ? 0.9 : 1
        Behavior on scale { enabled: !Tokens.reduceMotion; Anim { type: Anim.StandardSmall; baseDuration: 120 } }
    }
    Text {
        anchors.top: cellIcon.bottom
        anchors.topMargin: 6
        anchors.horizontalCenter: parent.horizontalCenter
        width: parent.width - 10
        horizontalAlignment: Text.AlignHCenter
        text: cell.spot.shortName(cell.name)
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
        maximumLineCount: 2
        lineHeight: 0.92
        elide: Text.ElideRight
        font.family: Tokens.font.main
        font.pixelSize: Tokens.pixelSize.smaller
        font.weight: cell.selected ? Font.Medium : Font.Normal
        color: cell.selected ? cell.spot.cSelText : cell.spot.cText
    }
    MouseArea {
        id: cellMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: mouse => {
            const e = cell.spot.entryAt(cell.uIndex)
            if (mouse.button === Qt.RightButton) { cell.spot.gridSel = cell.uIndex; cell.spot.openMenu(e, cell, mouse.x, mouse.y) }
            else cell.spot.launchEntry(e)
        }
    }
}
