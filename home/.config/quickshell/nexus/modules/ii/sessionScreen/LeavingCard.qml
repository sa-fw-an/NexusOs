import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs.services
import qs.services.session
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.widgets.surface

// Somebody logs out, restarts or shuts down and a program is still open: which one, and Cancel. A small card at the top,
// so that the question of the program itself ("Save changes?") stays in reach.
PanelWindow {
    id: root
    readonly property string verb: ({ logout: Translation.tr("Log out"), restart: Translation.tr("Restart"), firmware: Translation.tr("Restart"), shutdown: Translation.tr("Shut down") })[EndSession.action] ?? ""
    readonly property string names: {
        const n = EndSession.blockers.map(b => b.name);
        return n.length > 3 ? Translation.tr("%1 and %2 more").arg(n.slice(0, 2).join(", ")).arg(n.length - 2) : n.join(", ");
    }
    screen: ActiveScreen.screen
    color: "transparent"
    exclusionMode: ExclusionMode.Normal
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell:leaving"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
    anchors.top: true
    margins.top: Appearance.spacing.m
    implicitWidth: 460
    // the 300 ms count from the moment the card is on the screen, and again when it names something else
    function hold() { anyway.hold(); cancel.hold(); }
    onBackingWindowVisibleChanged: root.hold()
    Connections {
        target: EndSession
        function onUnknownChanged() { root.hold(); }
    }
    onNamesChanged: root.hold()
    implicitHeight: column.implicitHeight + 2 * Appearance.spacing.l

    Rectangle {
        anchors.fill: parent
        radius: Appearance.rounding.normal
        color: Appearance.m3colors.m3surfaceContainerHigh
        border.width: 1
        border.color: Appearance.colors.colOutlineVariant

        ColumnLayout {
            id: column
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: Appearance.spacing.l }
            spacing: Appearance.spacing.m
            StyledText {
                Layout.fillWidth: true
                Accessible.role: Accessible.AlertMessage
                Accessible.name: text
                text: EndSession.installing ? Translation.tr("Programs are being installed") : EndSession.unknown ? Translation.tr("Is everything saved?")
                    : EndSession.blockers.length === 1 ? Translation.tr("%1 is still open").arg(root.names) : Translation.tr("Still open: %1").arg(root.names)
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                font.family: Appearance.font.family.title
                font.pixelSize: Appearance.font.pixelSize.large
                color: Appearance.colors.colOnLayer0
            }
            StyledText {
                Layout.fillWidth: true
                text: EndSession.installing ? Translation.tr("Stopping now can break the system. It goes on by itself when they are finished.")
                    : EndSession.unknown ? Translation.tr("The desktop does not say which programs are open. Look at them yourself before you go on.")
                    : Translation.tr("Save your work there. It goes on by itself as soon as everything is closed.")
                wrapMode: Text.Wrap
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colSubtext
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: Appearance.spacing.s
                Item { Layout.fillWidth: true }
                SettingsButton {
                    visible: !EndSession.installing
                    label: EndSession.unknown && EndSession.blockers.length === 0 ? Translation.tr("%1 now").arg(root.verb) : Translation.tr("%1 without saving").arg(root.verb)
                    id: anyway
                    question: true
                    destructive: true
                    onClicked: EndSession.anyway()
                }
                SettingsButton {
                    id: cancel
                    question: true
                    focus: true
                    label: Translation.tr("Cancel")
                    suggested: true
                    onClicked: EndSession.cancel()
                }
            }
        }
    }
}
