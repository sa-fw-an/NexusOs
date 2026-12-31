pragma ComponentBehavior: Bound

import QtQuick

// right-click menu for an app tile, and for the search field
Rectangle {
    id: menu
    required property var spot
    z: 41
    visible: menu.spot.menuEntry !== null || menu.spot.fieldMenu
    x: menu.spot.menuX
    width: 188
    height: menuCol.implicitHeight + 8
    radius: Tokens.radius.small
    color: Tokens.m3surfaceContainerHigh
    border.width: 1
    border.color: Tokens.colHairline

    Column {
        id: menuCol
        x: 4; y: 4
        width: parent.width - 8
        Repeater {
            model: menu.spot.menuItems()
            delegate: Rectangle {
                id: mi
                required property var modelData
                width: menuCol.width
                height: Tokens.size.control
                radius: Tokens.radius.verysmall
                required property int index
                Accessible.role: Accessible.MenuItem
                Accessible.name: modelData.text
                Accessible.onPressAction: menu.spot.menuActivate(modelData.act)
                readonly property bool sel: miArea.containsMouse || menu.spot.menuSel === mi.index
                color: mi.sel ? menu.spot.cSel : "transparent"
                Text {
                    x: 10
                    anchors.verticalCenter: parent.verticalCenter
                    text: mi.modelData.text
                    textFormat: Text.PlainText
                    font.family: Tokens.font.main; font.pixelSize: Tokens.pixelSize.smallie
                    color: mi.sel ? menu.spot.cSelText : menu.spot.cText
                }
                MouseArea {
                    id: miArea
                    anchors.fill: parent
                    hoverEnabled: true
                    onEntered: menu.spot.menuSel = mi.index
                    onClicked: menu.spot.menuActivate(mi.modelData.act)
                }
            }
        }
    }
}
