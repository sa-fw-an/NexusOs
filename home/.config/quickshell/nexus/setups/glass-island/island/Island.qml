// From iNiR by snowarch (https://github.com/snowarch/inir), GPL-3.0-only
// (families/iris/bar/IrisIsland.qml): the time at rest, an event for a moment, or a page with its tabs.
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs
import qs.services
import qs.services.dashboard
import qs.services.island
import qs.services.media
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.motion
import qs.modules.common.models
import qs.modules.ii.bar
import ".."
import "../../shared"

PanelWindow {
    id: win
    required property var caller
    property string page: ""
    property string last: MediaIsland.hasMedia ? "media" : "weather"
    readonly property bool open: page !== ""
    readonly property bool here: (screen?.name ?? "") === ActiveScreen.name
    readonly property var event: here && !open ? DynamicIsland.current : null
    property var shownEvent: null
    onEventChanged: { if (event) shownEvent = event; else if (here) leave.restart(); }
    Binding { target: DynamicIsland; property: "covered"; value: true; when: win.here && win.open }
    Timer { id: leave; interval: 260; onTriggered: DynamicIsland.closed() }
    readonly property var tabs: [
        { id: "media", icon: "music_note", name: Translation.tr("Music") },
        { id: "weather", icon: "partly_cloudy_day", name: Translation.tr("Weather") },
        { id: "calendar", icon: "calendar_month", name: Translation.tr("Calendar") },
        { id: "system", icon: "monitor_heart", name: Translation.tr("System") },
        { id: "controls", icon: "tune", name: Translation.tr("Quick controls") },
        { id: "timer", icon: "timer", name: Translation.tr("Timer") }
    ]
    readonly property var links: [
        { icon: "dashboard", name: Translation.tr("Dashboard"), go: () => Dashboard.toggle(win.screen?.name ?? "") },
        { icon: "apps", name: Translation.tr("Apps"), go: () => Hyprland.dispatch('hl.dsp.global("spotlight:apps")') },
        { icon: "settings", name: Translation.tr("Settings"), go: () => GlobalStates.settingsRequested("") },
        { icon: "power_settings_new", name: Translation.tr("Power"), go: () => GlobalStates.sessionOpen = true }
    ]
    function show(p: string): void {
        page = tabs.some(t => t.id === p) ? p : "";
        if (page !== "") { last = page; GlobalFocusGrab.addDismissable(win); } else GlobalFocusGrab.removeDismissable(win);
    }
    function flip(p: string): void { show(page === p ? "" : p); }
    Connections {
        target: win.caller
        function onAsked(name, p) { if (name === win.screen?.name) win.show(p); }
        function onFlipped(name, p) { if (name === win.screen?.name) win.flip(p); }
    }
    Connections { target: MediaIsland; function onPageClosed() { if (win.page === "media") win.show(""); } }
    Connections { target: GlobalFocusGrab; function onDismissed() { win.page = ""; } }
    Connections { target: Dashboard; function onOpenChanged() { if (Dashboard.open) win.show(""); } }
    Component.onCompleted: GlobalFocusGrab.addPersistent(win)
    Component.onDestruction: { DynamicIsland.covered = false; if (leave.running) DynamicIsland.closed(); GlobalFocusGrab.removeDismissable(win); GlobalFocusGrab.removePersistent(win); }

    color: "transparent"
    exclusionMode: ExclusionMode.Normal
    exclusiveZone: hide.takesRoom ? 42 : 8 // hidden: the frame alone
    WlrLayershell.namespace: "nexus-setup-island"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    anchors.top: true
    implicitWidth: screen?.width ?? 1300 // the tray may reach far beside the open island
    implicitHeight: 460
    mask: Region { regions: [Region { item: island }, Region { item: left }, Region { item: right }, Region { width: hide.on ? win.width : 0; height: hide.out ? 44 : Math.max(8, hide.strip) }] }
    HoverHandler { id: pointer }
    BarHide { id: hide; hovered: pointer.hovered; busy: win.open || !!win.event || tray.busy || Dashboard.open && Dashboard.screenName === (win.screen?.name ?? "") }

    readonly property Look skin: Look { id: look }

    Item {
        id: island
        y: -46 * hide.away
        readonly property real edge: 8
        readonly property real wantW: win.open ? 430 : win.event ? Math.max(260, Math.min(400, toast.item?.implicitWidth ?? 260)) : rest.implicitWidth + 44
        readonly property real wantH: win.open ? edge + 50 + (pageBox.item?.implicitHeight ?? 200) + 18 : win.event ? 66 : 44
        property bool settled: false
        Timer { running: true; interval: 500; onTriggered: island.settled = true }
        width: wantW
        height: wantH
        anchors.horizontalCenter: parent.horizontalCenter
        Behavior on width { enabled: island.settled; Anim { type: Anim.SlowSpatial } }
        Behavior on height { enabled: island.settled; Anim { type: Anim.SlowSpatial } }
        focus: true
        Keys.onEscapePressed: win.show("")
        Keys.onPressed: e => {
            const i = win.tabs.findIndex(t => t.id === win.page), n = win.tabs.length;
            if (e.key === Qt.Key_Right || e.key === Qt.Key_Tab) win.show(win.tabs[(i + 1) % n].id);
            else if (e.key === Qt.Key_Left || e.key === Qt.Key_Backtab) win.show(win.tabs[(i + n - 1) % n].id);
        }

        Bump {
            anchors.fill: parent
            color: look.surface
            flank: win.open ? 30 : 20
            corner: win.open ? 24 : 20
            Behavior on flank { Anim { type: Anim.SlowSpatial } }
            Behavior on corner { Anim { type: Anim.SlowSpatial } }
        }

        // ---- at rest
        Connections { target: win; function onEventChanged() { DynamicIsland.hold = !!win.event && under.containsMouse } } // it may come up under a pointer that rests
        MouseArea {
            id: under
            anchors.fill: parent
            enabled: !win.open
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onContainsMouseChanged: if (win.event || !containsMouse) DynamicIsland.hold = containsMouse
            Component.onDestruction: DynamicIsland.hold = false // no leave comes when the window goes
            onClicked: { if (win.event) DynamicIsland.runAction(); else win.show(win.last); }
            Accessible.role: Accessible.Button
            Accessible.name: DateTime.time
            Accessible.onPressAction: win.show(win.last)
        }
        Row {
            id: rest
            y: island.edge
            height: 36
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 8
            opacity: win.open || win.event ? 0 : 1
            visible: opacity > 0
            Behavior on opacity { Anim { type: Anim.FastEffects } }
            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4
                Label { look: look; text: look.cap(Qt.locale().toString(DateTime.now, "ddd")); color: look.second }
                Label { look: look; text: DateTime.now.getDate(); color: look.warm; font.weight: Font.DemiBold }
            }
            Label { look: look; anchors.verticalCenter: parent.verticalCenter; text: DateTime.clockTime; font.features: ({ "tnum": 1 }); size: 15; font.weight: Font.Bold }
            Rectangle { // unread
                visible: Notifications.unread > 0
                anchors.verticalCenter: parent.verticalCenter
                width: 6; height: 6; radius: 3
                color: look.accent
            }
        }

        // ---- an event
        Loader {
            id: toast
            y: island.edge
            width: parent.width
            height: 58
            active: win.shownEvent !== null
            opacity: win.event ? 1 : 0
            visible: opacity > 0
            Behavior on opacity { Anim { type: Anim.DefaultEffects } }
            sourceComponent: Event { look: win.skin; event: win.shownEvent }
        }

        // ---- the pages
        Item {
            id: opened
            anchors { fill: parent; topMargin: island.edge; leftMargin: 18; rightMargin: 18 }
            clip: true
            opacity: win.open ? 1 : 0
            visible: opacity > 0
            Behavior on opacity { Anim { type: win.open ? Anim.SlowEffects : Anim.FastEffects } }
            Row {
                id: strip
                y: 8
                width: 394
                x: (parent.width - width) / 2
                readonly property real gap: (width - 10 * 32 - 1) / 10
                spacing: gap
                Repeater { model: win.tabs; Tab { required property var modelData; symbol: modelData.icon; name: modelData.name; picked: win.page === modelData.id; onActivated: win.show(modelData.id) } }
                Rectangle { width: 1; height: 16; anchors.verticalCenter: parent.verticalCenter; color: look.fillHover }
                Repeater { model: win.links; Tab { required property var modelData; symbol: modelData.icon; name: modelData.name; onActivated: { win.show(""); modelData.go(); } } }
            }
            Loader {
                id: pageBox
                y: 50
                width: 394
                x: (parent.width - width) / 2
                active: win.open || opened.visible
                source: win.last === "" ? "" : Qt.resolvedUrl("pages/" + look.cap(win.last) + "Page.qml")
                onLoaded: { item.look = look; item.live = Qt.binding(() => win.open); item.screen = win.screen; come.restart(); }
                transform: Translate { id: slide }
                ParallelAnimation {
                    id: come
                    Anim { target: pageBox; property: "opacity"; from: 0; to: 1; type: Anim.SlowEffects }
                    Anim { target: slide; property: "y"; from: 8; to: 0; type: Anim.EmphasizedDecel }
                }
            }
        }
    }
    component Tab: Press {
        property bool picked: false
        look: win.skin
        bare: !picked
        symbolSize: 17
        height: 32
    }

    // ---- beside it: desktops and what plays on the left, state and tray on the right
    Row {
        id: left
        anchors { right: island.left; rightMargin: 34 }
        y: 11 - 46 * hide.away
        spacing: 8
        layoutDirection: Qt.RightToLeft
        Rectangle { // what plays, with how far it is as a ring
            visible: MediaIsland.hasMedia
            width: 30; height: 30; radius: 15
            color: look.surface
            Cover { look: look; anchors.centerIn: parent; width: 24; height: 24; radius: 12; noteSize: 14 }
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                cursorShape: Qt.PointingHandCursor
                onClicked: mouse => mouse.button === Qt.MiddleButton ? MprisController.togglePlaying() : win.flip("media")
                Accessible.role: Accessible.Button
                Accessible.name: MediaIsland.mediaTitle
            }
        }
        Rectangle {
            id: desks
            width: dots.width + 20; height: 30; radius: 15
            color: look.surface
            WorkspaceModel { id: ws; monitor: Hyprland.monitorFor(win.screen) }
            function go(id) { Hyprland.dispatch(`hl.dsp.focus({workspace = ${id}, on_current_monitor = true})`); }
            WheelHandler {
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                onWheel: event => {
                    const n = ScrollUtils.steps("desktops", "", event) * (ScrollUtils.natural(event) ? -1 : 1);
                    for (let i = 0; i < Math.abs(n); i++) Hyprland.dispatch(`function() NXG.step(${n > 0 ? -1 : 1}) end`);
                }
            }
            Row {
                id: dots
                anchors.centerIn: parent
                spacing: 6
                Repeater {
                    model: Math.max(5, Math.min(ws.shownCount, ws.occupied.lastIndexOf(true) + 1, 10), ws.activeWorkspace > ws.shownCount * ws.group ? (ws.activeWorkspace - 1) % ws.shownCount + 1 : 0)
                    Rectangle {
                        id: dot
                        required property int index
                        readonly property int num: ws.getWorkspaceIdAt(index)
                        readonly property bool active: num === ws.activeWorkspace
                        anchors.verticalCenter: parent?.verticalCenter
                        width: active ? 22 : 8; height: 8; radius: 4
                        color: active ? look.accent : ws.occupied[index] ? look.second : look.fillDown
                        Behavior on width { Anim { type: Anim.DefaultSpatial } }
                        MouseArea {
                            anchors { fill: parent; margins: -11; leftMargin: -3; rightMargin: -3 }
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
    Row {
        id: right
        anchors { left: island.right; leftMargin: 34 }
        y: 11 - 46 * hide.away
        spacing: 8
        Sign { look: win.skin; visible: Recording.active; symbol: "stop_circle"; text: Recording.time; name: Translation.tr("Stop recording"); onPressed: Recording.stop() }
        Sign { look: win.skin; visible: ScreenShare.shown; symbol: "screen_share"; name: ScreenShare.line; onPressed: ScreenShare.ask() }
        Sign { look: win.skin; tone: look.accent; visible: Notifications.unread > 0; symbol: "notifications_unread"; text: Notifications.unread; name: Translation.tr("Notifications"); onPressed: Dashboard.showNotifications(win.screen?.name ?? "") }
        Sign { look: win.skin; tone: look.ink; visible: Updates.count > 0; symbol: "system_update_alt"; text: Updates.count; name: Updates.count === 1 ? Translation.tr("1 update available") : Translation.tr("%1 updates available").arg(Updates.count); onPressed: Quickshell.execDetached(["qs", "-c", "nexus", "ipc", "call", "settings", "open", "Updates"]) }
        Rectangle {
            width: state.width + 22; height: 30; radius: 15
            color: area.containsMouse ? Qt.tint(look.surface, look.fill) : look.surface
            Controls { id: controls; screen: win.screen }
            Row {
                id: state
                anchors.centerIn: parent
                spacing: 9
                Symbol { look: look; anchors.verticalCenter: parent.verticalCenter; size: 16; fill: 1; text: Network.materialSymbol }
                Symbol { look: look; anchors.verticalCenter: parent.verticalCenter; size: 16; fill: 1; text: controls.volumeIcon }
                Symbol { look: look; anchors.verticalCenter: parent.verticalCenter; size: 16; fill: 1; visible: Audio.mic?.muted ?? false; text: "mic_off" }
                Symbol { look: look; anchors.verticalCenter: parent.verticalCenter; size: 16; visible: BluetoothStatus.enabled; text: BluetoothStatus.connected ? "bluetooth_connected" : "bluetooth" }
                Symbol { look: look; anchors.verticalCenter: parent.verticalCenter; size: 16; visible: Notifications.silent; text: "do_not_disturb_on" }
                Row {
                    visible: Battery.available
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 3
                    Symbol { look: look; anchors.verticalCenter: parent.verticalCenter; size: 16; fill: 1; text: Battery.onAc ? "battery_android_bolt" : `battery_android_${Battery.percentage > 0.95 ? "full" : Math.round(Battery.percentage * 6)}`; color: Battery.isLowAndNotCharging ? look.danger : look.ink }
                    Label { look: look; anchors.verticalCenter: parent.verticalCenter; text: Math.round(Battery.percentage * 100); size: 12.5; font.weight: Font.DemiBold; color: Battery.isLowAndNotCharging ? look.danger : look.ink }
                }
            }
            MouseArea {
                id: area
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: win.flip("controls")
                onWheel: event => {
                    const n = ScrollUtils.amounts("volume", event, 50);
                    for (let i = 0; i < Math.abs(n); i++) n > 0 ? Audio.incrementVolume() : Audio.decrementVolume();
                }
                Accessible.role: Accessible.Button
                Accessible.name: Translation.tr("Quick controls")
            }
        }
        Rectangle {
            id: trayBox
            visible: TrayService.pinnedItems.length + TrayService.unpinnedItems.length > 0
            width: tray.implicitWidth + 20; height: 30; radius: 15
            color: look.surface
            SysTray {
                id: tray
                // beside the open island a small screen has no room for every icon
                readonly property real room: win.width / 2 - island.wantW / 2 - right.anchors.leftMargin - 28
                    - Array.from(right.children).reduce((n, c) => n + (c !== trayBox && c.visible ? c.width + right.spacing : 0), 0)
                anchors.centerIn: parent
                height: 24
                showSeparator: false
                folded: foldedWidth < openWidth && openWidth > room
            }
        }
    }
}
