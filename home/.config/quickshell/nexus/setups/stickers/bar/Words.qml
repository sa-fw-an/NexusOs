// From impasto (github.com/andreumassanet/impasto), components/ModuleCard.qml. GPL-3.0.
import QtQuick
import QtQuick.Layouts
import "../theme"

ColumnLayout {
    id: root

    property string title: ""
    property string line: ""
    property color lineColor: Theme.textMuted

    Layout.fillWidth: true
    spacing: 1

    Text {
        Layout.fillWidth: true
        text: root.title
        textFormat: Text.PlainText
        elide: Text.ElideRight
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeMedium
        font.weight: Font.DemiBold
        color: Theme.text
    }
    Text {
        Layout.fillWidth: true
        visible: text !== ""
        text: root.line
        textFormat: Text.PlainText
        elide: Text.ElideRight
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeSmall
        color: root.lineColor
    }
}
