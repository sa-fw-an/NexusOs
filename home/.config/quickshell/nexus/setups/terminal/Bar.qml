// From iNiR by snowarch (https://github.com/snowarch/inir), GPL-3.0-only
// (families/ansi/bar/BarLine.qml): one line of text along the top.
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs
import qs.services
import qs.services.core
import qs.services.dashboard
import qs.services.island
import qs.services.media
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.models
import qs.modules.ii.bar

Scope {
    id: root
    readonly property var wanted: Config.options.bar.screenList ?? []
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
    LazyLoader {
        id: board
        readonly property bool here: GlobalStates.barOpen && (root.wanted.length === 0 || root.wanted.includes(Dashboard.screenName)) // elsewhere it has a place of its own
        readonly property bool now: here && Dashboard.mapped
        activeAsync: here && Dashboard.built
        onNowChanged: if (now) active = true
        Component.onDestruction: if (board.loading) board.item; // as BarContent.qml
        component: DashboardPanel {
            screen: Screens.screens.find(s => s.name === Dashboard.screenName) ?? ActiveScreen.screen
            fromClock: false
        }
    }
    Connections { // the Dashboard's music page stands in for the media card
        target: MediaIsland
        function onOpenChanged() {
            if (!MediaIsland.open) return;
            const name = MediaIsland.screenName || ActiveScreen.name;
            Qt.callLater(() => { MediaIsland.hide(); MediaIsland.closed();
                if (Dashboard.open && Dashboard.tab === "media" && Dashboard.screenName === name) Dashboard.hide(); else Dashboard.show(name, "media"); });
        }
    }
    Variants {
        model: root.wanted.length === 0 ? Screens.screens : Screens.screens.filter(s => root.wanted.includes(s.name))
        LazyLoader {
            id: slot
            required property var modelData
            active: GlobalStates.barOpen && !GlobalStates.screenLocked
            component: PanelWindow {
                id: win
                screen: slot.modelData
                readonly property string output: screen?.name ?? ""
                readonly property var event: output === ActiveScreen.name ? DynamicIsland.current : null
                onEventChanged: if (!event && output === ActiveScreen.name) DynamicIsland.closed()
                readonly property var sound: Audio.sink?.audio ?? null
                readonly property real volume: sound?.muted ?? true ? 0 : Math.min(1, sound.volume)
                color: "transparent"
                exclusiveZone: hide.takesRoom ? implicitHeight : 0
                mask: Region { width: win.width; height: hide.out ? win.height : hide.strip }
                HoverHandler { id: pointer }
                BarHide { id: hide; hovered: pointer.hovered; busy: !!win.event || tray.busy || Dashboard.open && Dashboard.screenName === win.output }
                Translate { id: slide; y: -win.height * hide.away }
                Rectangle { width: parent.width; height: parent.height; color: Tui.ground; transform: slide }
                WlrLayershell.namespace: "nexus-setup-bar"
                WlrLayershell.layer: WlrLayer.Top
                anchors { top: true; left: true; right: true }
                implicitHeight: Tui.ch + 9
                Component.onCompleted: GlobalFocusGrab.addPersistent(win)
                Component.onDestruction: GlobalFocusGrab.removePersistent(win)
                component Sep: Rectangle { width: 1; height: Tui.size; anchors.verticalCenter: parent.verticalCenter; color: Tui.line }
                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Tui.line; transform: slide }

                Row {
                    id: left
                    transform: slide
                    x: 8
                    height: parent.height - 1
                    spacing: Tui.cw
                    Do { anchors.verticalCenter: parent.verticalCenter; say: "nexus"; on: true; name: Translation.tr("Apps"); onPressed: Hyprland.dispatch('hl.dsp.global("spotlight:apps")') }
                    Sep {}
                    Row {
                        id: desks
                        anchors.verticalCenter: parent.verticalCenter
                        WorkspaceModel { id: ws; monitor: Hyprland.monitorFor(win.screen) }
                        function go(id) { Hyprland.dispatch(`hl.dsp.focus({workspace = ${id}, on_current_monitor = true})`); }
                        Repeater {
                            model: ws.shownCount
                            Do {
                                required property int index
                                readonly property int num: ws.getWorkspaceIdAt(index)
                                visible: num === ws.activeWorkspace || (ws.occupied[index] ?? false) || index < 3
                                on: num === ws.activeWorkspace
                                tone: ws.occupied[index] ? Tui.fg : Tui.dim
                                say: String(num)
                                name: Translation.tr("Desktop %1").arg(num)
                                onPressed: desks.go(num)
                                onWheel: event => {
                                    const n = ScrollUtils.steps("desktops", "", event) * (ScrollUtils.natural(event) ? -1 : 1);
                                    for (let i = 0; i < Math.abs(n); i++) Hyprland.dispatch(`function() NXG.step(${n > 0 ? -1 : 1}) end`);
                                }
                            }
                        }
                    }
                    Sep { visible: title.visible }
                    T { id: title; visible: text !== "" && !win.event; anchors.verticalCenter: parent.verticalCenter; readonly property var front: ToplevelManager.activeToplevel; text: front?.activated ? front.title : ""; color: Tui.dim; width: Math.min(implicitWidth, Math.max(0, win.width * 0.5 - left.x - x - 170)) }
                }

                Do { // the time, or for a moment what just happened
                    id: middle
                    transform: slide
                    anchors.centerIn: parent
                    visible: !win.event
                    say: Tui.say(Qt.locale().toString(DateTime.now, "ddd d MMM")) + "  " + DateTime.time.toLowerCase()
                    tone: Tui.fg
                    name: Translation.tr("Dashboard")
                    onPressed: Dashboard.toggle(win.output)
                }
                Rectangle {
                    id: news
                    transform: slide
                    visible: !!win.event
                    // in the middle, or beside it when many signs at the right reach that far
                    readonly property real from: left.x + left.width + Tui.cw
                    readonly property real room: Math.max(0, right.x - Tui.cw - from)
                    x: Math.round(Math.max(from, Math.min((parent.width - width) / 2, from + room - width)))
                    anchors.verticalCenter: parent.verticalCenter
                    readonly property var e: win.event
                    readonly property bool line: (e?.value ?? -1) >= 0 && (e.value < 1 || !!e.slider)
                    width: words.width + 4 * Tui.cw; height: parent.height - 1
                    color: hover.containsMouse ? Tui.hover : "transparent"
                    MouseArea { id: hover; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onContainsMouseChanged: DynamicIsland.hold = containsMouse; Component.onDestruction: DynamicIsland.hold = false; onClicked: DynamicIsland.runAction() }
                    Row {
                        id: words
                        anchors.centerIn: parent
                        spacing: Tui.cw
                        readonly property color tone: news.e?.accent === "error" ? Tui.red : Tui.accent
                        T { text: ">"; color: words.tone; font.bold: true }
                        T { id: what; text: Tui.say(news.e?.title ?? ""); font.bold: true; width: Math.min(implicitWidth, 30 * Tui.cw, Math.max(0, news.room - 8 * Tui.cw)) }
                        Gauge { visible: news.line; width: 20 * Tui.cw; value: news.e?.value ?? 0; tone: words.tone }
                        T { text: news.e?.subtitle ?? ""; visible: text !== ""; color: Tui.soft; width: Math.min(implicitWidth, 40 * Tui.cw, Math.max(0, news.room - what.width - (does.visible ? does.width : 0) - (news.line ? 21 : 0) * Tui.cw - 9 * Tui.cw)) }
                        T { id: does; text: news.e?.action?.label ? `[${Tui.say(news.e.action.label)}]` : ""; visible: text !== ""; color: Tui.accent }
                    }
                }

                Row {
                    id: right
                    transform: slide
                    anchors { right: parent.right; rightMargin: 8 }
                    height: parent.height - 1
                    spacing: Tui.cw
                    Do { visible: Recording.active; anchors.verticalCenter: parent.verticalCenter; boxed: false; say: "rec " + Recording.time; tone: Tui.red; name: Translation.tr("Stop recording"); onPressed: Recording.stop() }
                    Sep { visible: Recording.active }
                    Do { visible: ScreenShare.shown; anchors.verticalCenter: parent.verticalCenter; boxed: false; say: "share"; tone: Tui.red; name: ScreenShare.line; onPressed: ScreenShare.ask() }
                    Sep { visible: ScreenShare.shown }
                    Do {
                        id: playing
                        visible: MediaIsland.hasMedia && win.width > 1300 && !win.event && most > 7
                        anchors.verticalCenter: parent.verticalCenter
                        boxed: false
                        readonly property int most: { // letters that fit between the time and the rest of the row
                            let rest = 6 * Tui.cw;
                            for (const c of right.children) if (c !== playing && c !== afterPlaying && c.visible) rest += c.width + right.spacing;
                            return Math.min(38, Math.floor((win.width / 2 - middle.width / 2 - rest) / Tui.cw) - 3);
                        }
                        readonly property string song: [MediaIsland.mediaTitle, MediaIsland.mediaArtist].filter(x => x !== "").join(" - ")
                        say: (MediaIsland.playing ? "|> " : "|| ") + (song.length > most ? song.slice(0, most - 1).trim() + "\u2026" : song)
                        name: song
                        onPressed: Dashboard.show(win.output, "media")
                        onPressedRight: MprisController.togglePlaying()
                    }
                    Sep { id: afterPlaying; visible: playing.visible }
                    Do { anchors.verticalCenter: parent.verticalCenter; boxed: false; say: "net " + (Network.ethernet ? "eth" : Network.wifiEnabled && Network.wifiName ? (Network.wifiName.length > 12 ? Network.wifiName.slice(0, 11) + "\u2026" : Network.wifiName) : Tui.say(Translation.tr("Off"))); name: Translation.tr("Network"); onPressed: Dashboard.toggle(win.output) }
                    Sep {}
                    Item {
                        width: vol.width + 9 * Tui.cw + 5 * Tui.cw; height: Tui.ch
                        anchors.verticalCenter: parent.verticalCenter
                        T { id: vol; text: "vol"; color: Tui.soft }
                        Gauge { x: 4 * Tui.cw; width: 8 * Tui.cw; value: win.volume; tone: Tui.accent }
                        T { anchors.right: parent.right; text: win.sound?.muted ?? true ? "mute" : Math.round(win.volume * 100) + "%"; color: Tui.soft }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Audio.toggleMute()
                            onWheel: event => {
                                const n = ScrollUtils.amounts("volume", event, 50);
                                for (let i = 0; i < Math.abs(n); i++) n > 0 ? Audio.incrementVolume() : Audio.decrementVolume();
                            }
                        }
                        Accessible.role: Accessible.Button
                        Accessible.name: Translation.tr("Volume")
                    }
                    Sep { visible: noMic.visible }
                    Do { id: noMic; visible: Audio.mic?.muted ?? false; anchors.verticalCenter: parent.verticalCenter; boxed: false; say: "mic off"; name: Translation.tr("Microphone muted"); onPressed: Audio.toggleMicMute() }
                    Sep { visible: BluetoothStatus.enabled }
                    Do { visible: BluetoothStatus.enabled; anchors.verticalCenter: parent.verticalCenter; boxed: false; say: "bt " + (BluetoothStatus.connected ? "+" : "-"); name: Translation.tr("Bluetooth"); onPressed: Dashboard.toggle(win.output) }
                    Sep { visible: Battery.available }
                    Do { visible: Battery.available; anchors.verticalCenter: parent.verticalCenter; boxed: false; say: `bat ${Math.round(Battery.percentage * 100)}%${Battery.onAc ? "+" : ""}`; tone: Battery.isLowAndNotCharging ? Tui.red : Tui.soft; name: Translation.tr("Battery"); onPressed: Dashboard.toggle(win.output) }
                    Sep {}
                    Do { anchors.verticalCenter: parent.verticalCenter; boxed: false; say: Notifications.silent ? "msg z" : "msg " + Notifications.unread; tone: Notifications.unread > 0 ? Tui.accent : Tui.soft; name: Translation.tr("Notifications"); onPressed: Dashboard.showNotifications(win.output); onPressedRight: Notifications.silent = !Notifications.silent }
                    Sep { visible: Updates.count > 0 }
                    Do { visible: Updates.count > 0; anchors.verticalCenter: parent.verticalCenter; boxed: false; say: "upd " + Updates.count; name: Updates.count === 1 ? Translation.tr("1 update available") : Translation.tr("%1 updates available").arg(Updates.count); onPressed: Quickshell.execDetached(["qs", "-c", "nexus", "ipc", "call", "settings", "open", "Updates"]) }
                    Sep { visible: tray.visible }
                    SysTray { id: tray; visible: TrayService.pinnedItems.length + TrayService.unpinnedItems.length > 0; anchors.verticalCenter: parent.verticalCenter; height: Tui.ch; showSeparator: false }
                    Sep {}
                    Do { anchors.verticalCenter: parent.verticalCenter; boxed: false; say: "exit"; name: Translation.tr("Power"); onPressed: GlobalStates.sessionOpen = true }
                }
            }
        }
    }
}
