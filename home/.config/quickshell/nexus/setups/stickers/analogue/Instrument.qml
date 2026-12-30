// From impasto (github.com/andreumassanet/impasto), desktop/faces/analogue/Instrument.qml. GPL-3.0.
import QtQuick

import "../theme"
import "../services"
import "../components"

Card {
    id: root

    property string line: ""

    property string reading: ""
    property string note: ""
    property color tint: root.ink.text

    property bool filled: false

    default property alias object: objectBox.data
    property alias extra: extraBox.data
    property alias body: bodyBox.data

    readonly property bool square: root.family === "2x2"
    readonly property bool large: root.family === "4x4"

    readonly property int padding: root.square ? 14 : 16

    readonly property real upper: root.large ? root.height / 2 : root.height
    readonly property real objectSide: root.upper - 2 * root.padding
    readonly property int lineRoom: root.square && root.line !== "" ? 22 : 0

    Item {
        id: objectBox

        x: root.padding
        y: root.padding
        width: root.square ? root.width - 2 * root.padding : root.objectSide
        height: root.square
            ? root.height - 2 * root.padding - root.lineRoom : root.objectSide
    }

    Text {
        visible: root.square && root.line !== ""
        anchors.bottom: parent.bottom
        anchors.bottomMargin: root.padding - 3
        anchors.horizontalCenter: parent.horizontalCenter
        width: root.width - 2 * root.padding
        text: root.line
        textFormat: Text.PlainText
        elide: Text.ElideRight
        horizontalAlignment: Text.AlignHCenter
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeSmall
        color: root.ink.muted
    }

    Column {
        id: words

        visible: !root.square
        anchors.left: objectBox.right
        anchors.leftMargin: 16
        anchors.right: parent.right
        anchors.rightMargin: root.padding
        y: root.filled ? root.padding + 6 : root.upper / 2 - height / 2
        spacing: 2

        Text {
            width: parent.width
            text: root.reading
            textFormat: Text.PlainText
            elide: Text.ElideRight
            fontSizeMode: Text.HorizontalFit
            minimumPixelSize: Theme.fontSizeRegular
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeWidget
            font.weight: Font.DemiBold
            color: root.tint
        }

        Text {
            width: parent.width
            visible: root.note !== ""
            text: root.note
            textFormat: Text.PlainText
            elide: Text.ElideRight
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            color: root.ink.muted
        }
    }

    Item {
        id: extraBox

        visible: !root.square
        anchors.left: words.left
        anchors.right: words.right
        y: words.y + words.height + 10
        height: Math.max(0, root.upper - root.padding - y)
    }

    Item {
        id: bodyBox

        visible: root.large
        x: root.padding
        y: root.upper
        width: root.width - 2 * root.padding
        height: root.upper - root.padding
    }
}
