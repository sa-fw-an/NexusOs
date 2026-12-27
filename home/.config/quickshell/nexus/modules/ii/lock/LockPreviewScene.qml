import qs.modules.common.motion
import QtQuick
import Quickshell
import qs
import qs.services
import qs.services.pulse
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.panels.lock

/**
 * What a locked screen shows behind the password field: the centred clock and its "Locked" pill, at the geometry of the
 * desktop's clock (modules/ii/background). For the design preview also the wallpaper.
 */
Item {
    id: root
    property real clockCenterY: height / 2 - 24
    property bool backdrop: true
    property bool clockShown: true
    readonly property bool digital: Config.options.background.widgets.clock.styleLocked === "digital"

    LockBackdrop {
        anchors.fill: parent
        visible: root.backdrop
    }

    Loader {
        id: clock
        active: root.clockShown
        anchors.horizontalCenter: parent.horizontalCenter
        y: root.clockCenterY - height / 2
        source: Quickshell.shellPath(`modules/ii/background/widgets/clock/${root.digital ? "DigitalClock" : "CookieClock"}.qml`)
        // Cookie Pulse (<= 1.5 %) - the real lock's clock is the desktop layer's ClockWidget
        scale: 1 + 0.015 * CookiePulse.bass
        Behavior on scale { Anim { type: Anim.StandardSmall; baseDuration: 66 } }
        // not while every screen is off (nobody sees it; cava stops)
        readonly property bool pulsing: root.clockShown && HyprlandData.screensOn && (Config.options.background.widgets.cookiePulse ?? true)
        onPulsingChanged: pulsing ? CookiePulse.acquire() : CookiePulse.release()
        Component.onDestruction: if (pulsing) CookiePulse.release()
    }

    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        y: root.clockCenterY + 115 + 10
        visible: root.clockShown && Config.options.lock.showLockedText
        implicitHeight: pillRow.implicitHeight + 10
        implicitWidth: pillRow.implicitWidth + 10
        radius: Appearance.rounding.small
        color: Appearance.colors.colSecondaryContainer
        Row {
            id: pillRow
            anchors.centerIn: parent
            spacing: 4
            MaterialSymbol {
                anchors.verticalCenter: parent.verticalCenter
                text: "lock"
                iconSize: Appearance.font.pixelSize.huge
                color: Appearance.colors.colOnSecondaryContainer
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: Translation.tr("Locked")
                font.pixelSize: Appearance.font.pixelSize.large
                color: Appearance.colors.colOnSecondaryContainer
            }
        }
    }
}
