import QtQuick
import QtQuick.Layouts
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

/**
 * NexusOS lock screen: the glance row under the clock's "Locked" pill, one line of chips in its style.
 *   weather · notifications (count only unless lock.widgets.notificationContent) · who is
 *   connected (Remote Desktop / SSH)
 * Every chip is optional (Config lock.widgets.*), every source is event driven except RemoteSessions
 * (10 s `ss` while locked). The date is not repeated: the clock already shows it.
 *   fake: preview data ({ weather: {temp, icon, text}, notifications: n, rdp: n, ssh: n, notifs: [] })
 */
Item {
    id: root

    property var fake: null
    property bool full: true // false on screens without the password UI: only the privacy chip

    readonly property var w: Config.options.lock.widgets

    // weather: the shell's Weather service and its one condition table (Weather.condition: kind,
    // icon with sun/moon by sunrise/sunset, text). Nothing is shown until it has data.
    readonly property bool weatherOk: typeof Weather.data?.lastRefresh === "string" && Weather.data.lastRefresh.length > 0
    readonly property var weather: root.fake?.weather ?? (root.weatherOk
        ? { temp: Weather.data.temp, icon: Weather.condition.icon, text: Weather.condition.text } : null)
    // the waiting (unread) ones, as the setting says ("how many notifications are waiting"), not the 7-day history;
    // macOS / GNOME list only what came in unseen. Muted apps are not counted (Notifications.unread skips them too).
    readonly property int notifCount: root.fake?.notifications ?? Notifications.unread
    readonly property var notifs: root.fake?.notifs ?? (Notifications.unread > 0
        ? Notifications.list.filter(n => n && n.counted && !Notifications.isMuted(n.appName)).slice(-Math.min(3, Notifications.unread)).reverse() : [])
    readonly property int rdp: root.fake?.rdp ?? RemoteSessions.rdp
    readonly property int ssh: root.fake?.ssh ?? RemoteSessions.ssh

    readonly property string remoteText: {
        const parts = [];
        if (root.rdp > 0) parts.push(Translation.tr("Remote desktop connected"));
        if (root.ssh > 0) parts.push(root.ssh === 1 ? Translation.tr("SSH session active") : Translation.tr("%1 SSH sessions").arg(root.ssh));
        return parts.join(" · ");
    }

    implicitWidth: column.implicitWidth
    implicitHeight: column.implicitHeight

    Column {
        id: column
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: Appearance.spacing.m

        Row {
            id: chips
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: Appearance.spacing.s

            Chip {
                shown: root.full && (root.w?.weather ?? true) && root.weather !== null
                icon: root.weather?.icon ?? "cloud"
                label: root.weather ? `${root.weather.temp} · ${root.weather.text}` : ""
            }
            Chip {
                shown: root.full && (root.w?.notifications ?? true) && root.notifCount > 0
                icon: "notifications"
                label: root.notifCount === 1 ? Translation.tr("1 notification") : Translation.tr("%1 notifications").arg(root.notifCount)
            }
            Chip {
                shown: (root.w?.remoteSessions ?? true) && root.remoteText.length > 0
                icon: root.rdp > 0 ? "connected_tv" : "terminal"
                label: root.remoteText
                maxWidth: 460 // who is connected is read in full
                tone: "tertiary"
            }
        }

        // optional: the latest notifications, one line each (off by default: privacy)
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: root.full && (root.w?.notifications ?? true) && (root.w?.notificationContent ?? false) && root.notifs.length > 0
            width: 368
            height: notifColumn.implicitHeight + 16
            radius: Appearance.style.radius(16)
            color: Appearance.m3colors.m3surfaceContainer
            border.width: 1
            border.color: ColorUtils.transparentize(Appearance.colors.colOnSurface, 0.9)
            Column {
                id: notifColumn
                anchors {
                    left: parent.left
                    right: parent.right
                    verticalCenter: parent.verticalCenter
                    leftMargin: Appearance.spacing.l
                    rightMargin: Appearance.spacing.l
                }
                spacing: Appearance.spacing.xs
                Repeater {
                    model: root.notifs
                    delegate: Row {
                        required property var modelData
                        width: notifColumn.width
                        spacing: Appearance.spacing.s
                        StyledText { // (caelestia lock NotifDock: fixed app column + elided text)
                            id: app
                            width: Math.min(implicitWidth, 120)
                            elide: Text.ElideRight
                            text: modelData?.appName || Translation.tr("Notification")
                            textFormat: Text.PlainText
                            font.pixelSize: Appearance.font.pixelSize.smallie
                            font.weight: Font.Medium
                            color: Appearance.colors.colOnSurface
                        }
                        StyledText {
                            width: Math.max(0, parent.width - app.width - 8)
                            text: modelData?.summary ?? ""
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            font.pixelSize: Appearance.font.pixelSize.smallie
                            color: Appearance.colors.colOnSurfaceVariant
                        }
                    }
                }
            }
        }
    }

    // Same look as the desktop clock's "Locked" pill: tonal, radius 12, icon + text, soft raised text
    component Chip: Rectangle {
        id: chip
        property bool shown: true
        property string icon
        property string label
        property string tone: "neutral" // neutral | secondary | tertiary
        property real maxWidth: 260 // the label elides past it
        readonly property color fg: tone === "secondary" ? Appearance.colors.colOnSecondaryContainer
            : tone === "tertiary" ? Appearance.colors.colOnTertiaryContainer : Appearance.colors.colOnSurface
        visible: shown
        implicitHeight: 32
        implicitWidth: Math.min(chipRow.implicitWidth + 24, maxWidth)
        radius: Appearance.rounding.small
        color: tone === "secondary" ? Appearance.colors.colSecondaryContainer
            : tone === "tertiary" ? Appearance.colors.colTertiaryContainer : Appearance.m3colors.m3surfaceContainer
        Row {
            id: chipRow
            anchors.centerIn: parent
            spacing: Appearance.spacing.s
            MaterialSymbol {
                anchors.verticalCenter: parent.verticalCenter
                text: chip.icon
                iconSize: 20
                fill: 1
                color: chip.fg
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, chip.maxWidth - 24 - 28)
                elide: Text.ElideRight
                text: chip.label
                font.pixelSize: Appearance.font.pixelSize.normal
                color: chip.fg
            }
        }
    }
}
