// From impasto (github.com/andreumassanet/impasto), bar/modules/CalendarModule.qml. GPL-3.0.
import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common.functions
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
        IconButton { icon: "󰅁"; name: Tr.t("Previous month"); iconSize: 16; onClicked: root.away-- }
        IconButton { icon: "󰅂"; name: Tr.t("Next month"); iconSize: 16; onClicked: root.away++ }
    }

    MonthGrid {
        Layout.fillWidth: true
        Layout.preferredHeight: (1 + cells.length / 7) * 36
        ink: Theme.islandInk
        today: root.today
        month: root.month

        WheelHandler {
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: event => root.away -= ScrollUtils.steps("calendar", "", event)
        }
    }

    Repeater { // what is next
        model: root.away === 0 ? CalendarEvents.upcoming(14, false).slice(0, 3) : []

        RowLayout {
            id: event
            required property var modelData
            Layout.fillWidth: true
            spacing: 10

            Rectangle {
                Layout.preferredWidth: 3
                Layout.preferredHeight: 28
                radius: 1.5
                color: CalendarEvents.colorOf(event.modelData.cal)
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0

                Text {
                    Layout.fillWidth: true
                    text: event.modelData.title
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeRegular
                    color: Theme.text
                }
                Text {
                    Layout.fillWidth: true
                    text: [CalendarEvents.soonText(event.modelData), event.modelData.place].filter(part => part).join(" · ")
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.fontSizeSmall
                    color: Theme.textMuted
                }
            }
            IconButton {
                visible: CalendarEvents.canJoin(event.modelData)
                icon: "󰕧"
                name: Tr.t("Join the video call")
                iconSize: 16
                onClicked: CalendarEvents.join(event.modelData)
            }
        }
    }
}
