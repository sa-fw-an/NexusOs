// From impasto (github.com/andreumassanet/impasto), bar/modules/VolumeModule.qml. GPL-3.0.
import QtQuick
import QtQuick.Layouts
import "../theme"
import "../components"

// A ring, a bar and two switches: the page of volume and of brightness.
RowLayout {
    id: root

    property string glyph: ""
    property string name: ""
    property string figure: ""
    property real value: 0
    property bool dimmed: false
    property bool live: true
    default property alias buttons: row.data

    signal moved(real value)
    signal pressed()

    Layout.fillWidth: true
    spacing: 15

    RingIndicator {
        implicitWidth: 58
        implicitHeight: 58
        thickness: 3.5
        progress: root.dimmed ? 0 : root.value
        trackColor: Theme.indicatorDim
        fillColor: Theme.indicator

        Text {
            anchors.centerIn: parent
            text: root.glyph
            font.family: Theme.fontMono
            font.pixelSize: 21
            color: root.dimmed ? Theme.textMuted : Theme.text
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.pressed()
        }
    }

    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6

        RowLayout {
            Layout.fillWidth: true
            Text {
                Layout.fillWidth: true
                text: root.name
                textFormat: Text.PlainText
                elide: Text.ElideRight
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.weight: Font.DemiBold
                color: Theme.text
            }
            Text {
                text: root.figure
                font.family: Theme.fontFamily
                font.pixelSize: Theme.fontSizeSmall
                font.features: { "tnum": 1 }
                color: Theme.text
            }
        }
        Track {
            name: root.name
            Layout.fillWidth: true
            value: root.value
            live: root.live
            fill: root.dimmed ? Theme.textMuted : Theme.accent
            onMoved: value => root.moved(value)
        }
        RowLayout {
            id: row
            Layout.fillWidth: true
            spacing: 9
        }
    }
}
