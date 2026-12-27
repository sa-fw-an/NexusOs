// From impasto (github.com/andreumassanet/impasto), desktop/faces/analogue/Paper.qml. GPL-3.0.
import QtQuick

import "../theme"

Item {
    id: root

    property var ink: Theme.ink
    property real radius: Theme.paperRadius

    Rectangle {
        anchors.fill: parent
        radius: root.radius
        color: "#f5f7fa"
    }

    Rectangle {
        anchors.fill: parent
        radius: root.radius
        color: Theme.paperWash
    }
}
