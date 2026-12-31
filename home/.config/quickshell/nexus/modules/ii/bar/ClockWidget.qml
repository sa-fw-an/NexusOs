import qs.modules.common
import qs.modules.common.widgets
import qs.services
import QtQuick
import QtQuick.Layouts

Item {
    id: root
    property bool borderless: Config.options.bar.borderless
    property bool showDate: Config.options.bar.verbose
    property bool dateFirst: false // at the edge of the bar the time comes last, and stays where it is without the date
    property color ink: Appearance.colors.colOnLayer1
    readonly property real timeWidth: timeText.implicitWidth // what each half needs, shown or not (BarContent)
    readonly property real dateWidth: dotText.implicitWidth + dateText.implicitWidth + 2 * rowLayout.spacing
    implicitWidth: rowLayout.implicitWidth
    implicitHeight: Appearance.sizes.barHeight
    // named for AT-SPI / Orca (the bar exposed only unnamed frames; GNOME Shell panel buttons name themselves)
    Accessible.role: Accessible.StaticText
    Accessible.name: DateTime.time + ", " + DateTime.longDate

    RowLayout {
        id: rowLayout
        anchors.centerIn: parent
        spacing: Appearance.spacing.xs
        layoutDirection: root.dateFirst ? Qt.RightToLeft : Qt.LeftToRight

        StyledText {
            id: timeText
            font.pixelSize: Appearance.font.pixelSize.large
            color: root.ink
            font.features: ({ "tnum": 1 }) // digits of one width: the clock doesn't move with the seconds
            text: DateTime.clockTime
        }

        StyledText {
            id: dotText
            visible: root.showDate
            font.pixelSize: Appearance.font.pixelSize.small
            color: root.ink
            text: "•"
        }

        StyledText {
            id: dateText
            visible: root.showDate
            font.pixelSize: Appearance.font.pixelSize.small
            color: root.ink
            text: DateTime.longDate
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: !Config.options.bar.tooltips.clickToShow

        ClockWidgetPopup {
            hoverTarget: mouseArea
        }
    }
}
