import qs.modules.common
import qs.modules.common.widgets
import qs.services
import QtQuick
import QtQuick.Layouts

Item {
    id: root
    property bool borderless: Config.options.bar.borderless
    property bool showDate: Config.options.bar.verbose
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

        StyledText {
            id: timeText
            font.pixelSize: Appearance.font.pixelSize.large
            color: Appearance.colors.colOnLayer1
            text: DateTime.time
        }

        StyledText {
            id: dotText
            visible: root.showDate
            font.pixelSize: Appearance.font.pixelSize.small
            color: Appearance.colors.colOnLayer1
            text: "•"
        }

        StyledText {
            id: dateText
            visible: root.showDate
            font.pixelSize: Appearance.font.pixelSize.small
            color: Appearance.colors.colOnLayer1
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
