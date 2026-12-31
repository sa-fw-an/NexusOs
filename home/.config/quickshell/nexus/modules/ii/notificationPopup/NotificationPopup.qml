import qs
import qs.modules.common
import qs.modules.common.motion
import qs.modules.common.widgets
import qs.modules.common.widgets.notifications
import qs.services
import qs.services.dashboard
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland

/**
 * NexusOS notification popups (clock language), under the bar on the active screen.
 *
 * Only notifications that need more than a glance pop up here (actions, an image, urgent, or progress:
 * Notifications.wantsPopup); everything else is a short capsule on the Dynamic Island
 * (Notifications.glance). Grouped by app (the newest card, the others stacked behind it, "N more"
 * expands the group); at most 3 groups at once, then a "+N" chip shows the rest.
 * Hidden while locked, in Do Not Disturb and in Focus mode (Notifications.silent).
 */
Scope {
    id: notificationPopup

    PanelWindow {
        id: root
        // RTL languages mirror the layout (omarchy recoverykey/Panel.qml pattern)
        Binding { target: root.contentItem; property: "LayoutMirroring.enabled"; value: Translation.rightToLeft }
        Binding { target: root.contentItem; property: "LayoutMirroring.childrenInherit"; value: true }
        // an urgent notification still shows in Do Not Disturb (Notifications.inhibitedFor)
        visible: Notifications.popupList.length > 0 && !GlobalStates.screenLocked && (!Notifications.silent || Notifications.hasCriticalPopup)
        // the primary display (Settings → Displays) if it is connected, except while the user
        // is on a Remote Desktop screen: then popups follow them (they can't see the laptop panel)
        screen: {
            const mon = Config.options?.notifications?.monitor;
            if ((mon?.enable ?? false) && !ActiveScreen.remote) {
                const primary = Quickshell.screens.find(s => s.name === mon.name);
                if (primary) return primary;
            }
            return ActiveScreen.screen;
        }

        WlrLayershell.namespace: "quickshell:notificationPopup"
        WlrLayershell.layer: WlrLayer.Overlay
        exclusiveZone: 0          // placed below the bar's exclusive zone

        anchors { top: true; right: true; bottom: true }
        mask: Region { item: stack }
        color: "transparent"
        implicitWidth: Appearance.sizes.notificationPopupWidth + 16

        readonly property int maxGroups: 3
        property bool showAll: false
        property var expanded: ({})       // appName -> true: show every card of that app
        onVisibleChanged: if (!visible) { showAll = false; expanded = {}; }

        readonly property var groupKeys: Notifications.popupAppNameList
        // the card being replied to keeps its place and its delegate (with the text typed so far) when more arrive
        property string replyEntry: ""
        readonly property string replyKey: replyEntry.split("|").slice(2).join("|")
        Connections {
            target: Notifications
            function onReplyingIdChanged() {
                root.replyEntry = Notifications.replyingId === -1 ? "" : root.entries.find(e => e.startsWith(`${Notifications.replyingId}|`)) ?? "";
            }
        }
        readonly property var shownKeys: {
            if (showAll) return groupKeys;
            const top = groupKeys.slice(0, maxGroups);
            return replyEntry === "" || top.includes(replyKey) || !groupKeys.includes(replyKey) ? top : top.slice(0, maxGroups - 1).concat([replyKey]);
        }
        // the keyboard, only while replying; the focus grab gives it back on a click elsewhere (as in CaptureBar.qml)
        WlrLayershell.keyboardFocus: Notifications.replyFocus && visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        property bool grabArmed: false
        Timer { interval: 120; running: Notifications.replyFocus && root.visible; onTriggered: root.grabArmed = true }
        HyprlandFocusGrab {
            id: replyGrab
            property bool begun: false // the on-screen keyboard joins later, as in GlobalFocusGrab
            onActiveChanged: Qt.callLater(() => { if (replyGrab) replyGrab.begun = replyGrab.active; })
            windows: begun && GlobalFocusGrab.keyboard ? [root, GlobalFocusGrab.keyboard] : [root]
            active: Notifications.replyFocus && root.visible && root.grabArmed
            onCleared: Notifications.replyFocus = false
        }
        Connections {
            target: Notifications
            function onReplyFocusChanged() { if (!Notifications.replyFocus) root.grabArmed = false; }
        }
        // an expanded group shows its 5 newest cards; the rest count into "N more"
        readonly property int maxExpanded: 5
        readonly property int hiddenCount: groupKeys.filter(k => !shownKeys.includes(k))
            .reduce((n, k) => n + (Notifications.popupGroupsByAppName[k]?.notifications.length ?? 0), 0)
            + shownKeys.reduce((n, k) => n + (expanded[k] ? Math.max(0, (Notifications.popupGroupsByAppName[k]?.notifications.length ?? 0) - maxExpanded) : 0), 0)

        // one entry per card: the newest of each group, or every card of an expanded group
        readonly property var entries: {
            const out = [];
            for (const k of shownKeys) {
                const g = Notifications.popupGroupsByAppName[k];
                if (!g) continue;
                let ns = g.notifications.slice().sort((a, b) => b.time - a.time);
                if (replyEntry !== "" && k === replyKey) {
                    out.push(replyEntry);
                    const id = parseInt(replyEntry), stacked = parseInt(replyEntry.split("|")[1]);
                    // the ones already behind it stay counted on its chip; newer ones get their own card
                    const at = ns.find(n => n.notificationId === id)?.time ?? 0;
                    ns = ns.filter(n => n.notificationId !== id && (stacked === 0 || n.time > at));
                    if (ns.length === 0) continue;
                }
                // "id|stack|app" strings: a changed stack count re-creates the card (it pops again)
                if (expanded[k]) ns.slice(0, root.maxExpanded).forEach(n => out.push(`${n.notificationId}|0|${k}`));
                else out.push(`${ns[0].notificationId}|${ns.length - 1}|${k}`);
            }
            return out;
        }
        function notifById(id) { return Notifications.popupList.find(n => n?.notificationId === id) ?? null; }

        Column {
            id: stack
            anchors.right: parent.right
            anchors.rightMargin: Appearance.spacing.m
            y: 8
            width: Appearance.sizes.notificationPopupWidth - 8
            spacing: Appearance.spacing.s

            // stacking: the cards below glide to their new slot, instant with reduce motion
            move: Transition { enabled: !Appearance.reduceMotion; Anim { property: "y"; type: Anim.EmphasizedDecel; baseDuration: 220 } }

            Repeater {
                model: ScriptModel { values: root.entries }
                delegate: NotificationCard {
                    required property string modelData
                    readonly property var parts: modelData.split("|")
                    width: stack.width
                    popup: true
                    notif: root.notifById(parseInt(parts[0]))
                    stackCount: parseInt(parts[1])
                    visible: notif !== null
                    onStackClicked: { const e = Object.assign({}, root.expanded); e[parts.slice(2).join("|")] = true; root.expanded = e; }
                }
            }

            // "+N": more groups than fit
            Rectangle {
                visible: root.hiddenCount > 0
                anchors.right: parent.right
                height: Appearance.sizes.controlHeight - 2
                width: moreLabel.implicitWidth + 28
                radius: Appearance.rounding.verysmall // a Settings button, not a pill
                color: moreMouse.containsPress ? Appearance.colors.colSecondaryContainerActive : moreMouse.containsMouse ? Appearance.colors.colSecondaryContainerHover : Appearance.colors.colSecondaryContainer
                border.width: 1
                border.color: Appearance.colors.colCardBorder
                Accessible.role: Accessible.Button
                Accessible.name: moreLabel.text
                Accessible.onPressAction: Dashboard.showNotifications(root.screen?.name ?? "")
                StyledText {
                    id: moreLabel
                    anchors.centerIn: parent
                    text: Translation.tr("%1 more").arg(root.hiddenCount)
                    font.pixelSize: Appearance.font.pixelSize.smallie
                    font.weight: Font.DemiBold
                    color: Appearance.colors.colOnSecondaryContainer
                }
                MouseArea {
                    id: moreMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    // macOS / GNOME: the rest live in the notification centre: opens the Dashboard's
                    // notifications on this screen instead of a column that grows past the screen's bottom
                    onClicked: Dashboard.showNotifications(root.screen?.name ?? "")
                }
                PopupToolTip {
                    extraVisibleCondition: moreMouse.containsMouse
                    anchorEdges: Edges.Bottom
                    text: Translation.tr("Show all in the notification centre")
                }
            }
        }
    }
}
