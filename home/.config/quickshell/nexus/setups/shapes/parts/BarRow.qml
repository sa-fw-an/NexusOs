// From end4-pC (https://github.com/pctrade/end4-pC, GPL-3.0), modules/ii/bar (Media, Workspaces, ActiveWindow, DocktoPanel,
// Resource, WeatherBar and ClockWidget in their material style)
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets
import qs
import qs.services
import qs.services.core
import qs.services.dashboard
import qs.services.media
import qs.modules.common
import qs.modules.common.act
import qs.modules.common.functions
import qs.modules.common.models
import qs.modules.common.motion
import qs.modules.common.themeicons
import qs.modules.common.widgets
import qs.modules.ii.bar
import "../../../modules/ii/dock/pick.js" as Pick
import "../faces"

Item {
    id: root
    required property var screen
    readonly property string screenName: root.screen?.name ?? ""
    readonly property bool busy: tray.busy || root.dashHere
    readonly property bool dashHere: Dashboard.open && Dashboard.screenName === root.screenName
    PanelPress { id: dashPress; open: root.dashHere; onShow: Dashboard.show(root.screenName); onHide: Dashboard.hide() }
    PanelPress { id: cardPress; open: MediaIsland.open && MediaIsland.screenName === root.screenName; onShow: MediaIsland.show(root.screenName); onHide: MediaIsland.hide() }
    readonly property bool roomy: width >= 1600
    readonly property var tipSide: Config.options.bar.bottom ? Edges.Top : Edges.Bottom
    function rectOf(item: var): rect {
        for (let i = item; i; i = i.parent) i.x; // mapToItem does not say when it moves
        const p = item.mapToItem(null, 0, 0);
        return Qt.rect(p.x, 6, item.width, 28);
    }
    function clockRect(): rect { return root.rectOf(clockPill); }
    function songRect(): rect { return song.visible ? root.rectOf(song) : Qt.rect(root.width / 2 - 20, 6, 40, 28); }

    component Pill: Rectangle {
        implicitHeight: 32
        radius: 16
        color: Appearance.colors.colPrimaryContainer
    }
    component Divider: Rectangle { implicitWidth: 2; implicitHeight: 22; radius: 1; color: Appearance.colors.colPrimary; opacity: 0.6 }
    component Word: StyledText { shouldUseNumberFont: false; elide: Text.ElideRight; font.pixelSize: Math.min(15, Appearance.cardPx(13)); color: Appearance.colors.colOnPrimaryContainer }
    component Press: RippleButton {
        id: press
        property string glyph: ""
        property string tip: ""
        property color ink: Appearance.colors.colOnPrimaryContainer
        property real iconSize: 19
        property real iconFill: 0
        implicitWidth: 28
        implicitHeight: 28
        buttonRadius: 14
        colBackgroundHover: Qt.alpha(press.ink, 0.12)
        colRipple: Qt.alpha(press.ink, 0.2)
        Accessible.name: press.tip
        contentItem: MaterialSymbol { horizontalAlignment: Text.AlignHCenter; text: press.glyph; iconSize: press.iconSize; fill: press.iconFill; color: press.ink }
        PopupToolTip { extraVisibleCondition: press.hovered && press.tip !== ""; anchorEdges: root.tipSide; text: press.tip }
    }

    FocusedScrollMouseArea { // brightness on the left, volume on the right, as on the usual bar
        width: parent.width / 2
        height: parent.height
        readonly property var monitor: Brightness.getMonitorForScreen(root.screen)
        onScrollDown: Brightness.decreaseBrightness(monitor)
        onScrollUp: Brightness.increaseBrightness(monitor)
        onMovedAway: GlobalStates.osdVolumeOpen = false // one switch for both
    }
    FocusedScrollMouseArea {
        x: parent.width / 2
        width: parent.width / 2
        height: parent.height
        onScrollDown: Audio.decrementVolume()
        onScrollUp: Audio.incrementVolume()
        onMovedAway: GlobalStates.osdVolumeOpen = false
    }

    // ---- left: what plays, desktops
    Row {
        id: left
        anchors { left: parent.left; leftMargin: 10; verticalCenter: parent.verticalCenter }
        spacing: 10

        Pill {
            id: song
            anchors.verticalCenter: parent.verticalCenter
            visible: MediaIsland.showPill
            width: songRow.implicitWidth + 7
            Row {
                id: songRow
                x: 3
                anchors.verticalCenter: parent.verticalCenter
                spacing: 7
                Cover { width: 26; height: 26; pixels: 52; live: song.visible; topLeft: 13; topRight: 13; bottomLeft: 13; bottomRight: 13; anchors.verticalCenter: parent.verticalCenter }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    readonly property real most: Appearance.room(root.roomy ? 150 : 110)
                    width: Math.min(most, Math.max(artist.implicitWidth, title.implicitWidth))
                    spacing: -4
                    Word { id: artist; width: parent.width; visible: text !== ""; text: MediaIsland.artist; font.pixelSize: Math.min(14, Appearance.cardPx(12)) }
                    Word { id: title; width: parent.width; text: MediaIsland.title; font.weight: Font.Medium }
                }
                Rectangle {
                    visible: !!MediaIsland.player
                    anchors.verticalCenter: parent.verticalCenter
                    width: 42
                    height: 24
                    radius: 12
                    color: playArea.containsMouse ? Appearance.colors.colPrimaryHover : Appearance.colors.colPrimary
                    MaterialSymbol { anchors.centerIn: parent; text: MprisController.isPlaying ? "pause" : "play_arrow"; fill: 1; iconSize: 18; color: Appearance.colors.colOnPrimary }
                }
                Press { visible: !!MediaIsland.player; anchors.verticalCenter: parent.verticalCenter; implicitWidth: 26; implicitHeight: 26; glyph: "skip_next"; iconFill: 1; enabled: MprisController.canGoNext; tip: Translation.tr("Next"); onClicked: MprisController.next() }
            }
            MouseArea { // cover and words open the player card
                width: parent.width - (MediaIsland.player ? 90 : 0)
                height: parent.height
                cursorShape: Qt.PointingHandCursor
                acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                onPressed: cardPress.press()
                onClicked: event => event.button === Qt.MiddleButton ? MprisController.togglePlaying() : cardPress.click()
                Accessible.role: Accessible.Button
                Accessible.name: Translation.tr("Media controls")
            }
            MouseArea {
                id: playArea
                visible: !!MediaIsland.player
                x: parent.width - 82
                width: 46
                height: parent.height
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: MprisController.togglePlaying()
                Accessible.role: Accessible.Button
                Accessible.name: MprisController.isPlaying ? Translation.tr("Pause") : Translation.tr("Play")
            }
        }
        Divider { anchors.verticalCenter: parent.verticalCenter; visible: song.visible }

        Row { // desktops: the ones in use and at least four
            id: desks
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6
            WorkspaceModel { id: model; monitor: Hyprland.monitorFor(root.screen) }
            readonly property int shown: {
                let n = 4;
                for (let i = 0; i < model.shownCount; i++) if (model.occupied[i] || model.getWorkspaceIdAt(i) === model.activeWorkspace) n = Math.max(n, i + 1);
                return Math.min(n, model.shownCount);
            }
            function go(where: string): void { Hyprland.dispatch(`hl.dsp.focus({workspace = ${where}, on_current_monitor = true})`); }
            Repeater {
                model: desks.shown
                Rectangle {
                    id: desk
                    required property int index
                    readonly property int number: model.getWorkspaceIdAt(index)
                    readonly property bool active: number === model.activeWorkspace
                    readonly property bool used: model.occupied[index] ?? false
                    width: 28
                    height: 28
                    radius: 14
                    color: active ? Appearance.colors.colPrimary : used ? Appearance.colors.colPrimaryContainer : ColorUtils.transparentize(Appearance.colors.colPrimaryContainer, deskArea.containsMouse ? 0.4 : 1)
                    Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
                    StyledText {
                        anchors.centerIn: parent
                        text: desk.number
                        font.pixelSize: Appearance.cardPx(15)
                        font.weight: desk.active ? Font.Bold : Font.Normal
                        color: desk.active ? Appearance.colors.colOnPrimary : desk.used ? Appearance.colors.colOnPrimaryContainer : Appearance.colors.colOnLayer1
                        opacity: desk.active || desk.used ? 1 : 0.9
                    }
                    MouseArea {
                        id: deskArea
                        anchors.fill: parent
                        anchors.margins: -3
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onPressed: event => event.button === Qt.RightButton ? Hyprland.dispatch(`hl.dsp.event("mc:toggle")`) : desks.go(String(desk.number))
                        onWheel: event => {
                            const n = ScrollUtils.steps("desktops", "", event) * (ScrollUtils.natural(event) ? -1 : 1);
                            for (let i = 0; i < Math.abs(n); i++) Hyprland.dispatch(`function() NXG.step(${n > 0 ? -1 : 1}) end`);
                        }
                        Accessible.role: Accessible.Button
                        Accessible.name: HyprlandData.deskName(desk.number)
                    }
                    PopupToolTip { extraVisibleCondition: deskArea.containsMouse; anchorEdges: root.tipSide; text: HyprlandData.shortDeskName(desk.number) }
                }
            }
        }
    }

    // ---- middle: the window in front, running programs
    Row {
        id: middle
        readonly property real most: 2 * Math.min(root.width / 2 - left.anchors.leftMargin - left.width, root.width / 2 - right.width - 10) - 32
        x: Math.round((root.width - width) / 2)
        anchors.verticalCenter: parent.verticalCenter
        spacing: 12
        ActiveWindow {
            id: front
            anchors.verticalCenter: parent.verticalCenter
            height: 36
            width: Math.max(60, Math.min(root.roomy ? 260 : 160, middle.most - apps.width - 26, Math.max(appName.advanceWidth, titleName.advanceWidth) + 6))
            TextMetrics { id: appName; font.pixelSize: Appearance.font.pixelSize.smaller; font.family: Appearance.font.family.main; text: front.appText }
            TextMetrics { id: titleName; font.pixelSize: Appearance.font.pixelSize.small; font.family: Appearance.font.family.main; text: front.titleText }
        }
        Divider { anchors.verticalCenter: parent.verticalCenter; visible: apps.count > 0 }
        Row {
            id: apps
            property alias count: running.count
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4
            readonly property var groups: {
                const by = {}, out = [];
                for (const t of ToplevelManager.toplevels.values) {
                    if (!t.appId || AppSearch.ignored(t.appId)) continue;
                    const k = t.appId.toLowerCase();
                    if (!by[k]) out.push(by[k] = { key: k, id: t.appId, windows: [] });
                    by[k].windows.push(t);
                }
                return out;
            }
            Repeater {
                id: running
                model: ScriptModel { values: apps.groups.map(g => g.key) } // keys: with new objects ScriptModel gives icons each other's app
                Item {
                    id: app
                    required property string modelData
                    readonly property var group: apps.groups.find(g => g.key === app.modelData) ?? { id: app.modelData, windows: [] }
                    readonly property bool front: group.windows.some(w => w.activated)
                    readonly property string label: DesktopEntries.heuristicLookup(group.id)?.name ?? group.id
                    width: 30
                    height: 38
                    IconImage {
                        anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 4 }
                        implicitSize: 24
                        source: ThemeIcons.path(AppSearch.guessIcon(app.group.id), "application-x-executable")
                        scale: appArea.pressed ? 0.9 : appArea.containsMouse ? 1.12 : 1
                        Behavior on scale { Anim { type: Anim.FastSpatial } }
                    }
                    Row {
                        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 2 }
                        spacing: 3
                        Repeater {
                            model: Math.min(3, app.group.windows.length)
                            Rectangle { required property int index; width: app.front && index === 0 ? 10 : 4; height: 4; radius: 2; color: app.front ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer1 }
                        }
                    }
                    MouseArea {
                        id: appArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                        onClicked: event => {
                            if (event.button === Qt.MiddleButton) app.newWindow();
                            else app.focusNext();
                        }
                        Accessible.role: Accessible.Button
                        Accessible.name: app.label
                    }
                    function newWindow() { // the app's own "New window" where it has one
                        const e = DesktopEntries.heuristicLookup(app.group.id);
                        const action = (e?.actions ?? []).find(a => /^new[-_]?window$/i.test(a.id ?? "")) ?? e;
                        if (!e) return Act.say(Translation.tr("Couldn't open %1").arg(app.label), Translation.tr("It isn't in the list of apps."));
                        if (e.runInTerminal) Act.launch(["xdg-terminal-exec"].concat(action.command), Translation.tr("Couldn't open %1").arg(e.name)); // execute() leaves out "Terminal=true"
                        else if (e.workingDirectory || action.command.length === 0) action.execute();
                        else Act.launch(action.command, Translation.tr("Couldn't open %1").arg(e.name)); // execute() says nothing when the program is not there
                    }
                    function focusNext(): void {
                        const all = app.group.windows.map(t => {
                            const a = `0x${t.HyprlandToplevel?.address ?? ""}`, w = HyprlandData.windowByAddress[a];
                            return { addr: a, hist: w?.focusHistoryID ?? 999, min: w?.workspace?.name === "special:minimized", active: t.activated };
                        });
                        const a = Pick.pick(all), min = all.find(w => w.addr === a)?.min;
                        if (a === "" || a === "0x") return;
                        const back = `if NXMIN then NXMIN.restore("${a}") else hl.dispatch(hl.dsp.window.move({ workspace = ${model.activeWorkspace}, follow = false, window = "address:${a}" })) end; `;
                        Hyprland.dispatch(`function() ${min ? back : ActiveScreen.bringLua(a)}hl.dispatch(hl.dsp.focus({ window = "address:${a}" })); hl.dispatch(hl.dsp.window.bring_to_top()) end`);
                    }
                    PopupToolTip { extraVisibleCondition: appArea.containsMouse; anchorEdges: root.tipSide; text: app.group.windows.length > 1 ? `${app.label} · ${app.group.windows.length}` : app.label }
                }
            }
        }
    }

    // ---- right: tray, state, readings, weather, time
    Row {
        id: right
        anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
        spacing: 6

        SysTray { id: tray; anchors.verticalCenter: parent.verticalCenter; height: 32; showSeparator: false; invertSide: Config.options.bar.bottom }

        Press {
            visible: Updates.count > 0
            anchors.verticalCenter: parent.verticalCenter
            glyph: "system_update_alt"
            ink: Appearance.colors.colOnLayer0
            tip: Updates.count === 1 ? Translation.tr("1 update available") : Translation.tr("%1 updates available").arg(Updates.count)
            onClicked: Quickshell.execDetached(["qs", "-c", "nexus", "ipc", "call", "settings", "open", "Updates"])
        }
        Press {
            visible: ScreenShare.shown
            anchors.verticalCenter: parent.verticalCenter
            glyph: "screen_share"
            ink: Appearance.colors.colError
            tip: ScreenShare.line
            onClicked: ScreenShare.ask()
        }

        Pill { // tools
            visible: root.roomy || Recording.active // a recording always shows, and can be stopped
            anchors.verticalCenter: parent.verticalCenter
            width: tools.implicitWidth + 8
            Row {
                id: tools
                anchors.centerIn: parent
                spacing: 2
                Press { glyph: "screenshot_region"; tip: Translation.tr("Take a screenshot of an area"); onClicked: Quickshell.execDetached(["qs", "-p", Quickshell.shellPath(""), "ipc", "call", "region", "screenshot"]) }
                Press {
                    glyph: Recording.active ? "stop_circle" : "screen_record"
                    iconFill: Recording.active ? 1 : 0
                    ink: Recording.active ? Appearance.colors.colError : Appearance.colors.colOnPrimaryContainer
                    tip: Recording.active ? Translation.tr("Stop recording") : Translation.tr("Record the screen")
                    onClicked: Recording.active ? Recording.stop() : Quickshell.execDetached(["bash", Directories.recordScriptPath])
                }
            }
        }

        Pill { // processor, memory, battery
            id: readings
            anchors.verticalCenter: parent.verticalCenter
            color: Appearance.colors.colTertiaryContainer
            width: rings.implicitWidth + 8
            ServiceRef { service: ResourceUsage; active: readings.visible }
            component Ring: Item {
                id: ring
                property real value: 0
                property bool known: true
                property bool alarm: false
                property string icon: ""
                property string tip: ""
                property string page: ""
                width: 28
                height: 28
                CircularProgress { anchors.centerIn: parent; implicitSize: 25; lineWidth: 2; value: ring.known ? ring.value : 0; enableAnimation: false; colPrimary: ring.alarm ? Appearance.colors.colError : Appearance.colors.colTertiary; colSecondary: Qt.alpha(Appearance.colors.colOnTertiaryContainer, 0.2) }
                MaterialSymbol { anchors.centerIn: parent; text: ring.icon; iconSize: 14; fill: 1; color: ring.alarm ? Appearance.colors.colError : Appearance.colors.colOnTertiaryContainer }
                MouseArea {
                    id: ringArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: ring.page ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: if (ring.page) Quickshell.execDetached(["qs", "-c", "nexus", "ipc", "call", "settings", "open", ring.page])
                }
                PopupToolTip { extraVisibleCondition: ringArea.containsMouse; anchorEdges: root.tipSide; text: ring.tip }
                Accessible.role: ring.page ? Accessible.Button : Accessible.StaticText
                Accessible.name: ring.tip
                Accessible.onPressAction: ringArea.clicked(null)
            }
            Row {
                id: rings
                anchors.centerIn: parent
                spacing: 2
                Ring { icon: "planner_review"; value: ResourceUsage.cpuUsage; known: ResourceUsage.cpuReady; tip: `${Translation.tr("CPU")} ${ResourceUsage.cpuText}` }
                Ring { icon: "memory"; value: ResourceUsage.memoryUsedPercentage; known: ResourceUsage.ready; tip: `${Translation.tr("RAM")} ${ResourceUsage.memoryText}` }
                Ring {
                    visible: Battery.available
                    icon: Battery.isCharging ? "bolt" : Battery.onAc ? "power" : Icons.getBatteryIcon(Math.round(Battery.percentage * 100))
                    value: Battery.percentage
                    alarm: Battery.isLowAndNotCharging
                    tip: Translation.tr("Battery %1%").arg(Math.round(Battery.percentage * 100)) + (Battery.isCharging ? ` · ${Translation.tr("charging")}` : Battery.onAc ? ` · ${Translation.tr("plugged in")}` : "")
                    page: "Power"
                }
                StyledText { visible: Battery.available; anchors.verticalCenter: parent.verticalCenter; rightPadding: 6; text: `${Math.round(Battery.percentage * 100)}%`; font.pixelSize: Appearance.cardPx(14); font.weight: Font.Medium; color: Appearance.colors.colOnTertiaryContainer }
            }
        }

        Pill { // network, Bluetooth, sound, messages: opens the Dashboard
            id: state
            readonly property bool muted: Audio.sink?.audio?.muted ?? false
            anchors.verticalCenter: parent.verticalCenter
            width: signs.implicitWidth + 20
            color: root.dashHere ? Appearance.colors.colPrimary : stateArea.containsMouse ? Appearance.colors.colPrimaryContainerHover : Appearance.colors.colPrimaryContainer
            Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
            component Mark: MaterialSymbol { anchors.verticalCenter: parent.verticalCenter; iconSize: 18; color: root.dashHere ? Appearance.colors.colOnPrimary : Appearance.colors.colOnPrimaryContainer }
            Row {
                id: signs
                anchors.centerIn: parent
                spacing: 9
                Mark { text: Network.materialSymbol }
                Mark { visible: BluetoothStatus.available; text: BluetoothStatus.connected ? "bluetooth_connected" : BluetoothStatus.enabled ? "bluetooth" : "bluetooth_disabled" }
                Mark { text: state.muted ? "volume_off" : "volume_up" }
                Mark { visible: Audio.mic?.muted ?? false; text: "mic_off" }
                Mark {
                    visible: Notifications.silent || Notifications.unread > 0
                    text: Notifications.silent ? "notifications_paused" : "notifications_unread"
                    fill: Notifications.silent ? 0 : 1
                }
                HyprlandXkbIndicator { anchors.verticalCenter: parent.verticalCenter; color: Appearance.colors.colOnPrimaryContainer }
            }
            MouseArea { id: stateArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onPressed: dashPress.press(); onClicked: dashPress.click() }
            PopupToolTip {
                extraVisibleCondition: stateArea.containsMouse && !root.dashHere
                anchorEdges: root.tipSide
                text: [Network.statusText, !BluetoothStatus.available ? "" : BluetoothStatus.connected ? Translation.tr("Bluetooth connected") : BluetoothStatus.enabled ? Translation.tr("Bluetooth on") : Translation.tr("Bluetooth off"),
                    state.muted ? Translation.tr("Sound muted") : "", Audio.mic?.muted ? Translation.tr("Microphone muted") : "",
                    Notifications.silent ? Notifications.dndText : Notifications.unread > 0 ? Translation.tr("%1 unread").arg(Notifications.unread) : ""].filter(s => s).join(" · ")
            }
            Accessible.role: Accessible.Button
            Accessible.name: Translation.tr("Quick settings")
            Accessible.onPressAction: dashPress.click()
        }
        Divider { anchors.verticalCenter: parent.verticalCenter }

        Pill {
            id: weather
            visible: root.width >= Appearance.room(1300) && Weather.hasData
            anchors.verticalCenter: parent.verticalCenter
            width: weatherRow.implicitWidth + 14
            Uses { service: Weather; active: root.width >= Appearance.room(1300) }
            Row {
                id: weatherRow
                x: 11
                anchors.verticalCenter: parent.verticalCenter
                spacing: 7
                Word { anchors.verticalCenter: parent.verticalCenter; text: Weather.hasData ? Weather.data.temp : ""; font.pixelSize: Appearance.cardPx(15) }
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 26
                    height: 26
                    radius: 13
                    color: Appearance.colors.colPrimary
                    MaterialSymbol { anchors.centerIn: parent; text: Weather.condition.icon; iconSize: 17; fill: 1; color: Appearance.colors.colOnPrimary }
                }
            }
            MouseArea { id: weatherArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Dashboard.show(root.screenName, "weather") }
            PopupToolTip { extraVisibleCondition: weatherArea.containsMouse && !root.dashHere; anchorEdges: root.tipSide; text: `${Weather.conditionText} · ${Weather.placeName}` }
            Accessible.role: Accessible.Button
            Accessible.name: `${Translation.tr("Weather")}: ${Weather.hasData ? Weather.data.temp : ""}, ${Weather.conditionText}`
            Accessible.onPressAction: Dashboard.show(root.screenName, "weather")
        }
        Pill {
            id: clockPill
            anchors.verticalCenter: parent.verticalCenter
            width: clockRow.implicitWidth + 14
            Row {
                id: clockRow
                x: 11
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8
                Word { anchors.verticalCenter: parent.verticalCenter; visible: root.width >= Appearance.room(1300); text: DateTime.longDate; font.pixelSize: Appearance.cardPx(15) }
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: timeText.implicitWidth + 18
                    height: 26
                    radius: 13
                    color: clockArea.containsMouse ? Appearance.colors.colPrimaryHover : Appearance.colors.colPrimary
                    Word { id: timeText; anchors.centerIn: parent; text: DateTime.clockTime; font.features: ({ "tnum": 1 }); font.pixelSize: Appearance.cardPx(15); font.weight: Font.Bold; color: Appearance.colors.colOnPrimary }
                }
            }
            MouseArea {
                id: clockArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onPressed: dashPress.press()
                onClicked: dashPress.click()
                onContainsMouseChanged: Dashboard.hint(containsMouse, root.screenName)
                ClockWidgetPopup { hoverTarget: clockArea }
            }
            Accessible.role: Accessible.Button
            Accessible.name: DateTime.time + ", " + DateTime.longDate
            Accessible.onPressAction: dashPress.click()
        }
    }
}
