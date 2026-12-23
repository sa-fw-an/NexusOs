pragma ComponentBehavior: Bound
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.widgets.surface
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

/**
 * The capture timer: seconds left and Cancel, bottom centre like the capture toolbar. It never takes the keyboard, so a
 * menu opened for the picture stays open (GNOME and macOS timers behave the same way).
 */
LazyLoader {
    id: root
    active: CaptureFlow.counting
    component: PanelWindow {
        id: win
        screen: Quickshell.screens.find(s => s.name === CaptureFlow.screenName) ?? null
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "noanim"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        anchors.bottom: true
        margins.bottom: 104
        implicitWidth: box.implicitWidth
        implicitHeight: box.implicitHeight

        Rectangle {
            id: box
            implicitWidth: row.implicitWidth + 24
            implicitHeight: row.implicitHeight + 16
            radius: Appearance.rounding.card
            color: Appearance.colors.colLayer0
            border.width: 1
            border.color: Appearance.colors.colCardBorder
            RowLayout {
                id: row
                x: 12
                y: 8
                spacing: Appearance.spacing.m
                MaterialCookie {
                    sides: 12
                    implicitSize: 44
                    color: Appearance.colors.colPrimaryContainer
                    StyledText {
                        anchors.centerIn: parent
                        text: CaptureFlow.left
                        font.pixelSize: Appearance.font.pixelSize.larger
                        font.weight: Font.Bold
                        color: Appearance.colors.colOnPrimaryContainer
                    }
                }
                StyledText {
                    text: Translation.tr("Capture starts soon")
                    font.pixelSize: Appearance.font.pixelSize.smallie
                    color: Appearance.colors.colOnLayer0
                }
                SettingsButton {
                    label: Translation.tr("Cancel")
                    onClicked: CaptureFlow.cancel()
                }
            }
        }
    }
}
