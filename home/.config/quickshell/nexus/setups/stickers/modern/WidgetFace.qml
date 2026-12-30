// From impasto (github.com/andreumassanet/impasto), desktop/faces/WidgetFace.qml. GPL-3.0.
import QtQuick

import "../theme"
import "../services"
import "../components"

Card {
    id: root

    property string label: ""

    property string reading: ""

    property string note: ""


    property color tint: root.ink.text

    property color noteTint: root.ink.muted

    property int readingSize: Theme.fontSizeWidget

    property real extraShare: 0

    default property alias mark: markBox.data

    property alias extra: extraBox.data

    property alias body: bodyBox.data

    readonly property int padding: root.width > 300 ? 16 : 14

    readonly property real textWidth:
        root.width - 2 * root.padding - root.width * root.extraShare

    Item {
        id: markBox

        anchors.left: parent.left
        anchors.top: parent.top
        anchors.leftMargin: root.padding
        anchors.topMargin: root.padding
        width: 40
        height: 40
    }

    Text {
        id: name

        anchors.right: parent.right
        anchors.top: parent.top
        anchors.rightMargin: root.padding
        anchors.topMargin: root.padding + 4
        anchors.left: markBox.right
        anchors.leftMargin: 8

        text: root.label
        textFormat: Text.PlainText
        horizontalAlignment: Text.AlignRight
        elide: Text.ElideRight
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeSmall
        font.weight: Font.DemiBold
        color: root.ink.muted
    }

    Item {
        id: bodyBox

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: markBox.bottom
        anchors.bottom: readings.top
        anchors.leftMargin: root.padding
        anchors.rightMargin: root.padding
        anchors.topMargin: 12
        anchors.bottomMargin: 12
    }

    Column {
        id: readings

        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.leftMargin: root.padding
        anchors.bottomMargin: root.padding
        width: root.textWidth
        spacing: 2

        Text {
            width: parent.width
            text: root.reading
            textFormat: Text.PlainText
            elide: Text.ElideRight
            fontSizeMode: Text.HorizontalFit
            minimumPixelSize: Theme.fontSizeRegular
            font.family: Theme.fontFamily
            font.pixelSize: root.readingSize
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
            color: root.noteTint
        }
    }

    Item {
        id: extraBox

        anchors.right: parent.right
        anchors.top: name.bottom
        anchors.bottom: parent.bottom
        anchors.rightMargin: root.padding
        anchors.topMargin: 10
        anchors.bottomMargin: root.padding
        width: Math.max(0, root.width * root.extraShare - root.padding)
    }
}
