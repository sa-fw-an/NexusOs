pragma ComponentBehavior: Bound

import QtQuick

// action panel (Ctrl+K): every action of the selected result with its shortcut
Rectangle {
    id: actionPanel
    required property var spot
    z: 49
    width: 290
    height: actCol.implicitHeight + 12
    x: parent.width - width - 10
    radius: Tokens.radius.small
    color: Tokens.m3surfaceContainerHigh
    border.width: 1
    border.color: Tokens.colHairline
    opacity: actionPanel.spot.actionsOpen ? 1 : 0
    scale: actionPanel.spot.actionsOpen || Tokens.reduceMotion ? 1 : 0.96
    transformOrigin: Item.BottomRight
    visible: opacity > 0
    Behavior on opacity { Anim { type: Anim.DefaultEffects } }
    Behavior on scale { Anim { type: Anim.StandardSmall } }

    Column {
        id: actCol
        x: 6; y: 6
        width: parent.width - 12
        Text {
            width: parent.width
            leftPadding: 8; topPadding: 4; bottomPadding: 6
            text: actionPanel.spot.actionItem?.title ?? ""
            textFormat: Text.PlainText
            elide: Text.ElideRight
            font.family: Tokens.font.main; font.pixelSize: Tokens.pixelSize.smallie; font.weight: Font.DemiBold
            color: actionPanel.spot.cDim
        }
        Repeater {
            model: actionPanel.spot.actionList
            delegate: Rectangle {
                id: act
                required property var modelData
                required property int index
                readonly property bool sel: actionPanel.spot.actionSel === index
                Accessible.role: Accessible.MenuItem
                Accessible.name: modelData.label
                Accessible.description: actionPanel.spot.keyLabel(modelData.keys[0])
                Accessible.onPressAction: actionPanel.spot.runAction(actionPanel.spot.actionItem, modelData)
                width: actCol.width
                height: Tokens.size.control
                radius: Tokens.radius.verysmall
                color: sel ? actionPanel.spot.cSel : "transparent"
                Behavior on color { CAnim { baseDuration: Tokens.motion.fastEffects } }
                Text {
                    id: actGlyph
                    x: 9
                    anchors.verticalCenter: parent.verticalCenter
                    text: act.modelData.glyph
                    font.family: Tokens.font.icon; font.pixelSize: Tokens.iconSize.small
                    color: act.sel ? actionPanel.spot.cSelText : actionPanel.spot.cAccent
                }
                Text {
                    anchors.left: actGlyph.right
                    anchors.leftMargin: 10
                    anchors.right: actKeys.left
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    text: act.modelData.label + (act.modelData.confirm ? "  (confirm)" : "")
                    elide: Text.ElideRight
                    font.family: Tokens.font.main; font.pixelSize: Tokens.pixelSize.smallie
                    color: act.sel ? actionPanel.spot.cSelText : actionPanel.spot.cText
                }
                HintChip {
                    id: actKeys
                    anchors.right: parent.right
                    anchors.rightMargin: 6
                    anchors.verticalCenter: parent.verticalCenter
                    keys: actionPanel.spot.keyLabel(act.modelData.keys[0])
                    height: Tokens.size.control - 10
                    onSel: act.sel
                }
                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    onPositionChanged: actionPanel.spot.actionSel = act.index
                    onClicked: actionPanel.spot.runAction(actionPanel.spot.actionItem, act.modelData)
                }
            }
        }
    }
}
