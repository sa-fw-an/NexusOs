import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets

// The picture of a program from the catalogue, or a symbol when it has none
Item {
    id: root
    property real side: 44
    property string file: ""
    Layout.preferredWidth: root.side
    Layout.preferredHeight: root.side
    implicitWidth: root.side
    implicitHeight: root.side
    StyledImage {
        id: image
        anchors.fill: parent
        source: root.file ? "file://" + root.file.split("/").map(encodeURIComponent).join("/") : ""
        fillMode: Image.PreserveAspectFit
    }
    MaterialSymbol {
        anchors.centerIn: parent
        visible: !root.file || image.status === Image.Error
        text: "deployed_code"
        iconSize: root.side * 0.7
        color: Appearance.colors.colSubtext
    }
}
