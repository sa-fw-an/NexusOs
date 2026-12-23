import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.widgets.surface
import QtQuick
import QtQuick.Layouts

// The reply line of a notification card (Noctalia notification_toast.cpp inlineReplyRow, MIT): Enter or the button
// sends, Esc cancels. The popup window takes the keyboard only while Notifications.replyFocus is on.
RowLayout {
    id: root
    property var notif: null
    spacing: Appearance.spacing.xs
    function send() {
        if (field.text.trim() !== "") Notifications.sendReply(root.notif?.notificationId ?? -1, field.text);
    }
    Component.onCompleted: field.forceActiveFocus()
    Connections {
        target: Notifications
        function onReplyFocusChanged() {
            if (Notifications.replyFocus) field.forceActiveFocus();
            else if (field.text.trim() === "") Notifications.endReply(); // clicked elsewhere with nothing written; a draft stays
        }
    }
    SettingsTextField {
        id: field
        objectName: "replyField"
        Layout.fillWidth: true
        placeholderText: root.notif?.replyPlaceholder ?? ""
        maximumLength: 4000
        onAccepted: root.send()
        onPressed: Notifications.replyFocus = true
        Keys.onEscapePressed: Notifications.endReply()
    }
    HeaderIconButton {
        icon: "send"
        tooltip: Translation.tr("Send")
        enabled: field.text.trim() !== ""
        opacity: enabled ? 1 : 0.4
        iconColor: Appearance.colors.colPrimary
        onClicked: root.send()
    }
    HeaderIconButton {
        icon: "close"
        tooltip: Translation.tr("Cancel")
        onClicked: Notifications.endReply()
    }
}
