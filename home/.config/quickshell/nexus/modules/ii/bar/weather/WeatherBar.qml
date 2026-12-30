pragma ComponentBehavior: Bound

import qs.modules.common
import qs.modules.common.widgets
import qs.services
import QtQuick
import QtQuick.Layouts

MouseArea {
    id: root
    property bool hovered: false
    implicitWidth: rowLayout.implicitWidth + 10 * 2
    implicitHeight: Appearance.sizes.barHeight

    acceptedButtons: Qt.LeftButton | Qt.RightButton
    // named for AT-SPI / Orca
    Accessible.role: Weather.hasData ? Accessible.StaticText : Accessible.Button
    Accessible.name: Weather.hasData ? Translation.tr("Weather in %1: %2").arg(Weather.city).arg(Weather.data.temp) : Weather.stateText
    Accessible.onPressAction: if (!Weather.hasData) Weather.stateAction()
    cursorShape: Weather.hasData ? Qt.ArrowCursor : Qt.PointingHandCursor
    hoverEnabled: !Config.options.bar.tooltips.clickToShow

    // right click refreshes quietly (it posted a "Refreshing (manually triggered)" notification each
    // time, through the deprecated injected `mouse`); a left click with no reading retries / opens the city setting
    onPressed: (mouse) => {
        if (mouse.button === Qt.RightButton) Weather.retry();
        else if (!Weather.hasData) Weather.stateAction();
    }

    RowLayout {
        id: rowLayout
        anchors.centerIn: parent

        MaterialSymbol {
            fill: 0
            text: Weather.hasData ? Weather.condition.icon : Weather.stateIcon
            iconSize: Appearance.font.pixelSize.large
            color: Appearance.colors.colOnLayer1
            Layout.alignment: Qt.AlignVCenter
        }

        StyledText {
            visible: true
            font.pixelSize: Appearance.font.pixelSize.small
            color: Appearance.colors.colOnLayer1
            text: Weather.hasData ? Weather.data.temp : "--°" // the empty reading is the number 0, which showed as "0"
            Layout.alignment: Qt.AlignVCenter
        }
    }

    WeatherPopup {
        id: weatherPopup
        hoverTarget: root
    }
}
