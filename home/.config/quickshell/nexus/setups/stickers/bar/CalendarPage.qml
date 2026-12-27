// From impasto (github.com/andreumassanet/impasto), bar/modules/CalendarModule.qml. GPL-3.0.
import QtQuick
import QtQuick.Layouts
import qs.services
import "../theme"
import "../components"

Page {
    id: root

    pageWidth: 340
    spacing: 8

    property int away: 0 // months from this one
    readonly property date today: DateTime.now
    readonly property date month: new Date(root.today.getFullYear(), root.today.getMonth() + root.away, 1)

    RowLayout {
        Layout.fillWidth: true
        spacing: 6

        Text {
            text: Tr.date(root.month, "MMMM")
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeMedium
            font.weight: Font.DemiBold
            color: Theme.text
        }
        Text {
            Layout.fillWidth: true
            text: root.month.getFullYear()
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeMedium
            color: Theme.textMuted
        }
        Text {
            text: root.away === 0 ? Tr.date(root.today, "dddd") : Tr.t("Today")
            font.family: Theme.fontFamily
            font.pixelSize: Theme.fontSizeSmall
            color: Theme.accentLine
            MouseArea {
                anchors.fill: parent
                anchors.margins: -6
                enabled: root.away !== 0
                cursorShape: Qt.PointingHandCursor
                onClicked: root.away = 0
            }
        }
        IconButton { icon: "󰅁"; iconSize: 16; onClicked: root.away-- }
        IconButton { icon: "󰅂"; iconSize: 16; onClicked: root.away++ }
    }

    MonthGrid {
        Layout.fillWidth: true
        Layout.preferredHeight: (1 + cells.length / 7) * 36
        ink: Theme.islandInk
        today: root.today
        month: root.month

        WheelHandler {
            property real travel: 0
            onWheel: event => {
                travel += event.angleDelta.y
                const steps = Math.trunc(travel / 120)
                travel -= steps * 120
                root.away -= steps
            }
        }
    }
}
