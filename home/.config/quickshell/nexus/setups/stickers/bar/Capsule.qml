// From impasto (github.com/andreumassanet/impasto), bar/widgets/BarZone.qml. GPL-3.0.
import QtQuick
import QtQuick.Effects
import "../theme"

// A black pill that holds a few marks.
Rectangle {
    id: root

    default property alias chips: row.data
    property int pad: 4

    implicitWidth: row.implicitWidth + 2 * root.pad
    implicitHeight: Theme.capsuleHeight
    radius: height / 2
    color: Theme.island
    border.color: Theme.border
    border.width: 1

    RectangularShadow {
        z: -1
        anchors.fill: parent
        radius: parent.radius
        blur: 12
        offset.y: 2
        color: "#59000000"
    }

    Row {
        id: row
        x: root.pad
        height: parent.height
    }
}
