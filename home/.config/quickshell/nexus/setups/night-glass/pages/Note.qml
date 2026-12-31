// From iNiR by snowarch (https://github.com/snowarch/inir), GPL-3.0-only
// (families/nihil/today/TodayNotice.qml): one notification.
import QtQuick
import qs.services
import qs.modules.common
import qs.modules.common.themeicons
import qs.modules.common.widgets.states
import ".."

Rectangle {
    id: root
    required property var entry
    readonly property bool critical: parseInt(entry?.urgency ?? "1") >= 2
    readonly property string body: Notifications.plainBody(entry)
    readonly property bool opens: Array.from(entry?.actions ?? []).some(a => a.identifier === "default")
    readonly property var actions: Array.from(entry?.actions ?? []).filter(a => a.text && a.identifier !== "default")
    function open() { if (root.opens) Notifications.attemptInvokeAction(root.entry.notificationId, "default"); }
    function when(time) {
        const minutes = Math.floor((DateTime.now.getTime() - time) / 60000), then = new Date(time);
        return minutes < 1 ? Translation.tr("Now") : minutes < 60 ? Translation.tr("%1 min").arg(minutes)
            : then.toDateString() === DateTime.now.toDateString() ? Qt.locale().toString(then, Config.options?.time.format ?? "hh:mm") : Qt.locale().toString(then, "d MMM");
    }
    height: Math.max(60, words.height + 24)
    radius: Look.card
    color: area.hovered ? Look.fillHover : Look.fill
    HoverHandler { id: area }
    TapHandler { onTapped: root.open() }
    Rectangle {
        id: mark
        x: 12; y: 14
        width: 32; height: 32; radius: 16
        color: picture.status === Image.Ready ? "transparent" : Look.fillHover
        Image { id: picture; anchors.fill: parent; source: ThemeIcons.path(AppSearch.guessIcon(root.entry?.appIcon || root.entry?.appName || ""), true); sourceSize: Qt.size(64, 64); asynchronous: true }
        Icon { visible: picture.status !== Image.Ready; anchors.centerIn: parent; text: "bell"; size: 16 }
    }
    Column {
        id: words
        x: 54
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width - x - 14
        spacing: 1
        Item {
            width: parent.width; height: title.height
            Words { id: title; width: parent.width - time.width - 8; text: root.entry?.summary || root.entry?.appName || ""; size: 13; font.weight: Font.DemiBold; color: root.critical ? Look.danger : Look.ink }
            Words { id: time; anchors.right: parent.right; visible: !area.hovered; text: root.when(root.entry?.time ?? Date.now()); size: 12; color: Look.third }
        }
        Words { visible: text !== ""; width: parent.width - 20; text: root.body; size: 12.5; color: Look.second; wrapMode: Text.Wrap; maximumLineCount: 2 }
        Item { visible: buttons.visible; width: 1; height: 5 }
        Flow {
            id: buttons
            visible: root.actions.length > 0
            width: parent.width
            spacing: 6
            Repeater {
                model: root.actions
                Key { required property var modelData; width: Math.min(implicitWidth, buttons.width); height: 28; clip: true; text: modelData.text; onPressed: Notifications.attemptInvokeAction(root.entry.notificationId, modelData.identifier) }
            }
        }
    }
    Key { visible: area.hovered; anchors { right: parent.right; rightMargin: 6; top: parent.top; topMargin: 6 } width: 26; height: 26; bare: true; icon: "close"; iconSize: 14; name: Translation.tr("Dismiss"); onPressed: Notifications.discardNotification(root.entry.notificationId) }
    activeFocusOnTab: true
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Delete) Notifications.discardNotification(root.entry.notificationId);
        else if ([Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(event.key) && root.opens) root.open();
        else return;
        event.accepted = true;
    }
    FocusRing { show: root.activeFocus }
    Accessible.role: Accessible.Button
    Accessible.name: entry?.summary ?? ""
    Accessible.description: body
}
