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
    readonly property bool pillWanted: root.useShortenedForm < 2 && MediaIsland.showPill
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
    property real useShortenedForm: (Appearance.sizes.barHellaShortenScreenWidthThreshold >= screen?.width) ? 2 : (Appearance.sizes.barShortenScreenWidthThreshold >= screen?.width) ? 1 : 0
    readonly property int centerSideModuleWidth: (useShortenedForm == 2) ? Appearance.sizes.barCenterSideModuleWidthHellaShortened : (useShortenedForm == 1) ? Appearance.sizes.barCenterSideModuleWidthShortened : Appearance.sizes.barCenterSideModuleWidth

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

            AssistantButton { Layout.leftMargin: Appearance.spacing.s }
            ActiveWindow {
                Layout.leftMargin: Assistant.available ? Appearance.spacing.s : 10 + Appearance.rounding.screenRounding
                Layout.rightMargin: Appearance.rounding.screenRounding
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: root.useShortenedForm === 0
            }
        }
    }

    Row { // Middle section
        id: middleSection
        transform: Translate { id: middleShift }
        anchors {
            top: parent.top
            bottom: parent.bottom
            horizontalCenter: parent.horizontalCenter
        }
        spacing: Appearance.spacing.xs

        BarGroup {
            id: leftCenterGroup
            anchors.verticalCenter: parent.verticalCenter
            implicitWidth: root.centerSideModuleWidth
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
                visible: anyShown
                alwaysShowAllResources: root.useShortenedForm === 2
                Layout.fillWidth: root.useShortenedForm === 2
            }

            Media { // NexusOS media island pill (hides itself when nothing is playing)
                id: mediaPill
                visible: Layout.preferredWidth > 0.5
                clip: true
                Layout.preferredWidth: root.pillWanted ? Math.min(maxPillWidth, implicitWidth) : 0
                Behavior on Layout.preferredWidth { Anim { type: Anim.DefaultSpatial } }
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

            Workspaces { // right-click toggles the overview in Workspaces.onPressed (the duplicate MouseArea is gone)
                id: workspacesWidget
                Layout.fillHeight: true
            }
        }

        VerticalBarSeparator {
            visible: Config.options?.bar.borderless
        }

        MouseArea {
            id: rightCenterGroup
            anchors.verticalCenter: parent.verticalCenter
            implicitWidth: root.centerSideModuleWidth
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
                    showDate: (Config.options.bar.verbose && root.useShortenedForm < 2)
                    Layout.alignment: Qt.AlignVCenter
                    Layout.fillWidth: true
                    MouseArea { // the clock opens the Dashboard (the rest of the group: sidebar)
                        id: clockMouse
                        anchors.fill: parent
                        z: 10
                        cursorShape: Qt.PointingHandCursor
                        onPressed: Dashboard.toggle(root.screen?.name ?? "")
                        HoverHandler { onHoveredChanged: Dashboard.hint(hovered, root.screen?.name ?? "") }
                    }
                }

                UtilButtons {
                    visible: (Config.options.bar.verbose && root.useShortenedForm === 0)
                    Layout.alignment: Qt.AlignVCenter
                }

                BatteryIndicator {
                    visible: (root.useShortenedForm < 2 && Battery.available)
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

                // the status icons in words after 600 ms of hover (GNOME / macOS status menus name the
                // network); a PopupToolTip under the button, so it is not clipped by the bar surface
                property bool tipArmed: false
                onHoveredChanged: tipArmed = false
                Timer {
                    running: rightSidebarButton.hovered && !rightSidebarButton.tipArmed && !root.dashHere
                    interval: 600
                    onTriggered: rightSidebarButton.tipArmed = true
                }
                PopupToolTip {
                    id: statusTip
                    extraVisibleCondition: rightSidebarButton.tipArmed && !root.dashHere
                    anchorEdges: Edges.Bottom
                    text: {
                        const p = [];
                        p.push(Network.ethernet ? Translation.tr("Wired network")
                            : Network.wifiStatus === "connected" ? (Network.networkName || Translation.tr("Wi-Fi"))
                            : Network.wifiStatus === "connecting" ? Translation.tr("Connecting to Wi-Fi")
                            : Network.wifiStatus === "disabled" ? Translation.tr("Wi-Fi off")
                            : Translation.tr("No network"));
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
                    property real realSpacing: 16 // 4/8 px grid
                    spacing: 0

                    Revealer {
                        reveal: Audio.sink?.audio?.muted ?? false
                        Layout.fillHeight: true
                        Layout.rightMargin: reveal ? indicatorsRowLayout.realSpacing : 0
                        Behavior on Layout.rightMargin {
                            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                        }
                        MaterialSymbol {
                            text: "volume_off"
                            iconSize: Appearance.font.pixelSize.larger
                            color: rightSidebarButton.colText
                        }
                    }
                    Revealer {
                        reveal: Audio.source?.audio?.muted ?? false
                        Layout.fillHeight: true
                        Layout.rightMargin: reveal ? indicatorsRowLayout.realSpacing : 0
                        Behavior on Layout.rightMargin {
                            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                        }
                        MaterialSymbol {
                            text: "mic_off"
                            iconSize: Appearance.font.pixelSize.larger
                            color: rightSidebarButton.colText
                        }
                    }
                    HyprlandXkbIndicator {
                        Layout.alignment: Qt.AlignVCenter
                        Layout.rightMargin: indicatorsRowLayout.realSpacing
                        color: rightSidebarButton.colText
                    }
                    Revealer {
                        reveal: Notifications.silent || Notifications.unread > 0
                        Layout.fillHeight: true
                        Layout.rightMargin: reveal ? indicatorsRowLayout.realSpacing : 0
                        implicitHeight: reveal ? notificationUnreadCount.implicitHeight : 0
                        implicitWidth: reveal ? notificationUnreadCount.implicitWidth : 0
                        Behavior on Layout.rightMargin {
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
                        // reveals with an animated width (like the unread-count Revealer), no pop
                        implicitWidth: known ? 16 : 0
                        Layout.rightMargin: known ? indicatorsRowLayout.realSpacing : 0
                        opacity: known ? 1 : 0
                        visible: implicitWidth > 0.5
                        Behavior on implicitWidth { Anim { type: Anim.FastSpatial } }
                        Behavior on Layout.rightMargin { Anim { type: Anim.FastSpatial } }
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
                        text: Network.materialSymbol
                        iconSize: Appearance.font.pixelSize.larger
                        color: rightSidebarButton.colText
                    }
                    MaterialSymbol {
                        // animated width instead of a pop when Bluetooth appears / goes
                        Layout.leftMargin: BluetoothStatus.available ? indicatorsRowLayout.realSpacing : 0
                        Layout.preferredWidth: BluetoothStatus.available ? implicitWidth : 0
                        opacity: BluetoothStatus.available ? 1 : 0
                        visible: Layout.preferredWidth > 0.5
                        clip: true
                        Behavior on Layout.preferredWidth { Anim { type: Anim.FastSpatial } }
                        Behavior on Layout.leftMargin { Anim { type: Anim.FastSpatial } }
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
                implicitWidth: recRow.implicitWidth + 10 * 2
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

            RippleButton { // updates waiting (DankMaterialShell SystemUpdate): icon and number, only while there are some
                id: updatesButton
                visible: Updates.count > 0
                Layout.alignment: Qt.AlignVCenter
                Layout.fillWidth: false
                implicitWidth: updatesRow.implicitWidth + 8 * 2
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
                visible: root.useShortenedForm === 0
                Layout.fillWidth: false
                Layout.fillHeight: true
                invertSide: Config?.options.bar.bottom
            }

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
            }

            // Weather
            Loader {
                Layout.leftMargin: Appearance.spacing.xs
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
            screen: root.screen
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
