// From impasto (github.com/andreumassanet/impasto), bar/island/NetworkDetail.qml. GPL-3.0.
import QtQuick
import QtQuick.Layouts
import Quickshell
import "../theme"
import "../components"

// A heading with a switch, and a list of what is in reach: the page of Wi-Fi and of Bluetooth.
Page {
    id: root

    property string title: ""
    property string line: ""
    property color lineColor: Theme.textMuted
    property string scan: "" // the word that starts a search
    property bool on: false
    property string empty: ""
    property alias model: things.values
    property alias key: things.objectProp
    property alias row: list.delegate

    signal scanned()
    signal toggled(bool on)

    pageWidth: 416

    RowLayout {
        Layout.fillWidth: true
        spacing: 12

        Words {
            title: root.title
            line: root.line
            lineColor: root.lineColor
        }
        Text {
            visible: root.on && root.scan !== ""
            text: root.scan
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            color: again.containsMouse ? Theme.text : Theme.textMuted

            MouseArea {
                id: again
                anchors.fill: parent
                anchors.margins: -6
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.scanned()
            }
        }
        ToggleSwitch {
            checked: root.on
            name: root.title
            onToggled: checked => root.toggled(checked)
        }
    }

    Text {
        Layout.fillWidth: true
        Layout.preferredHeight: 90
        visible: list.count === 0
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        wrapMode: Text.Wrap
        text: root.empty
        font.family: Theme.fontFamily
        font.pixelSize: Theme.fontSizeSmall
        color: Theme.textMuted
    }

    ListView {
        id: list
        Layout.fillWidth: true
        Layout.preferredHeight: Math.min(contentHeight, 412)
        visible: count > 0
        clip: true
        spacing: 4
        boundsBehavior: Flickable.StopAtBounds
        model: ScriptModel { id: things }
    }
}
