import qs.modules.ii.bar.weather
import qs.modules.ii.background.widgets
import qs.services.dashboard
import qs.services.assistant
import qs.modules.ii.assistant
import qs.services.island
import qs.services.shapes
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs
import qs.services
import qs.services.media
import qs.modules.common
import qs.modules.common.motion
import qs.modules.common.widgets
import qs.modules.common.widgets.states
import qs.modules.common.functions
import qs.modules.ii.bar.room
import "room/BarRoom.js" as BarRoom

Item { // Bar content region
    id: root

    property var screen: root.QsWindow.window?.screen
    property var brightnessMonitor: Brightness.getMonitorForScreen(screen)
    // the desktop (and its widgets) is in view on this screen: no tiled or fullscreen window
    // on the shown workspace. Otherwise the bar keeps CPU / RAM (the widget copy is covered).
    readonly property bool desktopVisible: {
        const mon = HyprlandData.monitors.find(m => m.name === (root.screen?.name ?? ""));
        const ws = mon?.activeWorkspace?.id;
        if (ws === undefined) return true;
        return !HyprlandData.hyprlandClientsForWorkspace(ws).some(c => !c.floating || (c.fullscreen ?? 0) > 0);
    }
    readonly property bool pillWanted: MediaIsland.showPill
    // bar clicks open the Dashboard on THIS bar's screen (caelestia toggles drawers per
    // `screen`), not on the focused output; the old sidebar keeps its flag when it is turned on
    function togglePanel() {
        if (Dashboard.rightSidebarOn) GlobalStates.sidebarRightOpen = !GlobalStates.sidebarRightOpen;
        else Dashboard.toggle(root.screen?.name ?? "");
    }
    // screen recording state for the stop button (record.sh writes "<start epoch>\t<file>" while
    // wf-recorder runs, empties it after; GNOME's red top-bar indicator / macOS's menu-bar stop button)
    property string recRaw: ""
    readonly property real recStart: { const t = root.recRaw.trim(); return t ? parseInt(t.split("\t")[0]) * 1000 : 0; }
    property real recNow: Date.now()
    FileView {
        id: recStateFile
        path: `${Quickshell.env("XDG_RUNTIME_DIR")}/nexus-recording`
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.recRaw = text()
        onLoadFailed: error => { root.recRaw = ""; if (error == FileViewError.FileNotFound) setText(""); }
    }
    Timer {
        running: root.recStart > 0
        interval: 1000
        repeat: true
        triggeredOnStart: true
        onTriggered: root.recNow = Date.now()
    }
    // ---- who gives way when the bar is full: room/BarRoom.js decides, here is what everything needs. The order used to hang on
    // the width of the screen alone, so whatever came on top (Do not disturb, a recording, tray icons) was pushed over its neighbour.
    // Right of the workspaces, in this order: tray icons go behind their arrow, the tool buttons, the date, the weather, the
    // updates, wide gaps between the status icons, the recorder's minutes, the tray arrow; the battery last of all. Left: the
    // window title, the readings, the words of the song. The time, the status icons, a running recording and every other sign stay.
    readonly property var endOrder: ["tray", "tools", "date", "weather", "updates", "gaps", "minutes", "trayArrow", "battery"]
    readonly property var startOrder: ["title", "readings", "song"]
    property var plan: null
    function goneAt(what: string, start: int, end: int): bool {
        const e = root.endOrder.indexOf(what), s = root.startOrder.indexOf(what);
        return e >= 0 ? end > e : start > s;
    }
    function gone(what: string): bool { return root.goneAt(what, root.plan?.start ?? 0, root.plan?.end ?? 0); }
    readonly property real gap: Appearance.spacing.xs
    readonly property real groupGap: root.gap + (Config.options?.bar.borderless ? 1 + root.gap : 0) // between the three middle groups
    readonly property real titleLeast: Appearance.room(96)
    readonly property real titleMargins: (Assistant.available ? Appearance.spacing.s : 10 + Appearance.rounding.screenRounding) + Appearance.rounding.screenRounding
    // the left edge, without the window title
    readonly property real startEdge: assistantButton.visible ? Appearance.spacing.s + assistantButton.implicitWidth : 0
    function leftGroupNeed(level: int): real {
        const readings = resourcesGroup.anyShown && !root.goneAt("readings", level, 0) ? resourcesGroup.implicitWidth : 0;
        const song = !root.pillWanted ? 0 : root.goneAt("song", level, 0) ? mediaPill.least : Math.min(mediaPill.implicitWidth, Appearance.room(110));
        return readings + song > 0 ? readings + song + 2 * leftCenterGroup.padding + 3 * root.gap : 0;
    }
    function startNeed(level: int): real {
        return root.startEdge + (root.goneAt("title", level, 0) ? 0 : root.titleLeast + root.titleMargins) + root.leftGroupNeed(level) + root.groupGap;
    }
    function rightGroupNeed(level: int): real {
        return 2 * rightCenterGroupContent.padding + clockWidget.timeWidth
            + (Config.options.bar.verbose && !root.goneAt("date", 0, level) ? clockWidget.dateWidth : 0)
            + (Config.options.bar.verbose && !root.goneAt("tools", 0, level) ? utilButtons.implicitWidth + root.gap : 0)
            + (Battery.available && !root.goneAt("battery", 0, level) ? batteryIndicator.implicitWidth + root.gap : 0);
    }
    // the right edge; `now` = as wide as it is at this moment, in the middle of a movement too
    function endEdge(level: int, now: bool): real {
        const known = [rightSidebarButton, recButton, updatesButton, sysTray, edgeFiller, weatherSlot];
        const parts = [
            now ? rightSidebarButton.implicitWidth : indicatorsRowLayout.target(root.goneAt("gaps", 0, level)) + indicatorsRowLayout.extra,
            recButton.visible ? recButton.need(root.goneAt("minutes", 0, level)) : 0,
            Updates.count > 0 && !root.goneAt("updates", 0, level) ? updatesButton.implicitWidth * (now ? updatesRoom.amount : 1) : 0,
            root.goneAt("trayArrow", 0, level) ? 0 : root.goneAt("tray", 0, level) ? Math.min(sysTray.foldedWidth, sysTray.openWidth) : sysTray.openWidth,
            weatherSlot.active && !root.goneAt("weather", 0, level) ? (weatherSlot.implicitWidth + root.gap) * (now ? weatherRoom.amount : 1) : 0
        ].filter(w => w > 0);
        for (const c of rightSectionRowLayout.children) // whatever else is put into that row counts and stays
            if (!known.includes(c) && c.visible && c.implicitWidth > 0) parts.push(c.implicitWidth);
        return parts.reduce((a, b) => a + b + root.gap, Appearance.rounding.screenRounding);
    }
    readonly property var needs: ({
        length: root.width, slack: Appearance.room(16), centred: true, soft: root.endOrder.indexOf("battery"),
        start: [0, 1, 2, 3].map(l => root.startNeed(l)),
        end: [0, 1, 2, 3, 4, 5, 6, 7, 8, 9].map(l => root.groupGap + root.rightGroupNeed(l) + root.endEdge(l, false)),
        cells: root.allCells, cell: workspacesWidget.workspaceButtonWidth,
        pad: 2 * middleCenterGroup.padding, least: 5
    })
    onNeedsChanged: {
        if (root.width <= 0) return;
        const p = BarRoom.plan(root.needs, root.plan);
        if (!BarRoom.same(p, root.plan)) root.plan = p;
    }
    readonly property int allCells: Math.round(workspacesWidget.implicitWidth / workspacesWidget.workspaceButtonWidth)
    readonly property int cells: Math.min(root.plan?.cells ?? 99, root.allCells)
    readonly property real workspacesSize: root.cells * workspacesWidget.workspaceButtonWidth + 2 * middleCenterGroup.padding
    readonly property real workspacesAt: Math.round(BarRoom.place(root.width, root.workspacesSize, root.needs.start[root.plan?.start ?? 0], root.needs.end[root.plan?.end ?? 0]))
    // the groups beside the workspaces are as wide as before, narrower where the edges need the room, never narrower than what they hold
    readonly property real leftGroupWidth: Math.max(root.leftGroupNeed(root.plan?.start ?? 0), Math.min(Appearance.sizes.barCenterSideModuleWidth,
        root.workspacesAt - root.groupGap - root.startEdge - (root.gone("title") ? 0 : root.titleLeast + root.titleMargins)))
    readonly property real rightGroupRoom: Math.min(Appearance.sizes.barCenterSideModuleWidth,
        root.width - root.workspacesAt - root.workspacesSize - root.groupGap - root.endEdge(root.plan?.end ?? 0, true))
    readonly property real rightGroupWidth: Math.max(root.rightGroupNeed(root.plan?.end ?? 0), Math.min(root.rightGroupRoom, rightGroupGlide.at))
    // narrower at once, wider with a movement, so the clock glides
    QtObject {
        id: rightGroupGlide
        property real at: Appearance.sizes.barCenterSideModuleWidth
        readonly property Anim move: Anim { target: rightGroupGlide; property: "at"; type: Anim.DefaultEffects }
    }
    onRightGroupRoomChanged: {
        rightGroupGlide.move.stop();
        if (root.rightGroupRoom <= rightGroupGlide.at) rightGroupGlide.at = root.rightGroupRoom;
        else { rightGroupGlide.move.to = root.rightGroupRoom; rightGroupGlide.move.start(); }
    }

    component VerticalBarSeparator: Rectangle {
        Layout.topMargin: Appearance.sizes.baseBarHeight / 3
        Layout.bottomMargin: Appearance.sizes.baseBarHeight / 3
        Layout.fillHeight: true
        implicitWidth: 1
        color: Appearance.colors.colOutlineVariant
    }

    // Background shadow
    Loader {
        active: Config.options.bar.showBackground && Config.options.bar.cornerStyle === 1 && Config.options.bar.floatStyleShadow
        anchors.fill: barBackground
        sourceComponent: StyledRectangularShadow {
            anchors.fill: undefined // The loader's anchors act on this, and this should not have any anchor
            target: barBackground
        }
    }
    // Background
    Rectangle {
        id: barBackground
        anchors {
            fill: parent
            margins: Config.options.bar.cornerStyle === 1 ? (Appearance.sizes.hyprlandGapsOut) : 0
        }
        color: Config.options.bar.showBackground ? Appearance.colors.colLayer0 : "transparent"
        radius: Config.options.bar.cornerStyle === 1 ? Appearance.rounding.windowRounding : 0
        border.width: Config.options.bar.cornerStyle === 1 ? 1 : 0
        border.color: Appearance.colors.colLayer0Border
    }

    FocusedScrollMouseArea { // Left side | scroll to change brightness
        id: barLeftSideMouseArea
        transform: Translate { id: leftShift }

        anchors {
            top: parent.top
            bottom: parent.bottom
            left: parent.left
            right: middleSection.left
        }
        implicitWidth: leftSectionRowLayout.implicitWidth
        implicitHeight: Appearance.sizes.baseBarHeight

        onScrollDown: Brightness.decreaseBrightness(root.brightnessMonitor) // this bar's screen
        onScrollUp: Brightness.increaseBrightness(root.brightnessMonitor)
        onMovedAway: GlobalStates.osdBrightnessOpen = false
        // clicking the top-left title does nothing (no AI/anime sidebar)

        // Visual content
        ScrollHint {
            reveal: barLeftSideMouseArea.hovered
            icon: Hyprsunset.gamma === 100 ? "brightness_medium" : "wb_twilight"
            tooltipText: Translation.tr("Scroll to change brightness")
            side: "left"
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
        }

        RowLayout {
            id: leftSectionRowLayout
            anchors.fill: parent
            spacing: 0

            AssistantButton { id: assistantButton; Layout.leftMargin: Appearance.spacing.s }
            ActiveWindow {
                Layout.leftMargin: Assistant.available ? Appearance.spacing.s : 10 + Appearance.rounding.screenRounding
                Layout.rightMargin: Appearance.rounding.screenRounding
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: !root.gone("title")
            }
        }
    }

    Row { // Middle section
        id: middleSection
        transform: Translate { id: middleShift }
        anchors {
            top: parent.top
            bottom: parent.bottom
            left: parent.left
            leftMargin: root.workspacesAt - root.groupGap - root.leftGroupWidth
        }
        spacing: Appearance.spacing.xs

        BarGroup {
            id: leftCenterGroup
            anchors.verticalCenter: parent.verticalCenter
            implicitWidth: root.leftGroupWidth
            // keeps its slot (no workspace jump) but fades out while it has nothing to show
            opacity: (resourcesGroup.visible || root.pillWanted) ? 1 : 0
            Behavior on opacity { Anim { type: Anim.DefaultEffects; baseDuration: 200 } }

            // DMS FadePresence: kept while it fades; caelestia ActiveWindow: Behavior on the size: 
            // both spacers always fill, the pill's width animates 0 <-> its width and it fades, so the
            // resources glide instead of jumping when playback starts / stops or the title changes
            Item { Layout.fillWidth: true }

            Resources { // each value hides only while a desktop widget on show already has it
                id: resourcesGroup
                hideCpu: root.desktopVisible && (WidgetRegistry.shows?.("cpu") ?? false)
                hideMemory: root.desktopVisible && (WidgetRegistry.shows?.("ram") ?? false)
                visible: anyShown && !root.gone("readings")
            }

            Media { // NexusOS media island pill (hides itself when nothing is playing)
                id: mediaPill
                visible: Layout.preferredWidth > 0.5
                clip: true
                // only what the readings leave free: a long title ran on over the desktop dots
                readonly property real room: leftCenterGroup.width - 2 * leftCenterGroup.padding - 3 * Appearance.spacing.xs - (resourcesGroup.visible ? resourcesGroup.implicitWidth : 0)
                readonly property real least: Appearance.spacing.s * 2 + 16 // the note alone, or the little visualizer
                property real wish: root.pillWanted ? Math.min(maxPillWidth, implicitWidth) : 0
                Layout.preferredWidth: Math.max(0, Math.min(wish, room)) // the room is a wall, only the wish moves
                Behavior on wish { Anim { type: Anim.DefaultSpatial } }
                opacity: root.dashHere || !root.pillWanted ? 0 : 1 // keeps its slot: nothing in the bar shifts
                Behavior on opacity { Anim { type: Anim.DefaultEffects; baseDuration: 160 } }
            }

            Item { Layout.fillWidth: true }
        }

        VerticalBarSeparator {
            visible: Config.options?.bar.borderless
        }

        BarGroup {
            id: middleCenterGroup
            anchors.verticalCenter: parent.verticalCenter
            padding: workspacesWidget.widgetPadding ?? 5

            Item { // a very narrow screen shows some of the desktops, the one in use always among them
                Layout.fillHeight: true
                implicitWidth: root.cells * workspacesWidget.workspaceButtonWidth
                implicitHeight: workspacesWidget.implicitHeight
                clip: root.cells < root.allCells
                Workspaces { // right-click toggles the overview in Workspaces.onPressed (the duplicate MouseArea is gone)
                    id: workspacesWidget
                    anchors { top: parent.top; bottom: parent.bottom; left: parent.left }
                    width: implicitWidth
                    anchors.leftMargin: -workspaceButtonWidth * Math.max(0, Math.min(workspaceIndexInGroup - Math.floor(root.cells / 2), root.allCells - root.cells))
                    Behavior on anchors.leftMargin { Anim { type: Anim.FastSpatial } }
                }
            }
        }

        VerticalBarSeparator {
            visible: Config.options?.bar.borderless
        }

        MouseArea {
            id: rightCenterGroup
            anchors.verticalCenter: parent.verticalCenter
            implicitWidth: root.rightGroupWidth
            implicitHeight: rightCenterGroupContent.implicitHeight

            onPressed: root.togglePanel() // on this bar's screen
            // the busiest click target gets the shared hover / press layer (caelestia StateLayer).
            // A passive HoverHandler: it never takes hover from the clock's own popup MouseArea.
            HoverHandler { id: clockGroupHover }
            HoverLayer {
                anchors.topMargin: 4; anchors.bottomMargin: 4
                radius: Appearance.rounding.small
                hovered: clockGroupHover.hovered
                pressed: rightCenterGroup.pressed || clockMouse.pressed
                visible: !root.dashHere
            }

            BarGroup {
                id: rightCenterGroupContent
                anchors.fill: parent
                ClockWidget {
                    id: clockWidget
                    showDate: Config.options.bar.verbose && !root.gone("date")
                    Layout.alignment: Qt.AlignVCenter
                    Layout.fillWidth: true
                    // not inside the MouseArea: there it takes the hover from the popup of the clock
                    HoverHandler { onHoveredChanged: Dashboard.hint(hovered, root.screen?.name ?? "") }
                    MouseArea { // the clock opens the Dashboard (the rest of the group: sidebar)
                        id: clockMouse
                        anchors.fill: parent
                        z: 10
                        cursorShape: Qt.PointingHandCursor
                        onPressed: Dashboard.toggle(root.screen?.name ?? "")
                    }
                }

                UtilButtons {
                    id: utilButtons
                    visible: Config.options.bar.verbose && !root.gone("tools")
                    Layout.alignment: Qt.AlignVCenter
                }

                BatteryIndicator {
                    id: batteryIndicator
                    visible: Battery.available && !root.gone("battery")
                    Layout.alignment: Qt.AlignVCenter
                }
            }
            // (macOS Control Center / GNOME quick settings keep the indicators and highlight the open
            // item): while the Dashboard is open here, the group stays, battery and buttons included, on an
            // "open" fill, the time included (an empty slot read as a glitch). No marker dot.
            Rectangle {
                anchors.fill: parent
                anchors.topMargin: 4; anchors.bottomMargin: 4
                radius: Appearance.rounding.small
                color: ColorUtils.transparentize(Appearance.colors.colOnLayer1, 0.88) // an M3 "pressed" state layer over the group
                opacity: root.dashHere ? 1 : 0
                visible: opacity > 0
                Behavior on opacity { Anim { type: Anim.DefaultEffects } }
            }
        }
    }

    FocusedScrollMouseArea { // Right side | scroll to change volume
        id: barRightSideMouseArea
        transform: Translate { id: rightShift }

        anchors {
            top: parent.top
            bottom: parent.bottom
            left: middleSection.right
            right: parent.right
        }
        implicitWidth: rightSectionRowLayout.implicitWidth
        implicitHeight: Appearance.sizes.baseBarHeight

        onScrollDown: Audio.decrementVolume();
        onScrollUp: Audio.incrementVolume();
        onMovedAway: GlobalStates.osdVolumeOpen = false;
        onPressed: event => {
            if (event.button === Qt.LeftButton) root.togglePanel(); 
        }

        // Visual content
        ScrollHint {
            reveal: barRightSideMouseArea.hovered
            icon: "volume_up"
            tooltipText: Translation.tr("Scroll to change volume")
            side: "right"
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
        }

        RowLayout {
            id: rightSectionRowLayout
            anchors.fill: parent
            spacing: Appearance.spacing.xs
            layoutDirection: Qt.RightToLeft

            RippleButton { // Right sidebar button
                id: rightSidebarButton

                Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                Layout.rightMargin: Appearance.rounding.screenRounding
                Layout.fillWidth: false

                implicitWidth: indicatorsRowLayout.implicitWidth + 10 * 2
                implicitHeight: indicatorsRowLayout.implicitHeight + 5 * 2

                buttonRadius: Appearance.rounding.small // the bar's other hover boxes, not a pill
                colBackground: barRightSideMouseArea.hovered ? Appearance.colors.colLayer1Hover : ColorUtils.transparentize(Appearance.colors.colLayer1Hover, 1)
                colBackgroundHover: Appearance.colors.colLayer1Hover
                colRipple: Appearance.colors.colLayer1Active
                colBackgroundToggled: Appearance.colors.colSecondaryContainer
                colBackgroundToggledHover: Appearance.colors.colSecondaryContainerHover
                colRippleToggled: Appearance.colors.colSecondaryContainerActive
                toggled: GlobalStates.sidebarRightOpen || root.dashHere // opens the Dashboard while the sidebar is off
                property color colText: toggled ? Appearance.m3colors.m3onSecondaryContainer : Appearance.colors.colOnLayer0

                Behavior on colText {
                    animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
                }

                onPressed: root.togglePanel() 
                // the status button read as an unnamed button in Orca; its words are the hover tip's
                Accessible.name: Translation.tr("Quick settings")
                Accessible.description: statusTip.text
                Accessible.onPressAction: root.togglePanel()

                // the status icons in words (GNOME / macOS status menus name the
                // network); a PopupToolTip under the button, so it is not clipped by the bar surface
                PopupToolTip {
                    id: statusTip
                    extraVisibleCondition: rightSidebarButton.hovered && !root.dashHere
                    anchorEdges: Edges.Bottom
                    text: {
                        const p = [];
                        p.push(Network.statusText);
                        if (BluetoothStatus.available)
                            p.push(BluetoothStatus.connected ? Translation.tr("Bluetooth connected")
                                : BluetoothStatus.enabled ? Translation.tr("Bluetooth on") : Translation.tr("Bluetooth off"));
                        if (Audio.sink?.audio?.muted ?? false) p.push(Translation.tr("Sound muted"));
                        if (Audio.source?.audio?.muted ?? false) p.push(Translation.tr("Microphone muted"));
                        if (Notifications.silent) p.push(Notifications.dndText);
                        else if (Notifications.unread > 0) p.push(Translation.tr("%1 unread").arg(Notifications.unread));
                        return p.join(" · ");
                    }
                }

                RowLayout {
                    id: indicatorsRowLayout
                    anchors.centerIn: parent
                    property real realSpacing: root.gone("gaps") ? 8 : 16 // 4/8 px grid
                    // how wide the button will be when everything that is moving has arrived
                    function target(tight: bool): real {
                        const icon = networkIcon.implicitWidth;
                        const w = [Audio.sink?.audio?.muted ? icon : 0, Audio.source?.audio?.muted ? icon : 0, xkbIndicator.active ? xkbIndicator.implicitWidth : 0,
                            Notifications.silent || Notifications.unread > 0 ? notificationUnreadCount.implicitWidth : 0,
                            heartbeat.known ? 16 : 0, icon, BluetoothStatus.available ? bluetoothIcon.implicitWidth : 0].filter(x => x > 0);
                        return w.reduce((a, b) => a + b, 0) + (w.length - 1) * (tight ? 8 : 16) + 10 * 2;
                    }
// and what is still on its way out (a hidden icon closes with a movement)
                    readonly property real extra: [soundIcon, micIcon, bellIcon, heartbeat, bluetoothIcon].reduce((a, i) => a + (i.beside > 0 && !i.wanted ? i.beside * 16 + i.implicitWidth : 0), 0)
                    spacing: 0

                    Revealer {
                        id: soundIcon
                        readonly property bool wanted: reveal
                        reveal: Audio.sink?.audio?.muted ?? false
                        Layout.fillHeight: true
                        property real beside: reveal ? 1 : 0
                        Layout.rightMargin: beside * indicatorsRowLayout.realSpacing
                        Behavior on beside {
                            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                        }
                        MaterialSymbol {
                            text: "volume_off"
                            iconSize: Appearance.font.pixelSize.larger
                            color: rightSidebarButton.colText
                        }
                    }
                    Revealer {
                        id: micIcon
                        readonly property bool wanted: reveal
                        reveal: Audio.source?.audio?.muted ?? false
                        Layout.fillHeight: true
                        property real beside: reveal ? 1 : 0
                        Layout.rightMargin: beside * indicatorsRowLayout.realSpacing
                        Behavior on beside {
                            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                        }
                        MaterialSymbol {
                            text: "mic_off"
                            iconSize: Appearance.font.pixelSize.larger
                            color: rightSidebarButton.colText
                        }
                    }
                    HyprlandXkbIndicator {
                        id: xkbIndicator
                        Layout.alignment: Qt.AlignVCenter
                        Layout.rightMargin: indicatorsRowLayout.realSpacing
                        color: rightSidebarButton.colText
                    }
                    Revealer {
                        id: bellIcon
                        readonly property bool wanted: reveal
                        reveal: Notifications.silent || Notifications.unread > 0
                        Layout.fillHeight: true
                        property real beside: reveal ? 1 : 0
                        Layout.rightMargin: beside * indicatorsRowLayout.realSpacing
                        implicitHeight: reveal ? notificationUnreadCount.implicitHeight : 0
                        implicitWidth: reveal ? notificationUnreadCount.implicitWidth : 0
                        Behavior on beside {
                            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                        }
                        NotificationUnreadCount {
                            id: notificationUnreadCount
                        }
                    }
                    Item { // NexusOS server heartbeat (#2): one cookie = sshd + tunnel + Remote Desktop
                        id: heartbeat
                        Layout.alignment: Qt.AlignVCenter
                        implicitHeight: 16
                        readonly property bool known: DynamicIsland.serves
                        readonly property bool wanted: known
                        // reveals with an animated width (like the unread-count Revealer), no pop
                        implicitWidth: known ? 16 : 0
                        property real beside: known ? 1 : 0
                        Layout.rightMargin: beside * indicatorsRowLayout.realSpacing
                        opacity: known ? 1 : 0
                        visible: implicitWidth > 0.5
                        Behavior on implicitWidth { Anim { type: Anim.FastSpatial } }
                        Behavior on beside { Anim { type: Anim.FastSpatial } }
                        Behavior on opacity { Anim { type: Anim.FastEffects } }
                        MaterialShape {
                            id: heartShape
                            anchors.fill: parent
                            implicitSize: 16
                            shape: Shapes.of(DynamicIsland.healthy ? "good" : "alert")
                            color: DynamicIsland.healthy ? rightSidebarButton.colText : Appearance.colors.colError
                            transform: Scale { id: beatScale; origin.x: 8; origin.y: 8 }
                        }
                        SequentialAnimation { // one soft beat per server event; nothing runs in between
                            id: beatAnim
                            Anim { target: beatScale; properties: "xScale,yScale"; to: 1.45; type: Anim.FastEffects; baseDuration: 140 }
                            Anim { target: beatScale; properties: "xScale,yScale"; to: 1; type: Anim.DefaultSpatial; baseDuration: 420 }
                        }
                        Connections {
                            target: DynamicIsland
                            function onBeat() { beatAnim.restart(); }
                        }
                        // hover only (NoButton), so a click on the cookie opens the Dashboard like the rest
                        // of the button; the tip opens under the bar in plain words
                        // instead of raw systemd states ("SSH active · Tunnel inactive")
                        MouseArea { id: heartMouse; anchors.fill: parent; anchors.margins: -4; hoverEnabled: true; acceptedButtons: Qt.NoButton }
                        PopupToolTip {
                            extraVisibleCondition: heartMouse.containsMouse
                            anchorEdges: Config.options.bar.bottom ? Edges.Top : Edges.Bottom
                            function word(s) {
                                return s === "active" ? Translation.tr("on") : s === "activating" || s === "reloading" ? Translation.tr("starting")
                                    : s === "failed" ? Translation.tr("failed") : Translation.tr("off");
                            }
                            text: DynamicIsland.healthWords.every(w => w === "active") ? Translation.tr("Remote access on: SSH, tunnel and Remote Desktop")
                                : Translation.tr("SSH %1 · Tunnel %2 · Remote Desktop %3").arg(word(DynamicIsland.health.ssh))
                                    .arg(word(DynamicIsland.health.tunnel)).arg(word(DynamicIsland.health.rdp))
                        }
                    }
                    MaterialSymbol {
                        id: networkIcon
                        text: Network.materialSymbol
                        iconSize: Appearance.font.pixelSize.larger
                        color: rightSidebarButton.colText
                    }
                    MaterialSymbol {
                        // animated width instead of a pop when Bluetooth appears / goes
                        id: bluetoothIcon
                        readonly property bool wanted: BluetoothStatus.available
                        property real beside: BluetoothStatus.available ? 1 : 0
                        Layout.leftMargin: beside * indicatorsRowLayout.realSpacing
                        Layout.preferredWidth: BluetoothStatus.available ? implicitWidth : 0
                        opacity: BluetoothStatus.available ? 1 : 0
                        visible: Layout.preferredWidth > 0.5
                        clip: true
                        Behavior on Layout.preferredWidth { Anim { type: Anim.FastSpatial } }
                        Behavior on beside { Anim { type: Anim.FastSpatial } }
                        Behavior on opacity { Anim { type: Anim.FastEffects } }
                        text: BluetoothStatus.connected ? "bluetooth_connected" : BluetoothStatus.enabled ? "bluetooth" : "bluetooth_disabled"
                        iconSize: Appearance.font.pixelSize.larger
                        color: rightSidebarButton.colText
                    }
                }
            }

            RippleButton { // recording indicator; click stops (record.sh toggles)
                id: recButton
                visible: root.recStart > 0
                Layout.alignment: Qt.AlignVCenter
                Layout.fillWidth: false
                function need(tight: bool): real { return 10 + 10 * 2 + (tight ? 0 : 6 + recTime.implicitWidth); }
                implicitWidth: need(root.gone("minutes"))
                implicitHeight: recRow.implicitHeight + 5 * 2
                buttonRadius: Appearance.rounding.small
                colBackground: ColorUtils.transparentize(Appearance.colors.colLayer1Hover, 1)
                colBackgroundHover: Appearance.colors.colLayer1Hover
                colRipple: Appearance.colors.colLayer1Active
                onClicked: Quickshell.execDetached(["bash", Directories.recordScriptPath])
                Accessible.name: Translation.tr("Stop recording") 
                PopupToolTip {
                    extraVisibleCondition: recButton.hovered
                    anchorEdges: Config.options.bar.bottom ? Edges.Top : Edges.Bottom
                    text: Translation.tr("Stop recording")
                }
                RowLayout {
                    id: recRow
                    anchors.centerIn: parent
                    spacing: 6
                    Rectangle {
                        implicitWidth: 10
                        implicitHeight: 10
                        radius: 5
                        color: Appearance.m3colors.m3error
                    }
                    StyledText {
                        id: recTime
                        visible: !root.gone("minutes")
                        text: {
                            const s = Math.max(0, Math.floor((root.recNow - root.recStart) / 1000));
                            return `${Math.floor(s / 60)}:${String(s % 60).padStart(2, "0")}`;
                        }
                        font.family: Appearance.font.family.numbers
                        font.pixelSize: Appearance.font.pixelSize.small
                        color: Appearance.colors.colOnLayer0
                    }
                }
            }

            RippleButton { // a program shares the screen; click: which one, and Stop (GNOME Shell remoteAccess.js)
                id: shareButton
                visible: ScreenShare.shown
                Layout.alignment: Qt.AlignVCenter
                Layout.fillWidth: false
                implicitWidth: shareIcon.implicitWidth + 10 * 2
                implicitHeight: shareIcon.implicitHeight + 5 * 2
                buttonRadius: Appearance.rounding.small
                colBackground: ColorUtils.transparentize(Appearance.colors.colLayer1Hover, 1)
                colBackgroundHover: Appearance.colors.colLayer1Hover
                colRipple: Appearance.colors.colLayer1Active
                onClicked: ScreenShare.ask()
                Accessible.name: ScreenShare.line
                PopupToolTip {
                    extraVisibleCondition: shareButton.hovered
                    anchorEdges: Config.options.bar.bottom ? Edges.Top : Edges.Bottom
                    text: ScreenShare.line
                }
                MaterialSymbol {
                    id: shareIcon
                    anchors.centerIn: parent
                    text: "screen_share"
                    iconSize: Appearance.font.pixelSize.larger
                    color: Appearance.m3colors.m3error
                }
            }

            RippleButton { // updates waiting (DankMaterialShell SystemUpdate): icon and number, only while there are some
                id: updatesButton
                visible: Updates.count > 0 && updatesRoom.amount > 0
                RoomSlot { id: updatesRoom; wanted: !root.gone("updates") }
                opacity: updatesRoom.amount
                clip: updatesRoom.amount < 1
                Layout.alignment: Qt.AlignVCenter
                Layout.fillWidth: false
                implicitWidth: updatesRow.implicitWidth + 8 * 2
                Layout.preferredWidth: implicitWidth * updatesRoom.amount
                implicitHeight: updatesRow.implicitHeight + 5 * 2
                buttonRadius: Appearance.rounding.small
                colBackground: ColorUtils.transparentize(Appearance.colors.colLayer1Hover, 1)
                colBackgroundHover: Appearance.colors.colLayer1Hover
                colRipple: Appearance.colors.colLayer1Active
                readonly property string label: Updates.count === 1 ? Translation.tr("1 update available") : Translation.tr("%1 updates available").arg(Updates.count)
                onClicked: Quickshell.execDetached(["qs", "-c", "nexus", "ipc", "call", "settings", "open", "Updates"])
                Accessible.name: updatesButton.label
                PopupToolTip {
                    extraVisibleCondition: updatesButton.hovered
                    anchorEdges: Config.options.bar.bottom ? Edges.Top : Edges.Bottom
                    text: updatesButton.label
                }
                RowLayout {
                    id: updatesRow
                    anchors.centerIn: parent
                    spacing: Appearance.spacing.xs
                    MaterialSymbol { text: "system_update_alt"; iconSize: Appearance.font.pixelSize.larger; color: Appearance.colors.colOnLayer0 }
                    StyledText {
                        text: Updates.count
                        font.family: Appearance.font.family.numbers
                        font.pixelSize: Appearance.font.pixelSize.small
                        color: Appearance.colors.colOnLayer0
                    }
                }
            }

            SysTray {
                id: sysTray
                visible: !root.gone("trayArrow")
                folded: root.gone("tray") && foldedWidth < openWidth
                Layout.fillWidth: false
                Layout.fillHeight: true
                invertSide: Config?.options.bar.bottom
            }

            Item {
                id: edgeFiller
                Layout.fillWidth: true
                Layout.fillHeight: true
            }

            // Weather
            Loader {
                id: weatherSlot
                RoomSlot { id: weatherRoom; wanted: !root.gone("weather") }
                visible: active && weatherRoom.amount > 0
                opacity: weatherRoom.amount
                clip: weatherRoom.amount < 1
                Layout.preferredWidth: implicitWidth * weatherRoom.amount
                Layout.leftMargin: Appearance.spacing.xs * weatherRoom.amount
                active: Config.options.bar.weather.enable && !(WidgetRegistry.shows?.("weather") ?? false) // no duplicate of the desktop Sky widget

                sourceComponent: BarGroup {
                    WeatherBar {}
                }
            }
        }
    }

    // after an unlock the bar groups rise in, staggered 60 ms (left, middle, right)
    Component.onCompleted: if (Date.now() - (GlobalStates.lastUnlockAt ?? 0) < 1000) unlockEntrance.start()
    ParallelAnimation {
        id: unlockEntrance
        SequentialAnimation {
            ScriptAction { script: { barLeftSideMouseArea.opacity = 0; leftShift.y = -12; } }
            PauseAnimation { duration: 0 }
            ParallelAnimation {
                Anim { target: barLeftSideMouseArea; property: "opacity"; to: 1; type: Anim.DefaultEffects; baseDuration: 260 }
                Anim { target: leftShift; property: "y"; to: 0; type: Anim.EmphasizedDecel; baseDuration: 300 }
            }
        }
        SequentialAnimation {
            ScriptAction { script: { middleSection.opacity = 0; middleShift.y = -12; } }
            PauseAnimation { duration: Appearance.animation.motion.scaled(60) }
            ParallelAnimation {
                Anim { target: middleSection; property: "opacity"; to: 1; type: Anim.DefaultEffects; baseDuration: 260 }
                Anim { target: middleShift; property: "y"; to: 0; type: Anim.EmphasizedDecel; baseDuration: 300 }
            }
        }
        SequentialAnimation {
            ScriptAction { script: { barRightSideMouseArea.opacity = 0; rightShift.y = -12; } }
            PauseAnimation { duration: Appearance.animation.motion.scaled(120) }
            ParallelAnimation {
                Anim { target: barRightSideMouseArea; property: "opacity"; to: 1; type: Anim.DefaultEffects; baseDuration: 260 }
                Anim { target: rightShift; property: "y"; to: 0; type: Anim.EmphasizedDecel; baseDuration: 300 }
            }
        }
    }

    // NexusOS Dashboard, grown out of this bar's clock (only on the screen it was opened on)
    // while the Dashboard is open here, the bar's clock text has "flown into" its clock tile and the
    // media label steps aside (the Dashboard shows both); they fade back on close
    readonly property bool dashHere: Dashboard.open && Dashboard.screenName === (root.screen?.name ?? "")
    LazyLoader {
        id: dashLoader
        readonly property bool here: Dashboard.screenName === (root.screen?.name ?? "")
        readonly property bool wantedNow: here && Dashboard.mapped
        activeAsync: here && Dashboard.built // built in the background, in small steps, and kept
        onWantedNowChanged: if (wantedNow) active = true // opened before that was done: finish it now
        component: DashboardPanel {
            screen: root.screen ?? null
            anchorRect: {
                const p = clockWidget.mapToItem(null, 0, 0);
                if (!clockWidget.visible || clockWidget.width < 20 || p.x < 1) // not laid out yet: grow from top-centre
                    return Qt.rect((root.screen?.width ?? 1920) / 2 - 80, 6, 160, 28);
                return Qt.rect(p.x, p.y + 4, clockWidget.width, Math.max(28, clockWidget.height - 8));
            }
        }
    }
    // Orca heard nothing from the shell. GNOME Shell announces its OSD and notification banners; here the
    // bar on the active screen speaks each island event (volume, battery, glance notifications...) and every
    // full pop-up through Qt's AT-SPI announcement (Accessible.announce, Qt 6.8; a no-op without a screen reader)
    readonly property bool a11yHere: (root.screen?.name ?? "") === ActiveScreen.name
    Connections {
        target: DynamicIsland
        enabled: root.a11yHere
        function onCurrentChanged() {
            const e = DynamicIsland.current;
            if (!e) return;
            const words = [e.title, e.subtitle].filter(s => !!s).join(", ");
            if (words) root.Accessible.announce(words);
        }
    }
    Connections {
        target: Notifications
        enabled: root.a11yHere
        function onNotify(n) {
            if (!n?.popup) return; // glances are spoken by the island above; silenced ones stay quiet
            root.Accessible.announce([n.appName, n.summary, (n.body ?? "").replace(/<[^>]*>/g, "")].filter(s => !!s).join(". "),
                (n.urgency ?? 1) >= 2 ? Accessible.Assertive : Accessible.Polite);
        }
    }
}
