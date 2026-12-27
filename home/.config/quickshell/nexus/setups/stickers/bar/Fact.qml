// From impasto (github.com/andreumassanet/impasto), components/CardFact.qml. GPL-3.0.
import QtQuick
import QtQuick.Layouts
import "../theme"

ColumnLayout {
    id: root

    property string name: ""
    property string value: ""
    property string note: ""

    Layout.fillWidth: true
    Layout.preferredWidth: 1
    spacing: 2

    Text {
        text: root.name
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeLabel
        font.weight: Font.DemiBold
        font.letterSpacing: 0.8
        font.capitalization: Font.AllUppercase
        color: Theme.textMuted
    }
    Text {
        text: root.value
        font.family: Theme.fontMono
        font.pixelSize: Theme.fontSizeLarge
        color: Theme.text
    }
    Text {
        Layout.fillWidth: true
        text: root.note
        elide: Text.ElideRight
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeLabel
        color: Theme.textMuted
    }
}
