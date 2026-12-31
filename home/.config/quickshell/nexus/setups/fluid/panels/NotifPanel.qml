pragma ComponentBehavior: Bound
import qs
import qs.services
import qs.services.dashboard
import qs.modules.common
import qs.modules.common.motion
import qs.modules.common.widgets
import qs.modules.common.widgets.notifications
import qs.modules.common.widgets.states
import QtQuick
import Quickshell
import Quickshell.Hyprland

// Notifications in the top right corner: the shape grows with the cards on it. The cards, their grouping by app and the
// replies are the shared ones (modules/ii/notificationPopup).
Item {
    id: root
    required property var window
    required property string screenName
    property real maxHeight: 900
    property matrix4x4 matrix
    readonly property bool here: {
        const mon = Config.options?.notifications?.monitor;
        const fixed = (mon?.enable ?? false) && !ActiveScreen.remote && Quickshell.screens.some(s => s.name === mon.name);
        return (fixed ? mon.name : ActiveScreen.name) === root.screenName;
    }
    readonly property bool active: root.here && Notifications.popupList.length > 0 && !GlobalStates.screenLocked && (!Notifications.silent || Notifications.hasCriticalPopup)
    readonly property bool replying: root.active && Notifications.replyFocus
    readonly property bool shown: root.height > 0.5
    readonly property int maxGroups: 3
    readonly property int maxExpanded: 5
    property var expanded: ({}) // app name -> true: every card of that app
    onActiveChanged: if (!root.active) root.expanded = {}

    transform: Matrix4x4 { matrix: root.matrix }
    width: Appearance.room(430)
    height: root.active ? Math.min(root.maxHeight, stack.implicitHeight + 30) : 0
    clip: true
    visible: root.shown
    Behavior on height { Anim { type: Anim.DefaultSpatial } }

    readonly property var groupKeys: Notifications.popupAppNameList
    property string replyEntry: "" // the card being answered keeps its place, and the text typed so far
    readonly property string replyKey: root.replyEntry.split("|").slice(2).join("|")
    Connections {
        target: Notifications
        function onReplyingIdChanged() {
            root.replyEntry = Notifications.replyingId === -1 ? "" : root.entries.find(e => e.startsWith(`${Notifications.replyingId}|`)) ?? "";
        }
    }
    readonly property var shownKeys: {
        const top = root.groupKeys.slice(0, root.maxGroups);
        return root.replyEntry === "" || top.includes(root.replyKey) || !root.groupKeys.includes(root.replyKey) ? top : top.slice(0, root.maxGroups - 1).concat([root.replyKey]);
    }
    readonly property int hiddenCount: {
        const size = k => Notifications.popupGroupsByAppName[k]?.notifications.length ?? 0;
        return root.groupKeys.filter(k => !root.shownKeys.includes(k)).reduce((n, k) => n + size(k), 0)
            + root.shownKeys.reduce((n, k) => n + (root.expanded[k] ? Math.max(0, size(k) - root.maxExpanded) : 0), 0);
    }
    // one entry per card, "id|how many behind it|app": the newest of each app, or all of an expanded one
    readonly property var entries: {
        const out = [];
        for (const k of root.shownKeys) {
            const group = Notifications.popupGroupsByAppName[k];
            if (!group) continue;
            let list = group.notifications.slice().sort((a, b) => b.time - a.time);
            if (root.replyEntry !== "" && k === root.replyKey) {
                out.push(root.replyEntry);
                const id = parseInt(root.replyEntry), behind = parseInt(root.replyEntry.split("|")[1]);
                const at = list.find(n => n.notificationId === id)?.time ?? 0;
                list = list.filter(n => n.notificationId !== id && (behind === 0 || n.time > at));
                if (list.length === 0) continue;
            }
            if (root.expanded[k]) list.slice(0, root.maxExpanded).forEach(n => out.push(`${n.notificationId}|0|${k}`));
            else out.push(`${list[0].notificationId}|${list.length - 1}|${k}`);
        }
        return out;
    }

    // the keyboard goes to a reply field, and back on a click elsewhere
    property bool grabArmed: false
    Timer { interval: 120; running: root.replying; onTriggered: root.grabArmed = true }
    onReplyingChanged: if (!root.replying) root.grabArmed = false
    HyprlandFocusGrab {
        id: grab
        property bool begun: false // the on-screen keyboard joins later, as in GlobalFocusGrab
        onActiveChanged: Qt.callLater(() => { if (grab) grab.begun = grab.active; })
        windows: grab.begun && GlobalFocusGrab.keyboard ? [root.window, GlobalFocusGrab.keyboard] : [root.window]
        active: root.replying && root.grabArmed
        onCleared: Notifications.replyFocus = false
    }

    Flickable { // opened stacks can be taller than the screen
        anchors.fill: parent
        contentHeight: stack.implicitHeight + 30
        interactive: contentHeight > root.maxHeight
        boundsBehavior: Flickable.StopAtBounds
        onContentHeightChanged: returnToBounds()
        Column {
            id: stack
            x: 15
            y: 15
            width: root.width - 30
            spacing: 10
            move: Transition { Anim { property: "y"; type: Anim.DefaultSpatial } }
            Repeater {
                model: ScriptModel { values: root.entries }
                NotificationCard {
                    id: card
                    required property string modelData
                    readonly property var parts: card.modelData.split("|")
                    width: stack.width
                    popup: true
                    notif: Notifications.popupList.find(n => n?.notificationId === parseInt(card.parts[0])) ?? null
                    stackCount: parseInt(card.parts[1])
                    visible: notif !== null
                    onStackClicked: root.expanded = Object.assign({}, root.expanded, { [card.parts.slice(2).join("|")]: true })
                }
            }
            Rectangle {
                visible: root.hiddenCount > 0
                anchors.right: parent.right
                width: more.implicitWidth + 28
                height: Appearance.room(30)
                radius: height / 2
                color: Appearance.m3colors.m3secondaryContainer
                StyledText { id: more; anchors.centerIn: parent; text: Translation.tr("%1 more").arg(root.hiddenCount); font.pixelSize: Appearance.px(13); color: Appearance.m3colors.m3onSecondaryContainer }
                HoverLayer { hovered: moreMouse.containsMouse; pressed: moreMouse.pressed }
                MouseArea { id: moreMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Dashboard.showNotifications(root.screenName) }
            }
        }
    }
}
