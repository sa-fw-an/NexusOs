import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.widgets.notifications
import qs.services
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell

Item {
    id: root

    ListView { // the shared notification card (popup / Dashboard), not the legacy end-4 stack
        id: listview
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: statusRow.top
        anchors.bottomMargin: Appearance.spacing.xs
        clip: true
        spacing: Appearance.spacing.s
        model: ScriptModel { values: Notifications.list.filter(n => !!n).reverse() } // a new one does not send the list back to the top
        delegate: NotificationCard {
            required property var modelData
            width: ListView.view.width
            notif: modelData
        }
    }

    // Placeholder when list is empty
    PagePlaceholder {
        shown: Notifications.list.length === 0
        icon: "notifications_active"
        description: Translation.tr("Nothing")
        shape: MaterialShape.Shape.Ghostish
        descriptionHorizontalAlignment: Text.AlignHCenter
    }

    ButtonGroup {
        id: statusRow
        anchors {
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }

        NotificationStatusButton {
            Layout.fillWidth: false
            buttonIcon: "notifications_paused"
            toggled: Notifications.silent
            onClicked: () => {
                Notifications.silent = !Notifications.silent;
            }
        }
        NotificationStatusButton {
            enabled: false
            Layout.fillWidth: true
            buttonText: Translation.tr("%1 notifications").arg(Notifications.list.length)
        }
        NotificationStatusButton {
            Layout.fillWidth: false
            buttonIcon: "clear_all"
            onClicked: () => {
                Notifications.discardAllNotifications()
            }
        }
    }
}