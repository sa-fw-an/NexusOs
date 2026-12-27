// From impasto (github.com/andreumassanet/impasto), desktop/faces/analogue/Leaf.qml. GPL-3.0.
import QtQuick

import "../theme"
import "../services"

Item {
    id: root

    property var ink: Theme.ink
    property string month: ""
    property string day: ""
    property string weekday: ""
    property bool rings: true
    property real band: 30
    property bool today: true
    property real radius: Theme.paperRadius
    property real figure: Math.round(Math.min(root.width * 0.5, (root.height - root.band) * 0.5))

    default property alias sheet: paper.data

    Paper {
        id: paper

        radius: root.radius
        ink: root.ink
        anchors.fill: parent
    }

    Rectangle {
        x: 0
        y: 0
        width: parent.width
        height: root.band + root.radius
        radius: root.radius
        color: root.today ? root.ink.accent : root.ink.muted
    }

    Paper {
        ink: root.ink
        radius: 0
        x: 0
        y: root.band
        width: parent.width
        height: root.radius
    }

    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        y: root.band / 2 - height / 2
        width: parent.width - 12
        text: root.month
        elide: Text.ElideRight
        horizontalAlignment: Text.AlignHCenter
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeLabel
        font.weight: Font.DemiBold
        font.letterSpacing: 1
        color: root.ink.accentText
    }

    Repeater {
        model: root.rings ? [0.3, 0.7] : []

        Item {
            required property real modelData

            x: parent.width * modelData - 6
            y: -7

            Rectangle {
                x: 3
                y: 7
                width: 6
                height: 6
                radius: 3
                color: Theme.paperInk
                opacity: 0.5
            }

            Rectangle {
                width: 12
                height: 12
                radius: 6
                color: "transparent"
                border.color: root.ink.text
                border.width: 2.5
            }
        }
    }

    Text {
        visible: root.day !== ""
        anchors.horizontalCenter: parent.horizontalCenter
        y: root.band + (parent.height - root.band) / 2 - height / 2 - (root.weekday !== "" ? 8 : 0)
        text: root.day
        font.family: Theme.fontFamily
        font.pixelSize: root.figure
        font.weight: Font.Bold
        color: Theme.paperInk
    }

    Text {
        visible: root.weekday !== ""
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 8
        width: parent.width - 12
        text: root.weekday
        elide: Text.ElideRight
        horizontalAlignment: Text.AlignHCenter
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeSmall
        font.weight: Font.Medium
        color: Theme.paperInkMuted
    }
}
