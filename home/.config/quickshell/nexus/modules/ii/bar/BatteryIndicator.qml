import qs.modules.common
import qs.modules.common.widgets.states
import qs.modules.common.widgets
import qs.services
import QtQuick
import QtQuick.Layouts
import Quickshell

MouseArea {
    id: root
    property bool borderless: Config.options.bar.borderless
    readonly property var chargeState: Battery.chargeState
    readonly property bool isCharging: Battery.isCharging
    readonly property bool isPluggedIn: Battery.isPluggedIn
    readonly property real percentage: Battery.percentage
    readonly property bool isLow: Battery.isLowAndNotCharging // plugged in and held is no warning, as on the lock screen

    implicitHeight: Appearance.sizes.barHeight
    // named for AT-SPI / Orca (the bar exposed only unnamed frames; GNOME Shell panel buttons name themselves)
    Accessible.role: Accessible.Button
    Accessible.onPressAction: root.openPage()
    Accessible.name: Translation.tr("Battery %1%").arg(Math.round(root.percentage * 100))
        + (root.isCharging ? ", " + Translation.tr("charging") : Battery.onAc ? ", " + Translation.tr("plugged in") : "")
        + (root.isLow && !root.isCharging ? ", " + Translation.tr("low") : "")

    hoverEnabled: !Config.options.bar.tooltips.clickToShow
    cursorShape: Qt.PointingHandCursor
    function openPage() { Quickshell.execDetached(["qs", "-c", "nexus", "ipc", "call", "settings", "open", "Power"]); }
    onClicked: if (!Config.options.bar.tooltips.clickToShow) root.openPage() // there a click shows the details
    // hover / press layer like the rest of the bar (caelestia StateLayer); passive hover
    HoverHandler { id: stateHover }
    HoverLayer {
        anchors.topMargin: 4; anchors.bottomMargin: 4
        radius: Appearance.rounding.small
        hovered: stateHover.hovered
        pressed: root.pressed
    }

    // the charge glyph sits beside the bar (it overlapped the number inside a 30 px bar, reading as
    // "●100"), and the number carries its "%", as on the lock screen; the bar widens to fit the text
    implicitWidth: batteryRow.implicitWidth + 8
    RowLayout {
        id: batteryRow
        anchors.centerIn: parent
        spacing: 2
        MaterialSymbol {
            Layout.alignment: Qt.AlignVCenter
            visible: root.isCharging || Battery.onAc
            fill: 1
            text: root.isCharging ? "bolt" : "power"
            iconSize: Appearance.font.pixelSize.normal
            color: Appearance.colors.colOnLayer1
        }
        ClippedProgressBar {
            id: batteryProgress
            Layout.alignment: Qt.AlignVCenter
            value: percentage
            text: `${Math.round(percentage * 100)}%`
            valueBarWidth: Math.max(34, pctMetrics.advanceWidth + 12)
            radius: Appearance.style.radius(5) // a flat battery, not a pill
            highlightColor: (isLow && !isCharging) ? Appearance.m3colors.m3error
                // in the Ink style onSecondaryContainer is the paper colour, i.e. the bar itself
                : Appearance.style.ink ? Appearance.colors.colOnLayer1 : Appearance.colors.colOnSecondaryContainer
        }
    }

    TextMetrics { id: pctMetrics; font: batteryProgress.font; text: batteryProgress.text } // (not inside the bar: its default property is the text mask)

    BatteryPopup {
        id: batteryPopup
        hoverTarget: root
    }
}
