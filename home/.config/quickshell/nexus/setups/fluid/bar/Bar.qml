// From caelestia-dots/shell, modules/bar/Bar.qml and modules/bar/components (GPL-3.0).
pragma ComponentBehavior: Bound
import qs
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.motion
import qs.modules.common.widgets
import qs.modules.common.widgets.states
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.SystemTray
import Quickshell.Widgets
import "."

Item {
    id: root
    required property var frame
    required property ShellScreen screen
    required property HyprlandMonitor monitor
    required property Item popout
    readonly property alias trayShown: tray.shown
    readonly property var brightness: Brightness.getMonitorForScreen(root.screen)

    // the popout of what is under the pointer
    function pointerAt(y: real): void {
        for (const group of [status, tray]) {
            const p = root.mapToItem(group, 0, y).y;
            if (p < 0 || p > group.height) continue;
            const item = group.entryAt(p);
            if (!item) break;
            root.popout.show(item.popout, item.mapToItem(root, 0, item.height / 2).y, item.trayItem ?? null);
            return;
        }
        root.popout.leave();
    }

    MouseArea { // wheel: desktops over their pill, else volume in the upper half and brightness in the lower
        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        onWheel: event => {
            if (event.y > workspaces.y && event.y < workspaces.y + workspaces.height) {
                const n = ScrollUtils.steps("desktops", "", event) * (ScrollUtils.natural(event) ? -1 : 1);
                for (let i = 0; i < Math.abs(n); i++) Hyprland.dispatch(`function() NXG.step(${n > 0 ? -1 : 1}) end`);
            } else if (event.y < root.height / 2) {
                const n = ScrollUtils.amounts("volume", event, 50);
                for (let i = 0; i < Math.abs(n); i++) n > 0 ? Audio.incrementVolume() : Audio.decrementVolume();
            } else if (root.brightness?.available) {
                const n = ScrollUtils.amounts("brightness", event, 50);
                if (n !== 0) root.brightness.setBrightness(root.brightness.brightness + n * 0.05);
            }
        }
    }

    BarButton { // logo: the launcher
        id: logo
        anchors.horizontalCenter: parent.horizontalCenter
        y: 12
        name: Translation.tr("Search")
        onClicked: Quickshell.execDetached(["qs", "-c", "spotlight", "ipc", "call", "spotlight", "toggle"])
        CustomIcon {
            anchors.centerIn: parent
            width: 18; height: 18
            source: SystemInfo.distroIcon
            colorize: true
            color: Appearance.m3colors.m3tertiary
        }
    }
    Workspaces {
        id: workspaces
        anchors.horizontalCenter: parent.horizontalCenter
        y: 50
        monitor: root.monitor
        maxHeight: root.height * 0.45
    }
    ActiveWindow {
        id: activeWindow
        readonly property real from: workspaces.y + workspaces.height + 16
        readonly property real to: lower.y - 16
        anchors.horizontalCenter: parent.horizontalCenter
        monitor: root.monitor
        maxHeight: Math.max(0, Math.min(to - from, 420))
        visible: maxHeight > 60
        y: Math.max(from, Math.min(to - height, (root.height - height) / 2 - 60))
    }

    Column {
        id: lower
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 12
        anchors.horizontalCenter: parent.horizontalCenter
        width: 40
        spacing: 12
        move: Transition { Anim { property: "y" } }

        Column { // tray: a click as the app wants it, its menu flows out on hover
            id: tray
            width: parent.width
            spacing: 9
            visible: items.count > 0
            // places; with more icons the last one opens the list of the others. Fewer on a low screen, where they would lie on the desktops
            readonly property real room: root.height - workspaces.y - workspaces.implicitHeight - 4 - clock.height - status.height - power.height - 3 * lower.spacing - lower.anchors.bottomMargin
            readonly property int most: Math.max(1, Math.min(8, Math.floor((room + spacing) / (20 + spacing))))
            readonly property var all: TrayService.pinnedItems.concat(TrayService.unpinnedItems)
            readonly property int shown: all.length > most ? most - 1 : all.length
            function entryAt(y: real): Item { return childAt(width / 2, y); }
            Repeater {
                id: items
                model: ScriptModel { values: tray.all.slice(0, tray.shown) }
                Item {
                    id: entry
                    required property SystemTrayItem modelData
                    readonly property string popout: entry.modelData.hasMenu ? "tray" : ""
                    readonly property SystemTrayItem trayItem: entry.modelData
                    width: 40; height: 20
                    IconImage { anchors.centerIn: parent; implicitSize: 20; source: entry.modelData.icon; mipmap: true }
                    HoverLayer { anchors.margins: -4; anchors.leftMargin: 6; anchors.rightMargin: 6; radius: 14; hovered: entryMouse.containsMouse; pressed: entryMouse.pressed }
                    MouseArea {
                        id: entryMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                        onClicked: event => {
                            if (event.button === Qt.MiddleButton) entry.modelData.secondaryActivate();
                            else if (!entry.modelData.onlyMenu) entry.modelData.activate();
                        }
                        property real turned: 0
                        onWheel: event => { // as in SysTrayItem.qml
                            turned += event.angleDelta.y;
                            const steps = Math.trunc(turned / 120);
                            turned -= steps * 120;
                            if (steps !== 0) entry.modelData.scroll(steps, false);
                        }
                        Accessible.role: Accessible.Button
                        Accessible.name: entry.modelData.title || entry.modelData.id
                        Accessible.onPressAction: entry.modelData.activate()
                    }
                }
            }
            Item {
                readonly property string popout: "more"
                visible: tray.all.length > tray.shown
                width: 40; height: 20
                MaterialSymbol { anchors.centerIn: parent; text: "more_horiz"; iconSize: 20; color: Appearance.m3colors.m3secondary }
                Accessible.role: Accessible.Button
                Accessible.name: Translation.tr("%1 more").arg(tray.all.length - tray.shown)
            }
        }

        BarButton { // clock: the dashboard
            id: clock
            width: 40
            height: clockColumn.implicitHeight + 8
            name: Translation.tr("Dashboard")
            onClicked: root.frame.toggleDash(root.screen.name, "home")
            Column {
                id: clockColumn
                anchors.centerIn: parent
                spacing: 3
                MaterialSymbol { anchors.horizontalCenter: parent.horizontalCenter; text: "calendar_month"; iconSize: 19; color: Appearance.m3colors.m3tertiary }
                Repeater {
                    model: DateTime.showSeconds ? 3 : 2
                    StyledText {
                        required property int index
                        readonly property int number: index === 0 ? DateTime.hours : index === 1 ? DateTime.minutes : DateTime.now.getSeconds()
                        readonly property bool twelve: /ap/i.test(Config.options.time.format)
                        anchors.horizontalCenter: parent?.horizontalCenter
                        text: String(index === 0 && twelve ? number % 12 || 12 : number).padStart(2, "0")
                        font.family: Appearance.font.family.monospace
                        font.pixelSize: Math.min(22, Appearance.px(16))
                        color: Appearance.m3colors.m3tertiary
                    }
                }
            }
        }

        Rectangle { // sound, network, Bluetooth, battery
            id: status
            width: 40
            height: statusColumn.implicitHeight + 20
            radius: 20
            color: Appearance.m3colors.m3surfaceContainer
            function entryAt(y: real): Item { return statusColumn.childAt(statusColumn.width / 2, y - statusColumn.y); }
            Column {
                id: statusColumn
                width: parent.width
                y: 6
                StatusIcon {
                    visible: Recording.active
                    symbol: "stop_circle"
                    color: Appearance.m3colors.m3error
                    onClicked: Recording.stop()
                    Accessible.role: Accessible.Button
                    Accessible.name: Translation.tr("Stop recording")
                }
                StatusIcon {
                    visible: ScreenShare.shown
                    symbol: "screen_share"
                    color: Appearance.m3colors.m3error
                    onClicked: ScreenShare.ask()
                    Accessible.role: Accessible.Button
                    Accessible.name: ScreenShare.line
                }
                StatusIcon {
                    visible: Updates.count > 0
                    symbol: "system_update_alt"
                    onClicked: Quickshell.execDetached(["qs", "-c", "nexus", "ipc", "call", "settings", "open", "Updates"])
                    Accessible.role: Accessible.Button
                    Accessible.name: Updates.count === 1 ? Translation.tr("1 update available") : Translation.tr("%1 updates available").arg(Updates.count)
                }
                StatusIcon {
                    popout: ""
                    visible: HyprlandXkb.layoutCodes.length > 1
                    symbol: ""
                    label: HyprlandXkb.currentLayoutCode
                    name: HyprlandXkb.currentLayoutName
                }
                StatusIcon {
                    popout: "audio"
                    readonly property bool muted: Audio.sink?.audio?.muted ?? false
                    symbol: muted ? "volume_off" : Audio.value <= 0 ? "volume_mute" : Audio.value < 0.5 ? "volume_down" : "volume_up"
                    name: Translation.tr("Volume")
                    onClicked: Audio.toggleMute()
                }
                StatusIcon {
                    popout: "audio"
                    visible: Audio.mic?.muted ?? false
                    symbol: "mic_off"
                    name: Translation.tr("Microphone")
                    onClicked: Audio.toggleMicMute()
                }
                StatusIcon { popout: "wifi"; symbol: Network.materialSymbol; name: Translation.tr("Wi-Fi") }
                StatusIcon {
                    popout: "bt"
                    name: Translation.tr("Bluetooth")
                    visible: BluetoothStatus.available
                    symbol: BluetoothStatus.connected ? "bluetooth_connected" : BluetoothStatus.enabled ? "bluetooth" : "bluetooth_disabled"
                }
                StatusIcon {
                    popout: "battery"
                    name: Translation.tr("Battery")
                    symbol: !Battery.available ? "balance" : Battery.isCharging ? "battery_android_bolt" : Icons.getBatteryIcon(Math.round(Battery.percentage * 100))
                    color: Battery.isLowAndNotCharging ? Appearance.m3colors.m3error : Appearance.m3colors.m3secondary
                }
                StatusIcon {
                    popout: ""
                    visible: Notifications.silent
                    symbol: "notifications_off"
                    name: Translation.tr("Do not disturb")
                    onClicked: Notifications.silent = false
                }
            }
        }

        BarButton {
            id: power
            anchors.horizontalCenter: parent.horizontalCenter
            name: Translation.tr("Power")
            onClicked: root.frame.sessionScreen = root.frame.sessionScreen === root.screen.name ? "" : root.screen.name
            MaterialSymbol { anchors.centerIn: parent; text: "power_settings_new"; iconSize: 20; font.weight: Font.Bold; color: Appearance.m3colors.m3error }
        }
    }

    component BarButton: MouseArea {
        id: button
        property string name: ""
        width: 28; height: 28
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        Accessible.role: Accessible.Button
        Accessible.name: button.name
        Accessible.onPressAction: button.clicked(null)
        HoverLayer { radius: Math.min(width, height) / 2; hovered: button.containsMouse; pressed: button.pressed }
    }
    component StatusIcon: MouseArea {
        id: icon
        property string popout: ""
        property string name: ""
        property string symbol: ""
        property string label: ""
        property color color: Appearance.m3colors.m3secondary
        width: 40; height: 30
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        Accessible.role: Accessible.Button
        Accessible.name: icon.name
        Accessible.onPressAction: icon.clicked(null)
        MaterialSymbol { anchors.centerIn: parent; text: icon.symbol; iconSize: 20; fill: 1; color: icon.color; animateChange: true }
        StyledText { anchors.centerIn: parent; text: icon.label; font.family: Appearance.font.family.monospace; font.pixelSize: Math.min(18, Appearance.px(14)); color: icon.color }
    }
}
