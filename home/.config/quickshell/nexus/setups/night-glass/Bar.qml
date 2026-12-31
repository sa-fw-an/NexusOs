// From iNiR by snowarch (https://github.com/snowarch/inir), GPL-3.0-only
// (families/nihil/bar/NihilBar.qml): a slim strip of glass down the left edge.
import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs
import qs.services
import qs.services.core
import qs.services.dashboard
import qs.services.media
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.motion
import qs.modules.common.models
import qs.modules.ii.bar
import "../shared"

Scope {
    id: root
    property bool alone: false // the usual bar is still there for a moment after a switch, with the same names
    Timer { running: true; interval: 600; onTriggered: root.alone = true }
    IpcHandler {
        enabled: root.alone
        target: "bar"
        function toggle(): void { GlobalStates.setBar(!GlobalStates.barOpen, "ipc"); }
        function close(): void { GlobalStates.setBar(false, "ipc"); }
        function open(): void { GlobalStates.setBar(true, "ipc"); }
        function state(): string {
            return JSON.stringify({ open: GlobalStates.barOpen, hiddenBy: GlobalStates.barHiddenBy, hiddenForS: GlobalStates.barHiddenAt > 0 ? Math.round((Date.now() - GlobalStates.barHiddenAt) / 1000) : 0 });
        }
    }
    GlobalShortcut { name: "barToggle"; description: "Toggles bar on press"; onPressed: GlobalStates.setBar(!GlobalStates.barOpen, "user") }
    GlobalShortcut { name: "barOpen"; description: "Opens bar on press"; onPressed: GlobalStates.setBar(true, "user") }
    GlobalShortcut { name: "barClose"; description: "Closes bar on press"; onPressed: GlobalStates.setBar(false, "user") }

    Variants {
        model: Screens.withBar
        LazyLoader {
            id: slot
            required property var modelData
            active: GlobalStates.barOpen && !GlobalStates.screenLocked
            component: PanelWindow {
                id: win
                screen: slot.modelData
                readonly property string output: screen?.name ?? ""
                readonly property bool shown: Dashboard.open && Dashboard.screenName === output
                color: "transparent"
                WlrLayershell.namespace: "nexus-setup-bar-blur"
                WlrLayershell.layer: WlrLayer.Top
                anchors { left: true; top: true; bottom: true }
                exclusiveZone: hide.takesRoom ? 62 : 0
                implicitWidth: 100
                mask: Region {
                    Region { item: strip }
                    Region { width: !hide.on ? 0 : hide.out ? 62 : hide.strip; height: win.height }
                }
                HoverHandler { id: pointer }
                BarHide { id: hide; hovered: pointer.hovered; busy: win.shown || tray.busy }
                Component.onCompleted: GlobalFocusGrab.addPersistent(win)
                Component.onDestruction: GlobalFocusGrab.removePersistent(win)
                Controls { id: controls; screen: win.screen }

                Glass {
                    id: strip
                    x: 10 - 72 * hide.away; y: 10
                    width: 52; height: parent.height - 20
                    radius: 26
                    light: Qt.point(width / 2, -40)
                }
                Item {
                    anchors.fill: strip

                    Column {
                        id: top
                        x: 6; y: 6
                        spacing: 8
                        Key { // the ring opens the sheet
                            width: 40; height: 40
                            bare: !win.shown
                            name: Translation.tr("Dashboard")
                            onPressed: Dashboard.toggle(win.output)
                            Shape {
                                anchors.centerIn: parent
                                width: 18; height: 18
                                preferredRendererType: Shape.CurveRenderer
                                ShapePath { strokeColor: Look.fillDown; strokeWidth: 2.2; fillColor: "transparent"; PathAngleArc { centerX: 9; centerY: 9; radiusX: 8; radiusY: 8; sweepAngle: 360 } }
                                ShapePath { strokeColor: Look.ink; strokeWidth: 2.2; capStyle: ShapePath.RoundCap; fillColor: "transparent"; PathAngleArc { centerX: 9; centerY: 9; radiusX: 8; radiusY: 8; startAngle: 10; sweepAngle: 160 } }
                            }
                        }
                        Item {
                            id: desks
                            width: 40; height: dots.height + 8
                            WorkspaceModel { id: ws; monitor: Hyprland.monitorFor(win.screen) }
                            function go(id) { Hyprland.dispatch(`hl.dsp.focus({workspace = ${id}, on_current_monitor = true})`); }
                            WheelHandler {
                                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                                onWheel: event => {
                                    const n = ScrollUtils.steps("desktops", "", event) * (ScrollUtils.natural(event) ? -1 : 1);
                                    for (let i = 0; i < Math.abs(n); i++) Hyprland.dispatch(`function() NXG.step(${n > 0 ? -1 : 1}) end`);
                                }
                            }
                            Column {
                                id: dots
                                y: 4
                                Repeater {
                                    model: ws.shownCount
                                    Item {
                                        id: dot
                                        required property int index
                                        readonly property int num: ws.getWorkspaceIdAt(index)
                                        readonly property bool active: num === ws.activeWorkspace
                                        // empty ones past the last used stay away
                                        visible: active || index < 4 || ws.occupied.lastIndexOf(true) >= index
                                        width: 40; height: active ? 38 : 18
                                        Behavior on height { Anim { type: Anim.DefaultSpatial } }
                                        Rectangle {
                                            anchors.centerIn: parent
                                            width: dot.active ? 5 : 6
                                            height: dot.active ? parent.height - 10 : 6
                                            radius: 3
                                            color: dot.active ? Look.ink : ws.occupied[dot.index] ? Look.second : Qt.alpha(Look.ink, 0.22)
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: desks.go(dot.num)
                                            Accessible.role: Accessible.Button
                                            Accessible.name: Translation.tr("Desktop %1").arg(dot.num)
                                        }
                                    }
                                }
                            }
                        }
                    }

                    Item { // what plays, with how far it is round it
                        id: song
                        visible: MediaIsland.hasMedia
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: Math.max(top.y + top.height + 10, Math.min(bottom.y - height - 10, (parent.height - height) / 2))
                        width: 40; height: 40
                        Playing { id: playing; live: song.visible && HyprlandData.screensOn }
                        Shape {
                            anchors.fill: parent
                            preferredRendererType: Shape.CurveRenderer
                            ShapePath { strokeColor: Look.fillHover; strokeWidth: 2; fillColor: "transparent"; PathAngleArc { centerX: 20; centerY: 20; radiusX: 18; radiusY: 18; sweepAngle: 360 } }
                            ShapePath { strokeColor: playing.length > 0 ? Look.ink : "transparent"; strokeWidth: 2; capStyle: ShapePath.RoundCap; fillColor: "transparent"; PathAngleArc { centerX: 20; centerY: 20; radiusX: 18; radiusY: 18; startAngle: -90; sweepAngle: 360 * playing.share } }
                        }
                        Art { anchors.centerIn: parent; width: 30; height: 30; radius: 15; opacity: playing.playing ? 1 : 0.6 }
                        MouseArea {
                            anchors.fill: parent
                            acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                            cursorShape: Qt.PointingHandCursor
                            onClicked: mouse => mouse.button === Qt.MiddleButton ? MprisController.togglePlaying() : Desk.flip(win.output, "media")
                            Accessible.role: Accessible.Button
                            Accessible.name: playing.title
                        }
                    }

                    Column {
                        id: bottom
                        x: 6
                        anchors { bottom: parent.bottom; bottomMargin: 6 }
                        spacing: 10
                        Mark { visible: Recording.active; sign: "stop_circle"; name: Translation.tr("Stop recording"); onPressed: Recording.stop() }
                        Mark { visible: ScreenShare.shown; sign: "screen_share"; name: ScreenShare.line; onPressed: ScreenShare.ask() }
                        Key { visible: Updates.count > 0; width: 40; height: 40; bare: true; icon: "download"; iconSize: 19; name: Updates.count === 1 ? Translation.tr("1 update available") : Translation.tr("%1 updates available").arg(Updates.count); onPressed: Quickshell.execDetached(["qs", "-c", "nexus", "ipc", "call", "settings", "open", "Updates"]) }
                        SysTray {
                            id: tray
                            // on a low screen the icons go behind the arrow rather than over the desktops
                            readonly property real room: strip.height - top.y - top.height - (song.visible ? song.height + 10 : 0) - 16
                                - Array.from(bottom.children).reduce((n, c) => n + (c !== tray && c.visible ? c.height + bottom.spacing : 0), 0)
                            folded: foldedWidth < openWidth && openWidth > room
                            visible: TrayService.pinnedItems.length + TrayService.unpinnedItems.length > 0
                            anchors.horizontalCenter: parent.horizontalCenter
                            vertical: true
                            showSeparator: false
                        }
                        Rectangle { // the state of things; opens the controls
                            width: 40; height: marks.height + 20; radius: 20
                            color: area.containsMouse || win.shown && Desk.page === "control" ? Look.fillHover : "transparent"
                            Behavior on color { ColorAnimation { duration: Appearance.animation.motion.effect(120) } }
                            Column {
                                id: marks
                                anchors.centerIn: parent
                                spacing: 11
                                Icon { anchors.horizontalCenter: parent.horizontalCenter; size: 18; text: Network.ethernet ? "lan" : Network.noInternet ? Network.materialSymbol : Network.wifiEnabled && Network.wifiName ? "wifi" : "wifi_off" }
                                Icon { anchors.horizontalCenter: parent.horizontalCenter; size: 18; text: controls.muted || controls.volume <= 0 ? "volume_mute" : controls.volume < 0.5 ? "volume_down" : "volume_up" }
                                Icon { anchors.horizontalCenter: parent.horizontalCenter; size: 18; visible: Audio.mic?.muted ?? false; text: "mic_off" }
                                Icon { anchors.horizontalCenter: parent.horizontalCenter; size: 18; visible: BluetoothStatus.enabled; text: BluetoothStatus.connected ? "bluetooth_connected" : "bluetooth" }
                                Icon { anchors.horizontalCenter: parent.horizontalCenter; size: 18; visible: Notifications.silent; text: "moon" }
                                Column {
                                    visible: Battery.available
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    spacing: 1
                                    Icon {
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        size: 20
                                        text: Battery.isCharging ? "battery_charging_full" : Battery.percentage > 0.95 ? "battery_full" : `battery_${Math.min(6, Math.floor(Battery.percentage * 7))}_bar`
                                        color: Battery.isLowAndNotCharging ? Look.danger : Look.ink
                                    }
                                    Words { anchors.horizontalCenter: parent.horizontalCenter; figures: true; size: 11; text: Math.round(Battery.percentage * 100); color: Battery.isLowAndNotCharging ? Look.danger : Look.second }
                                }
                            }
                            MouseArea {
                                id: area
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Desk.flip(win.output, "control")
                                onWheel: event => {
                                    const n = ScrollUtils.amounts("volume", event, 50);
                                    for (let i = 0; i < Math.abs(n); i++) n > 0 ? Audio.incrementVolume() : Audio.decrementVolume();
                                }
                                Accessible.role: Accessible.Button
                                Accessible.name: Translation.tr("Quick controls")
                            }
                        }
                        Rectangle {
                            width: 40; height: clock.height + 16; radius: 14
                            color: clockArea.containsMouse || win.shown && Desk.page === "today" ? Look.fillHover : "transparent"
                            Behavior on color { ColorAnimation { duration: Appearance.animation.motion.effect(120) } }
                            Column {
                                id: clock
                                readonly property var parts: DateTime.time.match(/([^\s:.]+)[:.]([^\s:.]+)/)?.slice(1) ?? [DateTime.time] // the digits are not 0-9 in every language
                                anchors.centerIn: parent
                                spacing: -2
                                Words { anchors.horizontalCenter: parent.horizontalCenter; figures: true; size: 17; font.weight: Font.Medium; text: (clock.parts[0] ?? "").padStart(2, "0") }
                                Words { anchors.horizontalCenter: parent.horizontalCenter; figures: true; size: 17; color: Look.second; text: clock.parts[1] ?? "" }
                                Words { visible: DateTime.showSeconds; anchors.horizontalCenter: parent.horizontalCenter; figures: true; size: 13; color: Look.second; text: DateTime.seconds }
                            }
                            Rectangle { // unread
                                visible: Notifications.unread > 0
                                anchors { right: parent.right; rightMargin: 4; top: parent.top; topMargin: 6 }
                                width: 6; height: 6; radius: 3
                                color: Look.ink
                            }
                            MouseArea {
                                id: clockArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Desk.flip(win.output, "today")
                                Accessible.role: Accessible.Button
                                Accessible.name: DateTime.time
                            }
                        }
                        Key { width: 40; height: 40; bare: true; icon: "power"; iconSize: 18; name: Translation.tr("Power"); onPressed: GlobalStates.sessionOpen = true }
                    }
                }
            }
        }
    }
}
