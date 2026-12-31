pragma ComponentBehavior: Bound
import qs.services
import qs.services.shapes
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.widgets.notifications
import qs.modules.common.widgets.surface
import QtQuick
import QtQuick.Layouts
import Quickshell

// Every notification in full, over the Overview's right column like the Wi-Fi / Bluetooth picker. Opened from the
// notification card (its title, "Show N more", "+N", or a row without an action of its own).
// After DankMaterialShell Modules/Notifications/Center/NotificationCenterPopout.qml (MIT; the list takes the height it
// needs) and GNOME Shell js/ui/calendar.js CalendarMessageList (full height, newest first). The cards are the shared ones.
Rectangle {
    id: root
    property int focusId: -1 // the entry to show unfolded, in view
    signal closed()
    radius: Appearance.rounding.card
    color: Appearance.m3colors.m3surfaceContainerLow // the panel surface: covers the column's cards
    clip: true
    MouseArea { anchors.fill: parent } // keeps clicks off the cards underneath

    readonly property var ids: Notifications.list.filter(n => !!n).sort((a, b) => b.time - a.time).map(n => `${n.notificationId}`)
    function byId(id) { return Notifications.list.find(n => n?.notificationId === id) ?? null; }
    function reveal() {
        const i = root.ids.indexOf(`${root.focusId}`);
        if (i >= 0) list.positionViewAtIndex(i, ListView.Contain);
    }
    Component.onCompleted: Qt.callLater(root.reveal)

    ColumnLayout {
        anchors.fill: parent
        spacing: Appearance.spacing.s

        SurfaceHeader {
            Layout.fillWidth: true
            leftPadding: 0
            rightPadding: 0
            title: root.ids.length > 0 ? Translation.tr("Notifications · %1").arg(root.ids.length) : Translation.tr("Notifications")
            leading: HeaderIconButton {
                icon: Translation.rightToLeft ? "arrow_forward" : "arrow_back"
                tooltip: Translation.tr("Back")
                onClicked: root.closed()
            }
            HeaderIconButton {
                visible: root.ids.length > 0
                icon: "clear_all"
                tooltip: Translation.tr("Clear all")
                onClicked: Notifications.discardAllNotifications()
            }
        }
        StyledListView {
            id: list
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: Appearance.spacing.s
            model: ScriptModel { values: root.ids }
            delegate: NotificationCard {
                required property string modelData
                width: ListView.view.width
                notif: root.byId(parseInt(modelData))
                expanded: parseInt(modelData) === root.focusId
            }
            Column { // nothing left: the same "all caught up" as the card
                anchors.centerIn: parent
                visible: root.ids.length === 0
                spacing: Appearance.spacing.s
                Item {
                    anchors.horizontalCenter: parent.horizontalCenter
                    implicitWidth: 52; implicitHeight: 52
                    MaterialShape { anchors.fill: parent; implicitSize: 52; shape: Shapes.of("good"); color: Appearance.colors.colSecondaryContainer }
                    MaterialSymbol { anchors.centerIn: parent; text: "done_all"; iconSize: 22; color: Appearance.colors.colOnSecondaryContainer }
                }
                StyledText { anchors.horizontalCenter: parent.horizontalCenter; text: Translation.tr("All caught up"); color: Appearance.colors.colOnSurfaceVariant; font.pixelSize: Appearance.font.pixelSize.smallie }
            }
        }
    }
}
