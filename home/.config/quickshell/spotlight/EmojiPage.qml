pragma ComponentBehavior: Bound

import QtQuick

// emoji grid
Item {
    id: egridWrap
    required property var spot
    required property ListModel model
    readonly property alias view: egrid
    y: egridWrap.spot.fieldHeight + 1
    x: egridWrap.spot.railW
    width: parent.width - x - 8
    height: 372
    visible: egridWrap.spot.view === "emoji"

    GridView {
        id: egrid
        anchors.fill: parent
        anchors.margins: 8
        anchors.leftMargin: Math.floor((parent.width - egridWrap.spot.emojiCols * cellWidth) / 2)
        cellWidth: 64
        cellHeight: 58
        model: egridWrap.model
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        currentIndex: egridWrap.spot.emojiSel
        highlightFollowsCurrentItem: true
        highlightMoveDuration: egridWrap.spot.selAnim ? Tokens.ms(Tokens.motion.fastEffects) : 0
        highlight: Rectangle { radius: Tokens.radius.small; color: egridWrap.spot.cSel; visible: egridWrap.model.count > 0 }
        delegate: Item {
            id: ecell
            required property int index
            required property string e
            Accessible.role: Accessible.ListItem
            Accessible.name: egridWrap.spot.emojiShown[index] ? egridWrap.spot.emoji.nameOf(egridWrap.spot.emojiShown[index]) : e
            Accessible.selectable: true
            Accessible.selected: egridWrap.spot.emojiSel === index
            Accessible.onPressAction: { egridWrap.spot.emojiSel = index; egridWrap.spot.trigger("enter") }
            width: 64; height: 58
            Text {
                anchors.centerIn: parent
                text: ecell.e
                font.pixelSize: 30
                scale: egridWrap.spot.emojiSel === ecell.index ? 1.12 : 1
                Behavior on scale { Anim { type: Anim.StandardSmall } }
            }
            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                id: ecellArea
                onPositionChanged: m => { if (egridWrap.spot.pointerMoved(ecellArea, m) && !egridWrap.spot.actionsOpen && egridWrap.spot.emojiSel !== ecell.index) { egridWrap.spot.selAnim = true; egridWrap.spot.emojiSel = ecell.index } }
                onClicked: mouse => {
                    egridWrap.spot.emojiSel = ecell.index
                    if (mouse.button === Qt.RightButton) egridWrap.spot.openActions()
                    else egridWrap.spot.trigger((mouse.modifiers & Qt.ControlModifier) ? "ctrl+enter" : "enter")
                }
            }
        }
    }
    Column {
        anchors.centerIn: parent
        width: parent.width - 48
        spacing: 6
        visible: egridWrap.model.count === 0
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: egridWrap.spot.emoji.all.length ? "search_off" : "hourglass_empty"
            font.family: Tokens.font.icon; font.pixelSize: Tokens.iconSize.large * 2
            color: Tokens.colSubtext
        }
        Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: egridWrap.spot.emoji.all.length ? "No matching emoji" : egridWrap.spot.emoji.failed ? "The list of emoji can't be read" : "Loading emoji…"
            font.family: Tokens.font.main; font.pixelSize: Tokens.pixelSize.small; font.weight: Font.Medium
            color: Tokens.colOnLayer1
        }
        Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            visible: egridWrap.spot.emoji.all.length > 0
            text: "Search by name, like heart, fire or thumbs up"
            font.family: Tokens.font.main; font.pixelSize: Tokens.pixelSize.smallie
            color: Tokens.colSubtext
        }
    }
}
