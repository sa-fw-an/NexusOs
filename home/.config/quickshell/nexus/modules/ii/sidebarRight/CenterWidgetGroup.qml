import qs.modules.common
import qs.modules.ii.sidebarRight.notifications
import QtQuick
import QtQuick.Controls

Rectangle {
    id: root
    radius: Appearance.rounding.normal
    color: Appearance.colors.colLayer1

    NotificationList {
        anchors.fill: parent
        anchors.margins: Appearance.spacing.xs
    }
}
