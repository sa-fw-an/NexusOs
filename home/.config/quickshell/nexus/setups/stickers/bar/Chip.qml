// From impasto (github.com/andreumassanet/impasto), bar/widgets/BarChip.qml. GPL-3.0.
import QtQuick
import Quickshell
import qs.modules.common.widgets
import "../theme"

Item {
    id: root

    property string glyph: ""
    property string figure: ""
    property string tip: ""
    property color tint: Theme.text
    property bool open: false
    property bool dot: false

    signal clicked()
    signal secondary()
    signal turned(int steps)

    implicitWidth: Math.max(Theme.capsuleHeight, face.implicitWidth + 16)
    implicitHeight: Theme.capsuleHeight

    Accessible.role: Accessible.Button
    Accessible.name: root.tip
    Accessible.onPressAction: root.clicked()

    Rectangle {
        anchors.centerIn: parent
        width: parent.width - 4
        height: Theme.capsuleHeight - 8
        radius: height / 2
        color: root.open ? "#2c2c2e" : Theme.surfaceHover
        opacity: mouse.containsMouse || root.open ? 1 : 0

        Behavior on opacity { NumberAnimation { duration: Theme.durationFast } }
    }

    Row {
        id: face
        anchors.centerIn: parent
        spacing: 5

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: root.glyph
            font.family: Theme.fontMono
            font.pixelSize: 14
            color: root.tint

            Rectangle {
                visible: root.dot
                x: parent.width - 4
                y: 1
                width: 6
                height: 6
                radius: 3
                color: Theme.indicatorBad
                border.color: Theme.island
                border.width: 1
            }
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.figure !== ""
            text: root.figure
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
            color: Theme.text
        }
    }

    MouseArea {
        id: mouse
        property real travel: 0
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: event => event.button === Qt.RightButton ? root.secondary() : root.clicked()
        onWheel: event => {
            travel += event.angleDelta.y
            const steps = Math.trunc(travel / 120)
            travel -= steps * 120
            if (steps !== 0) root.turned(steps)
        }
    }

    PopupToolTip {
        extraVisibleCondition: mouse.containsMouse && !root.open && root.tip !== ""
        anchorEdges: Edges.Bottom
        text: root.tip
    }
}
