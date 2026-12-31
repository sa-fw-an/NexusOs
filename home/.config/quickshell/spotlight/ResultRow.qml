pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Widgets

// one row of the results
Item {
    id: row
    required property var spot
    required property ListView view
    // rows added to the end fade in (rows are otherwise updated in place, so nothing jumps)
    Component.onCompleted: if (row.spot.filling && row.spot.animateHeight) rowIn.start()
    Anim { id: rowIn; target: row; property: "opacity"; from: 0; to: 1; type: Anim.DefaultEffects }
    required property int index
    required property string key
    required property string title
    required property string subtitle
    required property string icon
    required property string glyph
    required property string emoji
    required property string thumb
    required property string dot
    required property string kind
    required property bool tall
    readonly property bool selected: ListView.isCurrentItem && kind !== "info"
    readonly property bool confirming: row.spot.confirmKey !== "" && row.spot.confirmKey === key
    Accessible.role: kind === "info" ? Accessible.StaticText : Accessible.ListItem
    Accessible.name: title
    Accessible.description: sub.text
    Accessible.selectable: kind !== "info"
    Accessible.selected: selected
    Accessible.onPressAction: { row.view.currentIndex = index; row.spot.trigger("enter") }
    width: ListView.view.width
    height: tall ? 58 : row.spot.rowHeight

    // leading visual: thumbnail, Material glyph tile, emoji or app/file icon
    Item {
        id: lead
        anchors.left: parent.left
        anchors.leftMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        // clipboard rows share one lead width so text and image titles line up
        width: row.spot.clipWide ? 64 : 28
        height: row.thumb ? 44 : 28

        ClippingRectangle {
            anchors.fill: parent
            visible: row.thumb.length > 0
            radius: Tokens.radius.unsharpenmore
            color: Tokens.colLayer2
            Image {
                anchors.fill: parent
                source: row.thumb
                sourceSize.width: 144
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: false
            }
        }
        Rectangle {
            anchors.centerIn: parent
            width: 28; height: 28
            visible: !row.thumb && row.glyph.length > 0
            radius: Tokens.radius.verysmall
            color: row.confirming ? Tokens.m3errorContainer : row.selected ? Qt.alpha(row.spot.cSelText, 0.16)
                                  : Qt.rgba(row.spot.cAccent.r, row.spot.cAccent.g, row.spot.cAccent.b, row.kind === "info" ? 0.08 : 0.16)
            Text {
                anchors.centerIn: parent
                text: row.glyph
                font.family: Tokens.font.icon
                font.pixelSize: Tokens.iconSize.small
                color: row.confirming ? Tokens.m3onErrorContainer : row.selected ? row.spot.cSelText : row.spot.cAccent
            }
        }
        Text {
            anchors.centerIn: parent
            visible: !row.thumb && !row.glyph && row.emoji.length > 0
            text: row.emoji
            font.pixelSize: Tokens.iconSize.normal
        }
        IconImage {
            anchors.centerIn: parent
            visible: !row.thumb && !row.glyph && !row.emoji && row.icon.length > 0
            implicitSize: 26
            source: visible ? row.icon : ""
            asynchronous: true
        }
    }

    Text {
        id: ttl
        anchors.left: lead.right
        anchors.leftMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        width: Math.min(implicitWidth, parent.width - lead.width - 40 - (row.dot ? 18 : 0) - (sub.text ? 110 : 0))
        text: row.title
        textFormat: Text.PlainText
        elide: Text.ElideRight
        maximumLineCount: 1
        font.family: row.kind === "out" ? Tokens.font.mono : Tokens.font.main
        font.pixelSize: row.kind === "calc" || row.kind === "tr" ? Tokens.pixelSize.large : row.kind === "out" ? Tokens.pixelSize.smallie : Tokens.pixelSize.small
        font.weight: row.kind === "calc" || row.kind === "tr" ? Font.DemiBold : Font.Normal
        color: row.kind === "info" ? row.spot.cDim : row.selected ? row.spot.cSelText : row.spot.cText
    }

    Text {
        id: sub
        anchors.left: ttl.right
        anchors.leftMargin: 10
        anchors.right: dotItem.visible ? dotItem.left : parent.right
        anchors.rightMargin: 12
        anchors.verticalCenter: parent.verticalCenter
        text: row.confirming ? "Press ↵ again to confirm" : row.subtitle
        textFormat: Text.PlainText
        visible: text.length > 0
        elide: Text.ElideMiddle
        font.family: Tokens.font.main
        font.pixelSize: Tokens.pixelSize.smallie
        font.weight: row.confirming ? Font.DemiBold : Font.Normal
        color: row.selected ? row.spot.cSelText : row.confirming ? row.spot.cError : Tokens.colSubtext
    }

    // service status
    Rectangle {
        id: dotItem
        visible: row.dot.length > 0
        anchors.right: parent.right
        anchors.rightMargin: 14
        anchors.verticalCenter: parent.verticalCenter
        width: 10; height: 10; radius: height / 2
        // running = filled success, failed = filled error, stopped = hollow ring (readable without colour)
        color: row.dot === "ok" ? row.spot.cSuccess : row.dot === "err" ? row.spot.cError : "transparent"
        border.width: row.dot === "off" || row.selected ? 1.5 : 0
        border.color: row.selected ? row.spot.cSelText : Qt.rgba(row.spot.cDim.r, row.spot.cDim.g, row.spot.cDim.b, 0.8)
        Behavior on color { CAnim {} }
    }

    // press feedback (caelestia StateLayer: a 0.1 on-colour veil while pressed)
    Rectangle {
        anchors.fill: parent
        radius: Tokens.radius.verysmall
        color: Qt.alpha(row.selected ? row.spot.cSelText : Tokens.m3onSurface, 0.10)
        opacity: rowArea.pressed && row.kind !== "info" ? 1 : 0
        Behavior on opacity { Anim { type: Anim.FastEffects } }
    }
    MouseArea {
        id: rowArea
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onPositionChanged: m => { if (row.spot.pointerMoved(rowArea, m) && !row.spot.actionsOpen && row.view.currentIndex !== row.index) { row.spot.selAnim = true; row.spot.userPicked = true; row.view.currentIndex = row.index } }
        onClicked: mouse => {
            row.view.currentIndex = row.index
            if (mouse.button === Qt.RightButton) row.spot.openActions()
            else row.spot.trigger((mouse.modifiers & Qt.ControlModifier) ? "ctrl+enter" : "enter")
        }
    }
}
