// From impasto (github.com/andreumassanet/impasto), components/ModuleCard.qml. GPL-3.0.
import QtQuick
import QtQuick.Layouts

// The frame every page of the island shares: its padding, and a height that follows what is in it.
Item {
    id: root

    default property alias rows: body.data
    property alias spacing: body.spacing
    property int pageWidth: 376

    implicitWidth: root.pageWidth
    implicitHeight: body.implicitHeight + 24 + 18

    ColumnLayout {
        id: body
        x: 20
        y: 24
        width: root.pageWidth - 40
        spacing: 12
    }
}
