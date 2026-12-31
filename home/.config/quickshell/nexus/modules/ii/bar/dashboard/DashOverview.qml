pragma ComponentBehavior: Bound
import qs
import qs.services
import qs.services.core
import qs.services.media
import qs.services.dashboard
import qs.services.shapes
import qs.modules.common
import qs.modules.common.motion
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.ii.background.widgets
import qs.modules.ii.background.widgets.kit
import qs.modules.ii.bar.dashboard.menu
import qs.modules.ii.bar.dashboard.notifs
import qs.modules.ii.bar.dashboard.power
import qs.modules.ii.bar.dashboard.rows
import qs.modules.ii.bar.dashboard.tiles
import qs.modules.common.widgets.surface
import qs.modules.common.effects
import qs.modules.common.widgets.states
import qs.modules.common.widgets.events
import qs.modules.common.motion
import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import Quickshell.Services.Mpris
import qs.modules.common.themeicons

// Overview: stacked clock, user, sliders | calendar, weather, system | now playing, toggles, notifications.
// No date chip (the bar shows the date right above).
Item {
    id: root
    property string hostName: ""
    ServiceRef { service: ResourceUsage; active: root.visible } // CPU/RAM gauges poll only while the dashboard shows
    FileView { // the machine's name, not the compositor's
        path: "/etc/hostname"
        watchChanges: true
        onFileChanged: reload()
        printErrors: false
        onLoaded: root.hostName = text().trim()
    }
    signal openTab(string name)
    readonly property real gap: 12

    RowLayout {
        anchors.fill: parent
        spacing: root.gap

        // ===== column A =====
        ColumnLayout {
            Layout.fillWidth: false
            Layout.preferredWidth: Appearance.room(236)
            Layout.maximumWidth: Appearance.room(236)
            Layout.fillHeight: true
            spacing: root.gap

            DashCard { // the cookie clock, condensed: cookie face, stacked expressive numerals, day bubble
                id: clockCard
                order: 0
                LayoutMirroring.enabled: false // clock face
                LayoutMirroring.childrenInherit: true
                Layout.fillWidth: true
                Layout.preferredHeight: Appearance.room(214)
                pad: 8
                SystemClock { id: clock; precision: SystemClock.Seconds; enabled: root.visible }
                readonly property bool twelve: /a/i.test(Config.options?.time.format ?? "")
                readonly property int sides: Config.options.background.widgets.clock.cookie.sides > 2 ? Config.options.background.widgets.clock.cookie.sides : 12
                MaterialCookie {
                    id: clockFace
                    anchors.centerIn: parent
                    implicitSize: 190
                    sides: clockCard.sides
                    color: Appearance.colors.colPrimaryContainer
                }
                Item { // seconds: a dot travelling just inside the cookie rim (the clock's "dot" second hand)
                    anchors.centerIn: clockFace
                    width: clockFace.width; height: clockFace.height
                    rotation: clock.date.getSeconds() * 6
                    Behavior on rotation { RotationAnimation { duration: Appearance.animation.motion.scaled(Appearance.animation.motion.normal); direction: RotationAnimation.Clockwise; easing.type: Easing.BezierSpline; easing.bezierCurve: Appearance.animationCurves.standard } } // tokens
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 14
                        width: 10; height: 10; radius: 5
                        color: Appearance.colors.colPrimary
                    }
                }
                Column {
                    id: clockNumerals
                    anchors.centerIn: clockFace
                    anchors.verticalCenterOffset: clockCard.twelve ? -6 : 0
                    spacing: -16
                    Repeater {
                        model: {
                            const h = clock.date.getHours(), m = clock.date.getMinutes();
                            const hv = clockCard.twelve ? (h % 12 || 12) : h;
                            // pad the hour only in 24-hour mode ("4", not "04")
                            return [!clockCard.twelve && hv < 10 ? `0${hv}` : `${hv}`, m < 10 ? `0${m}` : `${m}`];
                        }
                        StyledText {
                            required property string modelData
                            required property int index
                            x: (clockNumerals.width - width) / 2
                            text: modelData
                            color: index === 0 ? Appearance.colors.colOnPrimaryContainer : Appearance.readableInk(ColorUtils.mix(Appearance.colors.colPrimary, Appearance.colors.colOnPrimaryContainer, 0.6), [Appearance.colors.colPrimaryContainer])
                            font.family: Appearance.font.family.expressive
                            font.weight: Font.Bold
                            font.pixelSize: 58
                            font.letterSpacing: Appearance.font.digitSpacing(58)
                            leftPadding: font.letterSpacing // the space after the last digit, so the pair stays centred
                        }
                    }
                }
                StyledText { // AM / PM under the numerals, centred (12 h clocks only)
                    visible: clockCard.twelve
                    anchors.horizontalCenter: clockFace.horizontalCenter
                    anchors.top: clockNumerals.bottom
                    anchors.topMargin: -6
                    text: clock.date.getHours() < 12 ? "AM" : "PM"
                    color: Appearance.colors.colOnPrimaryContainer
                    font.family: Appearance.font.family.expressive
                    font.weight: Font.Bold
                    font.pixelSize: Appearance.font.pixelSize.smallie
                    font.letterSpacing: 1
                }
            }

            DashCard { // user
                order: 1
                Layout.fillWidth: true
                Layout.preferredHeight: Appearance.room(76)
                pad: 12
                RowLayout {
                    anchors.fill: parent
                    spacing: Appearance.spacing.m
                    Item {
                        implicitWidth: 52
                        implicitHeight: 52
                        MaterialShape {
                            id: avatarShape
                            anchors.fill: parent
                            implicitSize: 52
                            shape: MaterialShape.Shape.Cookie9Sided
                            color: Appearance.colors.colPrimaryContainer
                        }
                        StyledText {
                            anchors.centerIn: parent
                            visible: face.status !== Image.Ready
                            text: (Array.from(SystemInfo.username || "?")[0] ?? "?").toUpperCase() // code point, not half an emoji
                            color: Appearance.colors.colOnPrimaryContainer
                            font.pixelSize: Appearance.font.pixelSize.huge
                            font.variableAxes: Appearance.font.variableAxes.title
                        }
                        Image {
                            id: face
                            anchors.fill: parent
                            source: SystemInfo.picture // the letter stays without one
                            sourceSize: Qt.size(104, 104)
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            visible: false
                        }
                        OpacityMask {
                            anchors.fill: parent
                            visible: face.status === Image.Ready
                            source: face
                            maskSource: avatarShape
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        StyledText {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: SystemInfo.username
                            color: Appearance.colors.colOnSurface
                            font.pixelSize: Appearance.font.pixelSize.normal
                            font.variableAxes: Appearance.font.variableAxes.title
                        }
                        Repeater { // two lines, each its own text: together they were neither cut to the width nor read in their own direction
                            model: [root.hostName || SystemInfo.distroName, Translation.tr("Up %1").arg(DateTime.uptime)]
                            StyledText {
                                required property string modelData
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                text: modelData
                                color: Appearance.colors.colOnSurfaceVariant
                                font.pixelSize: Appearance.font.pixelSize.smallie
                                fontSizeMode: Text.HorizontalFit
                                minimumPixelSize: Appearance.font.pixelSize.smallest
                            }
                        }
                    }
                    HeaderIconButton { // (DMS control centre: the edit button sits in the user row)
                        icon: "edit"
                        tooltip: Translation.tr("Edit quick toggles")
                        iconColor: Appearance.colors.colOnSurfaceVariant
                        onClicked: root.picker = root.picker === "tiles" ? "" : "tiles"
                    }
                }
            }

            DashCard { // sliders
                order: 2
                id: slidersCard
                Layout.fillWidth: true
                Layout.fillHeight: true
                readonly property var mon: {
                    // the screen the Dashboard is open on, not the focused one
                    const m = Brightness.monitors.find(x => x.screen?.name === Dashboard.screenName) ?? Brightness.getMonitorForScreen(ActiveScreen.screen);
                    return m?.available ? m : Brightness.monitors.find(x => x.internal) ?? null;
                }
                RowLayout {
                    anchors.fill: parent
                    anchors.bottomMargin: Appearance.room(38) // room for the two-line value / name under each slider
                    spacing: 0
                    Item { Layout.fillWidth: true }
                    DashVSlider {
                        Layout.fillHeight: true
                        icon: (Audio.sink?.audio?.muted ?? false) ? "volume_off" : "volume_up"
                        label: Translation.tr("Volume")
                        enabled: !!Audio.sink?.audio
                        opacity: enabled ? 1 : 0.4
                        mutable: true
                        muted: Audio.sink?.audio?.muted ?? false
                        value: Math.min(1, Audio.sink?.audio?.volume ?? 0)
                        onMoved: v => { Audio.slide(Audio.sink?.audio, v); }
                        onIconClicked: Audio.toggleMute()
                    }
                    Item { Layout.fillWidth: true }
                    DashVSlider {
                        Layout.fillHeight: true
                        icon: "brightness_medium"
                        label: Translation.tr("Brightness")
                        enabled: slidersCard.mon !== null
                        opacity: enabled ? 1 : 0.4
                        value: slidersCard.mon?.brightness ?? 0
                        onMoved: v => slidersCard.mon?.setBrightness(Math.max(0.01, v))
                    }
                    Item { Layout.fillWidth: true }
                    DashVSlider {
                        Layout.fillHeight: true
                        icon: (Audio.mic?.muted ?? false) ? "mic_off" : "mic"
                        label: Translation.tr("Mic")
                        enabled: Audio.mic !== null
                        opacity: enabled ? 1 : 0.4
                        mutable: true
                        muted: Audio.mic?.muted ?? false
                        value: Math.min(1, Audio.mic?.volume ?? 0)
                        onMoved: v => { if (Audio.mic) Audio.mic.volume = v; }
                        onIconClicked: Audio.toggleMicMute()
                    }
                    Item { Layout.fillWidth: true }
                }
            }
        }

        // ===== column B =====
        ColumnLayout {
            Layout.fillWidth: false
            Layout.preferredWidth: Appearance.room(300)
            Layout.maximumWidth: Appearance.room(300)
            Layout.fillHeight: true
            spacing: root.gap

            DashCard { // calendar
                order: 1
                id: cal
                Layout.fillWidth: true
                Layout.preferredHeight: Appearance.room(290)
                property date today: new Date(clock.date.getFullYear(), clock.date.getMonth(), clock.date.getDate(), 12) // the day only: the clock ticks every second and 42 cells follow this. Noon, because a day can lack its midnight
                property int monthOffset: 0
                readonly property date shown: new Date(cal.today.getFullYear(), cal.today.getMonth() + cal.monthOffset, 1)
                readonly property int firstDow: (cal.shown.getDay() - DateTime.calendarLocale.firstDayOfWeek + 7) % 7
                readonly property int daysIn: new Date(cal.shown.getFullYear(), cal.shown.getMonth() + 1, 0).getDate()
                // with calendars, a day can be chosen: its events take the place of the card at the bottom
                property var picked: null
                property bool closed: false // the day's list, by its own button
                readonly property bool busyToday: CalendarEvents.any && CalendarEvents.on(cal.today).some(e => e.end > CalendarEvents.minute || e.start >= CalendarEvents.minute)
                readonly property var day: !CalendarEvents.any ? null : cal.picked ?? (cal.busyToday && !cal.closed ? cal.today : null)
                function pick(date) { cal.picked = date; cal.monthOffset = (date.getFullYear() - cal.today.getFullYear()) * 12 + date.getMonth() - cal.today.getMonth(); }
                Connections {
                    target: Dashboard
                    function onOpenChanged() { if (Dashboard.open) { cal.picked = null; cal.closed = false; } }
                }
                ColumnLayout {
                    anchors.fill: parent
                    spacing: Appearance.spacing.s
                    RowLayout {
                        Layout.fillWidth: true
                        StyledText {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: Qt.locale().toString(cal.shown, "MMMM yyyy")
                            color: Appearance.colors.colOnSurface
                            font.pixelSize: Appearance.font.pixelSize.normal
                            font.variableAxes: Appearance.font.variableAxes.title
                        }
                        // GNOME Shell calendar / macOS Calendar: a way back to this month once you
                        // page away; the chevrons get a press state, tooltips and keyboard focus
                        Repeater {
                            model: [
                                { icon: "today", tip: Translation.tr("Today"), step: 0 },
                                { icon: Translation.rightToLeft ? "chevron_right" : "chevron_left", tip: Translation.tr("Previous month"), step: -1 },
                                { icon: Translation.rightToLeft ? "chevron_left" : "chevron_right", tip: Translation.tr("Next month"), step: 1 },
                            ]
                            Rectangle {
                                id: chev
                                required property var modelData
                                visible: chev.modelData.step !== 0 || cal.monthOffset !== 0
                                implicitWidth: 28; implicitHeight: 28; radius: height / 2
                                color: "transparent"
                                function act() { if (chev.modelData.step === 0) cal.monthOffset = 0; else cal.monthOffset += chev.modelData.step; }
                                HoverLayer { hovered: chevMouse.containsMouse; pressed: chevMouse.pressed }
                                MaterialSymbol { anchors.centerIn: parent; text: chev.modelData.icon; iconSize: chev.modelData.step === 0 ? 18 : 20; color: chev.modelData.step === 0 ? Appearance.colors.colPrimary : Appearance.colors.colOnSurfaceVariant }
                                MouseArea {
                                    id: chevMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: chev.act()
                                }
                                Accessible.role: Accessible.Button
                                Accessible.name: chev.modelData.tip
                                Accessible.onPressAction: chev.act()
                                activeFocusOnTab: true
                                Keys.onPressed: event => { if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) { chev.act(); event.accepted = true; } }
                                FocusRing { show: chev.activeFocus }
                                PopupToolTip { extraVisibleCondition: chevMouse.containsMouse; text: chev.modelData.tip }
                            }
                        }
                    }
                    Grid {
                        id: calGrid
                        activeFocusOnTab: CalendarEvents.any
                        Accessible.role: Accessible.Table
                        Accessible.name: `${Translation.tr("Calendar")}, ${Qt.locale().toString(cal.day ?? cal.today, "dddd, d MMMM")}`
                        Keys.onPressed: event => {
                            const step = { [Qt.Key_Left]: -1, [Qt.Key_Right]: 1, [Qt.Key_Up]: -7, [Qt.Key_Down]: 7 }[event.key] * (Translation.rightToLeft && (event.key === Qt.Key_Left || event.key === Qt.Key_Right) ? -1 : 1);
                            if (!step) return;
                            const from = cal.day ?? cal.today;
                            cal.pick(new Date(from.getFullYear(), from.getMonth(), from.getDate() + step, 12));
                            event.accepted = true;
                        }
                        Layout.alignment: Qt.AlignHCenter
                        // GNOME Shell calendar: the wheel pages months
                        WheelHandler {
                            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                            onWheel: event => cal.monthOffset -= ScrollUtils.steps("calendar", "", event)
                        }
                        columns: 7
                        columnSpacing: Appearance.spacing.xs
                        rowSpacing: Appearance.spacing.xxs
                        Repeater {
                            model: 7
                            StyledText {
                                required property int index
                                width: Appearance.room(34); height: Appearance.room(22)
                                horizontalAlignment: Text.AlignHCenter
                                text: DateTime.calendarLocale.dayName((index + DateTime.calendarLocale.firstDayOfWeek) % 7, Locale.NarrowFormat)
                                color: Appearance.colors.colOnSurfaceVariant
                                font.pixelSize: Appearance.font.pixelSize.smaller
                            }
                        }
                        Repeater {
                            model: 42
                            Item {
                                id: dayCell
                                required property int index
                                readonly property int day: index - cal.firstDow + 1
                                readonly property bool inMonth: day >= 1 && day <= cal.daysIn
                                readonly property bool isToday: inMonth && cal.monthOffset === 0 && day === cal.today.getDate()
                                readonly property date date: new Date(cal.shown.getFullYear(), cal.shown.getMonth(), dayCell.day, 12)
                                readonly property bool chosen: !!cal.day && cal.day.toDateString() === dayCell.date.toDateString()
                                width: Appearance.room(34); height: Appearance.room(30)
                                Rectangle {
                                    anchors.centerIn: parent
                                    visible: !dayCell.isToday && (dayCell.chosen || dayMouse.containsMouse)
                                    width: Appearance.room(30); height: width
                                    radius: Math.min(width / 2, Appearance.rounding.full)
                                    color: dayCell.chosen ? "transparent" : Appearance.colors.colLayer1Hover
                                    border.width: dayCell.chosen ? 2 : 0
                                    border.color: Appearance.colors.colPrimary
                                }
                                // always six weeks, the neighbouring months' days dimmed (GNOME Shell js/ui/calendar.js)
                                Loader { // one shape, not 42: each is painted again whenever the panel opens
                                    active: dayCell.isToday
                                    anchors.centerIn: parent
                                    sourceComponent: MaterialShape {
                                        implicitSize: Appearance.room(30)
                                        shape: MaterialShape.Shape.Cookie9Sided
                                        color: Appearance.colors.colPrimary
                                    }
                                }
                                StyledText {
                                    anchors.centerIn: parent
                                    text: dayCell.inMonth ? dayCell.day : new Date(cal.shown.getFullYear(), cal.shown.getMonth(), dayCell.day, 12).getDate()
                                    color: dayCell.isToday ? Appearance.colors.colOnPrimary : dayCell.inMonth ? Appearance.colors.colOnSurface : Appearance.colors.colSubtext
                                    font.family: Appearance.font.family.numbers
                                    font.pixelSize: Appearance.font.pixelSize.smallie
                                }
                                EventDots {
                                    anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: dayCell.isToday ? 4 : 2 }
                                    date: dayCell.date
                                    shown: root.visible
                                    dot: 3
                                    opacity: dayCell.inMonth ? 1 : 0.5
                                    ink: dayCell.isToday ? Appearance.colors.colOnPrimary : "transparent"
                                }
                                MouseArea {
                                    id: dayMouse
                                    anchors.fill: parent
                                    enabled: CalendarEvents.any
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: cal.pick(dayCell.date)
                                }
                            }
                        }
                    }
                    Item { Layout.fillHeight: true }
                }
            }

            DashCard { // weather
                order: 2
                id: weatherCard
                Layout.fillWidth: true
                Layout.preferredHeight: Appearance.room(96)
                pad: 14
                readonly property bool ok: Weather.hasData // the one readiness flag
                // loading / offline / no city are told apart; a tap retries or opens Settings
                function act() { weatherCard.ok ? (Weather.data.cached ? Weather.retry() : root.openTab("weather")) : Weather.stateAction(); }
                // the card is a button, so it shows hover / press and takes keyboard focus like the tiles
                HoverLayer { parent: weatherCard; hovered: wMouse.containsMouse; pressed: wMouse.pressed }
                MouseArea { id: wMouse; parent: weatherCard; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: weatherCard.act() }
                activeFocusOnTab: true
                Keys.onPressed: event => { if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) { weatherCard.act(); event.accepted = true; } }
                FocusRing { parent: weatherCard; show: weatherCard.activeFocus }
                Accessible.role: Accessible.Button
                Accessible.name: Translation.tr("Weather")
                Accessible.onPressAction: weatherCard.act()
                RowLayout {
                    anchors.fill: parent
                    spacing: Appearance.spacing.m
                    Item {
                        implicitWidth: 56; implicitHeight: 56
                        MaterialShape { anchors.fill: parent; implicitSize: 56; shape: MaterialShape.Shape.Cookie12Sided; color: Appearance.colors.colTertiaryContainer }
                        MaterialSymbol {
                            anchors.centerIn: parent
                            text: weatherCard.ok ? Weather.condition.icon : Weather.stateIcon
                            fill: 1; iconSize: 28
                            color: Appearance.colors.colOnTertiaryContainer
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        StyledText {
                            text: weatherCard.ok ? Weather.data.temp : Translation.tr("Weather")
                            color: Appearance.colors.colOnSurface
                            font.family: Appearance.font.family.title
                            font.pixelSize: weatherCard.ok ? Appearance.font.pixelSize.display : Appearance.font.pixelSize.normal
                        }
                        StyledText {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: weatherCard.ok ? (Weather.data.cached ? Translation.tr("%1 · cached").arg(Weather.data.city) : Translation.tr("%1 · feels %2").arg(Weather.data.city).arg(Weather.data.tempFeelsLike)) : Weather.stateText
                            color: Appearance.colors.colOnSurfaceVariant
                            font.pixelSize: Appearance.font.pixelSize.smallie
                        }
                    }
                }
            }

            DashDay {
                order: 3
                visible: cal.day !== null
                date: cal.day ?? cal.today
                Layout.fillWidth: true
                Layout.fillHeight: true
                onClosed: { cal.picked = null; cal.closed = true; }
            }

            DashCard { // system
                order: 3
                id: sys
                visible: cal.day === null
                Layout.fillWidth: true
                Layout.fillHeight: true
                // the same numbers as the desktop Vitals widget (ResourceUsage + HomeServerData, Math.round);
                // while a desktop widget already shows CPU/RAM, this card becomes "Server" instead
                readonly property bool serverMode: WidgetRegistry.shows("cpu")
                // the desktop Server widget already shows uptime + sessions: then this card shows the network
                readonly property bool netMode: sys.serverMode && WidgetRegistry.hasType("serverStatus")
                title: sys.netMode ? Translation.tr("Network") : sys.serverMode ? Translation.tr("Server") : Translation.tr("System")
                // polls only while the panel shows (it stays built for a while after closing)
                property bool serverHeld: false
                property bool netHeld: false
                function hold(on) {
                    if (on !== sys.serverHeld) { sys.serverHeld = on; HomeServerData.addUser("server", on ? 1 : -1); }
                    const net = on && sys.netMode;
                    if (net !== sys.netHeld) { sys.netHeld = net; HomeServerData.addUser("net", net ? 1 : -1); }
                }
                readonly property bool live: root.visible && sys.visible
                onLiveChanged: sys.hold(sys.live)
                onNetModeChanged: sys.hold(sys.live)
                ColumnLayout { // network: down / up rate + the tunnel host
                    anchors.fill: parent
                    visible: sys.netMode
                    spacing: Appearance.spacing.s
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: Appearance.spacing.l
                        Repeater {
                            model: ["down", "up"]
                            RowLayout {
                                id: rate
                                required property string modelData
                                Layout.fillWidth: true
                                spacing: Appearance.spacing.s
                                Item {
                                    implicitWidth: 32; implicitHeight: 32
                                    MaterialShape { anchors.fill: parent; implicitSize: 32; shape: Shapes.of(HomeServerData.online ? "good" : "busy"); color: Appearance.colors.colSecondaryContainer }
                                    MaterialSymbol { anchors.centerIn: parent; text: rate.modelData === "down" ? "arrow_downward" : "arrow_upward"; iconSize: 16; color: Appearance.colors.colOnSecondaryContainer }
                                }
                                ColumnLayout { // value + caption, like the Server variant of this card
                                    Layout.fillWidth: true
                                    spacing: 0
                                    StyledText { // compact unit, and shrinks to fit instead of eliding the number
                                        Layout.fillWidth: true
                                        fontSizeMode: Text.HorizontalFit
                                        minimumPixelSize: Appearance.font.pixelSize.normal
                                        text: !HomeServerData.rateReady ? "–" // measuring, not "0 B/s"
                                            : HomeServerData.formatRateShort(rate.modelData === "down" ? HomeServerData.rxRate : HomeServerData.txRate)
                                        color: Appearance.colors.colOnSurface
                                        font.family: Appearance.font.family.expressive
                                        font.weight: Font.Bold
                                        font.pixelSize: Appearance.font.pixelSize.huge
                                        font.letterSpacing: Appearance.font.digitSpacing(Appearance.font.pixelSize.huge)
                                    }
                                    StyledText {
                                        text: rate.modelData === "down" ? Translation.tr("Download") : Translation.tr("Upload")
                                        color: Appearance.colors.colOnSurfaceVariant
                                        font.pixelSize: Appearance.font.pixelSize.smaller
                                    }
                                }
                            }
                        }
                    }
                    Item { Layout.fillHeight: true }
                    RowLayout {
                        Layout.fillWidth: true
                        visible: (Config.options.background.widgets.network?.tunnelHostname ?? "").length > 0
                        spacing: Appearance.spacing.s
                        MaterialSymbol { text: HomeServerData.cloudflared === "active" ? "cloud_done" : "cloud_off"; iconSize: 18; color: HomeServerData.cloudflared === "active" ? Appearance.colors.colPrimary : Appearance.colors.colError }
                        StyledText {
                            Layout.fillWidth: true
                            elide: Text.ElideMiddle
                            text: Config.options.background.widgets.network?.tunnelHostname ?? ""
                            color: Appearance.colors.colOnSurfaceVariant
                            font.pixelSize: Appearance.font.pixelSize.smallie
                        }
                    }
                }
                readonly property real disk: HomeServerData.diskTotal > 0 ? HomeServerData.diskUsed / HomeServerData.diskTotal : 0
                Component.onCompleted: sys.hold(sys.live)
                Component.onDestruction: sys.hold(false)
                RowLayout { // server: sessions, tunnel, uptime
                    anchors.fill: parent
                    visible: sys.serverMode && !sys.netMode
                    spacing: Appearance.spacing.l
                    Repeater {
                        model: HomeServerData.cloudflared === "off" ? ["sessions", "uptime"] : ["sessions", "tunnel", "uptime"]
                        ColumnLayout {
                            id: srv
                            required property string modelData
                            readonly property bool good: srv.modelData === "tunnel" ? HomeServerData.cloudflared === "active" : true
                            Layout.fillWidth: true
                            Layout.alignment: Qt.AlignBottom
                            spacing: Appearance.spacing.xxs
                            Item {
                                implicitWidth: 32; implicitHeight: 32
                                MaterialShape {
                                    anchors.fill: parent
                                    implicitSize: 32
                                    shape: Shapes.of(!HomeServerData.serverReady ? "busy" : srv.good ? (srv.modelData === "sessions" && HomeServerData.rdpClients + HomeServerData.sshClients > 0 ? "notification" : "good") : "alert")
                                    color: srv.good ? Appearance.colors.colSecondaryContainer : Appearance.colors.colErrorContainer
                                }
                                MaterialSymbol {
                                    anchors.centerIn: parent
                                    text: srv.modelData === "sessions" ? "connected_tv" : srv.modelData === "tunnel" ? (srv.good ? "cloud_done" : "cloud_off") : "schedule"
                                    iconSize: 16
                                    color: srv.good ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnErrorContainer
                                }
                            }
                            StyledText {
                                Layout.topMargin: Appearance.spacing.s
                                text: !HomeServerData.serverReady ? "…"
                                    : srv.modelData === "sessions" ? `${HomeServerData.rdpClients + HomeServerData.sshClients}`
                                    : srv.modelData === "tunnel" ? (srv.good ? Translation.tr("Up") : Translation.tr("Down"))
                                    : HomeServerData.formatUptime(HomeServerData.uptime).replace(" min", "m").replace(" h", "h").replace(" d", "d")
                                color: Appearance.colors.colOnSurface
                                font.family: Appearance.font.family.expressive
                                font.weight: Font.Bold
                                font.pixelSize: Appearance.font.pixelSize.huge
                                font.letterSpacing: Appearance.font.digitSpacing(Appearance.font.pixelSize.huge)
                            }
                            StyledText {
                                text: srv.modelData === "sessions" ? Translation.tr("RDP %1 · SSH %2").arg(HomeServerData.rdpClients).arg(HomeServerData.sshClients)
                                    : srv.modelData === "tunnel" ? Translation.tr("Tunnel") : Translation.tr("Uptime")
                                color: Appearance.colors.colOnSurfaceVariant
                                font.pixelSize: Appearance.font.pixelSize.smaller
                            }
                        }
                    }
                }
                RowLayout {
                    anchors.fill: parent
                    visible: !sys.serverMode
                    spacing: Appearance.spacing.l
                    Repeater {
                        // a fixed model: delegates live for the card's lifetime (a model rebuilt from live values
                        // re-created them every tick, so the fill kept re-growing from the bottom)
                        model: ["CPU", "RAM", "Disk"]
                        RowLayout { // slim vertical gauge + its reading
                            id: gauge
                            required property string modelData
                            readonly property bool known: Dashboard.gaugePreview >= 0 || (modelData === "CPU" ? ResourceUsage.cpuReady : modelData === "RAM" ? ResourceUsage.ready : HomeServerData.diskTotal > 0)
                            readonly property real v: !known ? 0 : Dashboard.gaugePreview >= 0 ? Dashboard.gaugePreview : Math.max(0, Math.min(1, modelData === "CPU" ? ResourceUsage.cpuUsage
                                : modelData === "RAM" ? ResourceUsage.memoryUsedPercentage : sys.disk))
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            spacing: Appearance.spacing.s
                            Rectangle {
                                Layout.fillHeight: true
                                implicitWidth: 10
                                radius: Math.min(5, Appearance.rounding.full) // square in the sharp styles
                                color: Appearance.colors.colTrack // track, as StyledSlider
                                Rectangle {
                                    // a plain bar: only the sliders have a cap to drag
                                    anchors.bottom: parent.bottom
                                    width: parent.width
                                    radius: parent.radius
                                    height: gauge.v > 0 ? Math.max(width, Math.round(parent.height * gauge.v)) : 0
                                    color: gauge.v > 0.9 ? Appearance.colors.colError : Appearance.colors.colPrimary
                                    Behavior on height { enabled: root.visible; Anim { type: Anim.StandardLarge } } // the bar keeps the readings coming while the panel is closed
                                }
                            }
                            ColumnLayout {
                                Layout.fillWidth: true
                                Layout.alignment: Qt.AlignBottom
                                spacing: 0
                                StyledText {
                                    text: gauge.known ? `${Math.round(gauge.v * 100)}` : "--"
                                    color: Appearance.colors.colOnSurface
                                    font.family: Appearance.font.family.expressive
                                    font.weight: Font.Bold
                                    font.pixelSize: Appearance.font.pixelSize.gigantic
                                    font.letterSpacing: Appearance.font.digitSpacing(Appearance.font.pixelSize.gigantic)
                                }
                                StyledText {
                                    text: `${gauge.modelData === "Disk" ? Translation.tr("Disk") : gauge.modelData} %`
                                    color: Appearance.colors.colOnSurfaceVariant
                                    font.pixelSize: Appearance.font.pixelSize.smaller
                                }
                            }
                        }
                    }
                }
            }

            UpdatesRow { Layout.fillWidth: true; visible: Updates.count > 0 && cal.day === null }
        }

        // ===== column C =====
        ColumnLayout {
            id: colC
            enabled: pickerLoader.reveal < 1 // covered by the picker: Tab and Space must not reach what lies under it
            onEnabledChanged: if (enabled && root.picker === "") root.giveKeysBack()
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: root.gap

            DashCard { // now playing: cookie art with a circular progress ring
                order: 0
                id: np
                Layout.fillWidth: true
                Layout.preferredHeight: np.has ? Appearance.room(120) : Appearance.room(64) // one line while nothing plays: the room goes to Notifications // the 96 px art + 2 x 12 pad, the 12 px go to Notifications
                pad: 12
                readonly property MprisPlayer player: MediaIsland.player
                readonly property bool has: MediaIsland.hasMedia
                readonly property real art: np.has ? 96 : 40
                Timer { running: root.visible && (np.player?.isPlaying ?? false); interval: 1000; repeat: true; triggeredOnStart: true; onTriggered: np.player?.positionChanged() }
                RowLayout {
                    anchors.fill: parent
                    spacing: Appearance.spacing.m
                    Item {
                        implicitWidth: np.art; implicitHeight: np.art
                        Shape {
                            anchors.fill: parent
                            visible: np.has
                            preferredRendererType: Shape.CurveRenderer
                            ShapePath {
                                strokeColor: Appearance.colors.colSecondaryContainer
                                strokeWidth: 4; fillColor: "transparent"
                                PathAngleArc { centerX: 48; centerY: 48; radiusX: 45; radiusY: 45; startAngle: 0; sweepAngle: 360 }
                            }
                            ShapePath {
                                strokeColor: Appearance.colors.colPrimary
                                strokeWidth: 4; fillColor: "transparent"; capStyle: ShapePath.RoundCap
                                PathAngleArc {
                                    centerX: 48; centerY: 48; radiusX: 45; radiusY: 45; startAngle: -90
                                    sweepAngle: MprisController.lengthOf(np.player) > 0 ? 360 * Math.min(1, np.player.position / np.player.length) : 0
                                }
                            }
                        }
                        SineCookie {
                            id: npMask
                            anchors.centerIn: parent
                            width: np.has ? 76 : 40; height: width
                            implicitSize: width
                            sides: Config.options.background.widgets.clock.cookie.sides > 2 ? Config.options.background.widgets.clock.cookie.sides : 12
                            amplitude: 1.5
                            color: Appearance.colors.colSecondaryContainer
                        }
                        Image {
                            id: npArt
                            property bool counted: false // a cover from the web is fetched only for who looks at it
                            function count(on: bool): void { if (on !== npArt.counted) { npArt.counted = on; MediaIsland.viewers += on ? 1 : -1; } }
                            readonly property bool wanted: root.visible
                            onWantedChanged: npArt.count(npArt.wanted)
                            Component.onCompleted: npArt.count(npArt.wanted)
                            Component.onDestruction: npArt.count(false)
                            anchors.fill: npMask
                            source: MediaIsland.artSource
                            sourceSize: Qt.size(152, 152)
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            visible: false
                        }
                        OpacityMask {
                            anchors.fill: npMask
                            visible: npArt.status === Image.Ready
                            source: npArt
                            maskSource: npMask
                        }
                        MusicNoteGlyph { // shared glyph (modules/common/widgets/MusicNoteGlyph.qml)
                            anchors.centerIn: parent
                            size: npMask.width
                            visible: npArt.status !== Image.Ready
                            color: Appearance.colors.colOnSecondaryContainer
                        }
                        MouseArea {
                            anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.openTab("media")
                            Accessible.role: Accessible.Button
                            Accessible.name: Translation.tr("Media")
                            Accessible.onPressAction: root.openTab("media")
                        }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        StyledText {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: np.has ? MediaIsland.songTitle : Translation.tr("Nothing playing")
                            color: Appearance.colors.colOnSurface
                            font.pixelSize: Appearance.font.pixelSize.normal
                            font.variableAxes: Appearance.font.variableAxes.title
                        }
                        StyledText {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            visible: text !== ""
                            text: np.has ? MediaIsland.mediaArtist : ""
                            color: Appearance.colors.colOnSurfaceVariant
                            font.pixelSize: Appearance.font.pixelSize.smallie
                        }
                        RowLayout {
                            Layout.topMargin: Appearance.spacing.s
                            spacing: Appearance.spacing.xs
                            visible: np.has
                            Repeater {
                                model: [
                                    { icon: "skip_previous", tip: Translation.tr("Previous"), act: () => MprisController.previous(), ok: np.player?.canGoPrevious ?? false },
                                    { icon: (np.player?.isPlaying ?? false) ? "pause" : "play_arrow", tip: (np.player?.isPlaying ?? false) ? Translation.tr("Pause") : Translation.tr("Play"), act: () => MprisController.togglePlaying(), ok: true, main: true },
                                    { icon: "skip_next", tip: Translation.tr("Next"), act: () => MprisController.next(), ok: np.player?.canGoNext ?? false },
                                ]
                                Rectangle {
                                    id: ctl
                                    required property var modelData
                                    implicitWidth: modelData.main ? 40 : 34
                                    implicitHeight: implicitWidth
                                    radius: width / 2
                                    opacity: modelData.ok ? 1 : 0.4
                                    color: modelData.main ? Appearance.colors.colPrimary : "transparent"
                                    // hover + press on every control (the play button had none), names on hover, keyboard
                                    HoverLayer { hovered: ctlMouse.containsMouse && ctl.modelData.ok; pressed: ctlMouse.pressed && ctl.modelData.ok; tint: ctl.modelData.main ? Appearance.colors.colOnPrimary : Appearance.m3colors.m3onSurface }
                                    MaterialSymbol {
                                        anchors.centerIn: parent
                                        text: ctl.modelData.icon; fill: 1
                                        iconSize: 24
                                        color: ctl.modelData.main ? Appearance.colors.colOnPrimary : Appearance.colors.colOnSurface
                                    }
                                    MouseArea {
                                        id: ctlMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: ctl.modelData.ok ? Qt.PointingHandCursor : Qt.ArrowCursor
                                        onClicked: if (ctl.modelData.ok) ctl.modelData.act()
                                    }
                                    Accessible.role: Accessible.Button
                                    Accessible.name: ctl.modelData.tip
                                    Accessible.onPressAction: if (ctl.modelData.ok) ctl.modelData.act()
                                    activeFocusOnTab: np.has && ctl.modelData.ok
                                    Keys.onPressed: event => { if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) { ctl.modelData.act(); event.accepted = true; } }
                                    FocusRing { show: ctl.activeFocus }
                                    PopupToolTip { extraVisibleCondition: ctlMouse.containsMouse && np.has; text: ctl.modelData.tip }
                                }
                            }
                        }
                    }
                }
            }

            QuickTiles { // the user's choice of quick toggles (tiles/)
                id: quickTiles
                Layout.fillWidth: true
                visible: implicitHeight > 0
                onOpenPicker: kind => root.picker = kind
                onOpenMenu: (entries, from, x, y) => { const p = from.mapToItem(ctxMenu, x, y); ctxMenu.open(entries, p.x, p.y); }
            }

            DashPowerCard { // battery line + power mode (DMS BatteryPowerProfile segments)
                Layout.fillWidth: true
            }

            DashCard { // notifications (compact when there are none)
                order: 3
                id: notifCard
                // SUPER+N: the card is the focal point: a primary hairline that fades after a moment
                Rectangle {
                    parent: notifCard
                    anchors.fill: parent
                    radius: Appearance.rounding.card
                    color: "transparent"
                    border.width: 2
                    border.color: Appearance.colors.colPrimary
                    opacity: Dashboard.focusCard === "notifications" ? 1 : 0
                    Behavior on opacity { Anim { type: Anim.SlowEffects } }
                    z: 10
                }
                Timer { running: Dashboard.focusCard === "notifications"; interval: 2200; onTriggered: Dashboard.focusCard = "" }
                readonly property bool empty: Notifications.list.length === 0
                Layout.fillWidth: true
                Layout.fillHeight: true // fills the column down to the power row: empty state centred, else the latest items
                // the count rides in the title (macOS Notification Center), so it is known even when only one row fits
                title: notifCard.total > 0 ? Translation.tr("Notifications · %1").arg(notifCard.total) : Translation.tr("Notifications")
                readonly property int total: Notifications.list.filter(n => !!n).length
                pad: 8
                titleX: 16
                MouseArea { // the title opens the whole list
                    parent: notifCard
                    enabled: !notifCard.empty
                    width: parent.width - 80; height: Appearance.room(38)
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: root.showNotifs(-1)
                }
                Row {
                    parent: notifCard
                    anchors.right: parent.right
                    anchors.rightMargin: Appearance.spacing.s
                    y: 8
                    spacing: Appearance.spacing.xxs
                    Repeater {
                        // tooltips; clear-all only when there is something to clear, and left of the bell: the bell never moves
                        // two fixed entries: a list that is worked out again on every change makes new buttons under the pointer
                        model: ["clear", "bell"]
                        delegate: Rectangle {
                            id: nbtn
                            required property string modelData
                            readonly property var entry: nbtn.modelData === "clear" ? { icon: "clear_all", act: () => clearAllAnim.restart(), on: false, tip: Translation.tr("Clear all"), show: !notifCard.empty }
                                : { icon: Notifications.silent ? "notifications_off" : "notifications_active", act: () => { Notifications.silent = !Notifications.silent; }, on: Notifications.silent,
                              tip: Notifications.dndText + " · " + Translation.tr("right-click for a set time"), name: Notifications.dndText, show: true, menu: () => Notifications.dndEntries() }
                            opacity: nbtn.entry.show ? 1 : 0
                            enabled: nbtn.entry.show
                            visible: opacity > 0
                            Behavior on opacity { Anim { type: Anim.FastEffects } }
                            width: 28; height: 28; radius: height / 2
                            color: nbtn.entry.on ? Appearance.colors.colSelected : "transparent"
                            HoverLayer { hovered: nbMouse.containsMouse; pressed: nbMouse.pressed } 
                            MaterialSymbol { anchors.centerIn: parent; text: nbtn.entry.icon; iconSize: 18; color: nbtn.entry.on ? Appearance.colors.colOnSelected : Appearance.colors.colOnSurfaceVariant }
                            MouseArea { id: nbMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; 
                                acceptedButtons: nbtn.entry.menu ? Qt.LeftButton | Qt.RightButton : Qt.LeftButton
                                onClicked: ev => { if (ev.button === Qt.RightButton) nbtn.openMenu(); else nbtn.entry.act(); } }
                            // right-click (or the Menu key) on the bell: Do Not Disturb for a set time (DMS DndPresets)
                            function openMenu() { const p = nbtn.mapToItem(ctxMenu, nbtn.width - 200, nbtn.height + 4); ctxMenu.open(nbtn.entry.menu(), p.x, p.y); }
                            activeFocusOnTab: nbtn.visible
                            Accessible.role: Accessible.Button
                            Accessible.name: nbtn.entry.name ?? nbtn.entry.tip
                            Accessible.onPressAction: nbtn.entry.act()
                            Keys.onPressed: event => { if (nbtn.entry.menu && (event.key === Qt.Key_Menu || (event.key === Qt.Key_F10 && (event.modifiers & Qt.ShiftModifier)))) { nbtn.openMenu(); event.accepted = true; } else if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) { nbtn.entry.act(); event.accepted = true; } }
                            FocusRing { show: nbtn.activeFocus }
                            PopupToolTip { extraVisibleCondition: nbMouse.containsMouse; text: nbtn.entry.tip; anchorEdges: Edges.Left } // above it lies the power mode strip
                        }
                    }
                }
                Column { // empty state: the "good" shape (Sunny) + one line, centred in the card
                    anchors.centerIn: parent
                    opacity: notifCard.empty ? 1 : 0 // fades in (no pop) when the list empties
                    visible: opacity > 0
                    Behavior on opacity { Anim { type: Anim.DefaultEffects } }
                    spacing: Appearance.spacing.s
                    Item {
                        visible: notifCard.height >= 160 // a low card has room for the words only
                        anchors.horizontalCenter: parent.horizontalCenter
                        implicitWidth: 52; implicitHeight: 52
                        MaterialShape { anchors.fill: parent; implicitSize: 52; shape: Shapes.of("good"); color: Appearance.colors.colSecondaryContainer }
                        MaterialSymbol { anchors.centerIn: parent; text: "done_all"; iconSize: 22; color: Appearance.colors.colOnSecondaryContainer }
                    }
                    StyledText { anchors.horizontalCenter: parent.horizontalCenter; text: Translation.tr("All caught up"); color: Appearance.colors.colOnSurfaceVariant; font.pixelSize: Appearance.font.pixelSize.smallie }
                }
                // grouped by app like the popups (NotificationPopup.qml; caelestia NotifGroupList,
                // end-4 NotificationListView via Notifications.appNameList): the newest card of each app with
                // the rest stacked behind ("+N more" expands the group). Keyed strings in a ScriptModel, so a
                // change re-creates only the cards that changed (no replayed entrance for the whole list).
                readonly property int maxCards: 30
                readonly property var entries: {
                    const out = [];
                    for (const k of Notifications.appNameList) {
                        const g = Notifications.groupsByAppName[k];
                        if (!g || g.notifications.length === 0) continue;
                        const ns = g.notifications.filter(n => !!n).sort((a, b) => b.time - a.time);
                        if (ns.length === 0) continue;
                        out.push(`${ns[0].notificationId}|${ns.length - 1}|${k}`);
                    }
                    return out;
                }
                readonly property var shownEntries: notifCard.entries.slice(0, notifCard.maxCards)
                function notifById(id) { return Notifications.list.find(n => n?.notificationId === id) ?? null; }
                // end-4 StyledListView / caelestia ItemList: keyed ScriptModel changes are incremental,
                // so cards enter, leave and make room with motion; "clear all" slides the list off first
                SequentialAnimation {
                    id: clearAllAnim
                    ParallelAnimation {
                        Anim { target: notifList; property: "opacity"; to: 0; type: Anim.EmphasizedAccel; baseDuration: Appearance.animation.motion.fastEffects }
                        Anim { target: notifList; property: "x"; to: Appearance.reduceMotion ? 0 : notifList.width * 0.3; type: Anim.EmphasizedAccel; baseDuration: Appearance.animation.motion.fastEffects } // both end together: nothing waits in an empty box
                    }
                    ScriptAction { script: { Notifications.discardAllNotifications(); notifList.x = 0; notifList.opacity = 1; } }
                }
                // whole rows only, "Show N more" below them. The shared NotificationCard is ~90 px at its
                // smallest (44 px cookie + 2 x 14 pad) and this card has ~70 px, so here each notification is one
                // fixed 40 px row (GNOME Shell's calendar message
                // list / macOS Notification Center collapsed rows): icon, title, app · body. Click runs its default
                // action, the x (or a middle click) dismisses, "+N" opens the app's group, hover shows the full text.
                // The viewport is a whole number of rows, so nothing is ever cut.
                readonly property real minRowH: Appearance.room(40)
                // rows grow a little (to 48) to use the height that is left, so no empty strip stays under them
                // with few notices the whole text gets the free height (up to 8 lines)
                // (counted once the rows have stopped moving: a height that changes during a slide leaves rows over each other)
                property int settled: 0
                Timer { id: settleTimer; interval: 450; onTriggered: notifCard.settled = notifList.count }
                readonly property int bodyLines: !notifList.allFit || notifCard.settled === 0 || notifCard.settled < notifList.count ? 1
                    : Math.max(1, Math.min(8, Math.floor(((notifList.area + notifList.spacing) / notifCard.settled - notifList.spacing - Appearance.room(27)) / Appearance.room(15))))
                readonly property real rowH: notifList.allFit ? minRowH : Math.max(minRowH, Math.min(Appearance.room(48), Math.floor((notifList.area - (notifList.roomForMore ? 28 : 0) + 4) / notifList.fitRows) - 4))
                StyledListView { // smooth wheel (end-4 StyledListView)
                    id: notifList
                    y: -6 // tuck under the title a little (the card's content starts 40 px down)
                    width: parent.width
                    readonly property real area: parent.height + 6
                    readonly property bool allFit: count * (notifCard.minRowH + spacing) - spacing <= area + 1
                    readonly property int fitRows: {
                        const avail = area - (allFit ? 0 : 28); // the "Show N more" row (24) + its gap (4)
                        return Math.max(1, Math.floor((avail + spacing) / (notifCard.minRowH + spacing)));
                    }
                    // with not even one row + the "more" row, show the one row alone (the count is in the title)
                    readonly property bool roomForMore: !allFit && (fitRows * (notifCard.minRowH + spacing) - spacing + 28) <= area + 1
                    height: allFit ? area : Math.min(count, fitRows) * (notifCard.rowH + spacing) - spacing
                    clip: true
                    spacing: 4
                    interactive: false // the rest is in the whole list
                    onCountChanged: settleTimer.restart()
                    add: Transition { Anim { property: "opacity"; from: 0; to: 1; type: Anim.DefaultEffects } }
                    remove: Transition {
                        ParallelAnimation {
                            Anim { property: "opacity"; to: 0; type: Anim.FastEffects }
                            Anim { property: "x"; to: Appearance.reduceMotion ? 0 : 60; type: Anim.EmphasizedAccel }
                        }
                    }
                    displaced: Transition { Anim { properties: "x,y"; type: Anim.DefaultSpatial } }
                    model: ScriptModel { values: notifCard.shownEntries }
                    delegate: Rectangle {
                        id: nrow
                        required property string modelData
                        readonly property var parts: modelData.split("|")
                        readonly property var n: notifCard.notifById(parseInt(parts[0]))
                        readonly property int stack: parseInt(parts[1])
                        readonly property bool urgent: parseInt(nrow.n?.urgency ?? "1") >= 2
                        readonly property string body: Notifications.plainBody(nrow.n)
                        readonly property string icon: {
                            const n = nrow.n, a = n?.appIcon ?? "";
                            if (a.startsWith("/") || a.startsWith("file:")) return a.startsWith("/") ? FileUtils.fileUrl(a) : a;
                            let hint = (n?.image ?? "").startsWith("image://icon/") ? n.image.slice(13) : "";
                            if (hint !== (n?.nexusFile ?? "")) try { hint = decodeURIComponent(hint.split("?")[0]); } catch (e) {} // as in NotificationCard: a "%" of its own
                            const names = [a.startsWith("material:") ? "" : a, hint, hint ? (DesktopEntries.heuristicLookup(hint)?.icon ?? "") : "", DesktopEntries.heuristicLookup(n?.appName ?? "")?.icon ?? ""];
                            for (const nm of names) {
                                if (!nm) continue;
                                if (nm.startsWith("/")) return FileUtils.fileUrl(nm);
                                const p = ThemeIcons.path(nm, true);
                                if (p) return p;
                            }
                            return "";
                        }
                        width: ListView.view.width
                        height: Math.max(notifCard.rowH, notifCard.bodyLines > 1 ? nText.implicitHeight + 10 : 0)
                        visible: nrow.n !== null
                        radius: Appearance.rounding.verysmall
                        color: nrow.urgent ? ColorUtils.mix(Appearance.colors.colLayer2, Appearance.m3colors.m3errorContainer, 0.75) : Appearance.colors.colLayer2
                        border.width: 1
                        border.color: Appearance.colors.colCardBorder
                        HoverLayer { hovered: rowMouse.containsMouse; pressed: rowMouse.pressed && rowMouse.pressedButtons === Qt.LeftButton }
                        // GNOME message list: rows take Tab focus; Enter runs the default action,
                        // Delete / Backspace dismisses, Up / Down move between rows
                        activeFocusOnTab: nrow.visible
                        Accessible.role: Accessible.Button
                        Accessible.onPressAction: nrow.act()
                        function act() {
                            if (!nrow.n) return;
                            if ((nrow.n.actions ?? []).some(a => a.identifier === "default")) Notifications.attemptInvokeAction(nrow.n.notificationId, "default");
                            else root.showNotifs(nrow.n.notificationId); // nothing to open: its whole text, in the list
                        }
                        Accessible.name: [nrow.n?.appName ?? "", nrow.n?.summary ?? "", nrow.body].filter(x => x !== "").join(", ")
                        Keys.onPressed: event => {
                            if (!nrow.n) return;
                            const k = event.key;
                            if (k === Qt.Key_Return || k === Qt.Key_Enter || k === Qt.Key_Space) {
                                nrow.act();
                            } else if (k === Qt.Key_Menu || (k === Qt.Key_F10 && (event.modifiers & Qt.ShiftModifier))) {
                                const p = nrow.mapToItem(ctxMenu, 24, nrow.height);
                                ctxMenu.open(root.notifMenu(nrow.n), p.x, p.y);
                            } else if (k === Qt.Key_Delete || k === Qt.Key_Backspace) {
                                Notifications.discardNotification(nrow.n.notificationId);
                            } else if (k === Qt.Key_Down || k === Qt.Key_Up) {
                                const lv = nrow.ListView.view;
                                const i = Math.max(0, Math.min(lv.count - 1, lv.indexAt(nrow.x + 1, nrow.y + 1) + (k === Qt.Key_Down ? 1 : -1)));
                                lv.positionViewAtIndex(i, ListView.Contain);
                                lv.itemAtIndex(i)?.forceActiveFocus(Qt.TabFocusReason);
                            } else return;
                            event.accepted = true;
                        }
                        FocusRing { show: nrow.activeFocus }
                        MouseArea {
                            id: rowMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                            cursorShape: Qt.PointingHandCursor
                            onClicked: ev => {
                                if (!nrow.n) return;
                                if (ev.button === Qt.RightButton) { const p = mapToItem(ctxMenu, ev.x, ev.y); ctxMenu.open(root.notifMenu(nrow.n), p.x, p.y); return; }
                                if (ev.button === Qt.MiddleButton) { Notifications.discardNotification(nrow.n.notificationId); return; }
                                nrow.act();
                            }
                        }
                        Item { // app icon (falls back to a symbol)
                            id: nIcon
                            anchors { left: parent.left; leftMargin: 8; verticalCenter: parent.verticalCenter }
                            width: 24; height: 24
                            IconImage { id: nImg; anchors.fill: parent; source: nrow.icon; asynchronous: true; visible: nrow.icon !== "" && status !== Image.Error }
                            MaterialSymbol { anchors.centerIn: parent; visible: !nImg.visible; text: nrow.urgent ? "priority_high" : "notifications"; iconSize: 18; color: Appearance.colors.colOnSurfaceVariant }
                        }
                        Column {
                            id: nText
                            anchors.left: nIcon.right; anchors.leftMargin: 8
                            anchors.right: nTail.left; anchors.rightMargin: 6
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 0
                            StyledText {
                                id: nTitle
                                width: parent.width
                                elide: Text.ElideRight
                                text: nrow.n?.summary || nrow.n?.appName || ""
                                color: Appearance.colors.colOnLayer2
                                font.pixelSize: Appearance.font.pixelSize.smallie
                                font.variableAxes: Appearance.font.variableAxes.title
                            }
                            StyledText {
                                id: nSub
                                width: parent.width
                                wrapMode: notifCard.bodyLines > 1 ? Text.Wrap : Text.NoWrap
                                maximumLineCount: notifCard.bodyLines
                                elide: Text.ElideRight
                                text: [nrow.n?.appName ?? "", nrow.body].filter(x => x !== "" && x !== nTitle.text).join(" · ")
                                visible: text !== ""
                                color: Appearance.colors.colSubtext
                                font.pixelSize: Appearance.font.pixelSize.smaller
                            }
                        }
                        Row {
                            id: nTail
                            anchors.right: parent.right; anchors.rightMargin: 6
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 2
                            Rectangle { // "+N": the rest of this app's group
                                visible: nrow.stack > 0
                                anchors.verticalCenter: parent.verticalCenter
                                width: stackText.implicitWidth + 10; height: Appearance.room(22)
                                radius: Appearance.rounding.verysmall
                                color: Appearance.colors.colSecondaryContainer
                                HoverLayer { hovered: stackMouse.containsMouse; pressed: stackMouse.pressed; tint: Appearance.colors.colOnSecondaryContainer }
                                StyledText { id: stackText; anchors.centerIn: parent; text: `+${nrow.stack}`; color: Appearance.colors.colOnSecondaryContainer; font.pixelSize: Appearance.font.pixelSize.smaller }
                                MouseArea {
                                    id: stackMouse
                                    anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                                    onClicked: root.showNotifs(nrow.n?.notificationId ?? -1)
                                }
                                PopupToolTip { extraVisibleCondition: stackMouse.containsMouse; text: Translation.tr("Show %1 more from %2").arg(nrow.stack).arg(nrow.n?.appName ?? "") }
                            }
                            Rectangle { // dismiss
                                anchors.verticalCenter: parent.verticalCenter
                                width: 24; height: 24
                                radius: Appearance.rounding.verysmall
                                color: "transparent"
                                opacity: rowMouse.containsMouse || xMouse.containsMouse || stackMouse.containsMouse || nrow.activeFocus ? 1 : 0
                                HoverLayer { hovered: xMouse.containsMouse; pressed: xMouse.pressed }
                                MaterialSymbol { anchors.centerIn: parent; text: "close"; iconSize: 16; color: Appearance.colors.colOnSurfaceVariant }
                                MouseArea { id: xMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: if (nrow.n) Notifications.discardNotification(nrow.n.notificationId) }
                                PopupToolTip { extraVisibleCondition: xMouse.containsMouse; text: Translation.tr("Dismiss") }
                            }
                        }
                        PopupToolTip { // the whole text on hover when the row cuts it
                            extraVisibleCondition: rowMouse.containsMouse && (nTitle.truncated || nSub.truncated)
                            text: [nrow.n?.summary ?? "", nrow.body].filter(x => x !== "").join("\n")
                        }
                    }
                }
                // a full-width row under the whole rows (never over one): how many more there are; opens the whole list
                Rectangle {
                    id: moreRow
                    readonly property int below: Math.max(0, notifCard.total - Math.min(notifList.count, notifList.fitRows))
                    visible: !notifCard.empty && !notifList.allFit && notifList.roomForMore
                    anchors.left: notifList.left
                    anchors.right: notifList.right
                    y: notifList.y + notifList.height + 4
                    height: 24
                    radius: Appearance.rounding.verysmall
                    color: "transparent"
                    activeFocusOnTab: visible
                    Accessible.role: Accessible.Button
                    Accessible.name: moreText.text
                    Accessible.onPressAction: root.showNotifs(-1)
                    Keys.onPressed: event => { if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) { root.showNotifs(-1); event.accepted = true; } }
                    FocusRing { show: moreRow.activeFocus }
                    HoverLayer { hovered: moreMouse.containsMouse; pressed: moreMouse.pressed }
                    StyledText {
                        id: moreText
                        anchors.centerIn: parent
                        text: Translation.tr("Show %1 more").arg(moreRow.below)
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colOnSurfaceVariant
                    }
                    MouseArea {
                        id: moreMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.showNotifs(-1)
                    }
                }
            }

            DashCard { // power row: round tonal cookies; reboot / power off need a second tap
                id: powerCard
                order: 4
                Layout.fillWidth: true
                Layout.preferredHeight: 72
                pad: 12
                RowLayout {
                    anchors.fill: parent
                    spacing: Appearance.spacing.s
                    Repeater {
                        model: [
                            // one power path. Lock runs Session.powerAction; Log out / Restart / Shut down
                            // open the Session screen already armed (its 3 s countdown, SSH/RDP + download warnings,
                            // Esc to cancel), the way DMS routes every power action through PowerMenuContent.
                            { id: "lock", icon: "lock", name: Translation.tr("Lock"), confirm: false },
                            { id: "logout", icon: "logout", name: Translation.tr("Log out"), confirm: true },
                            { id: "restart", icon: "restart_alt", name: Translation.tr("Restart"), confirm: true },
                            { id: "shutdown", icon: "power_settings_new", name: Translation.tr("Shut down"), confirm: true },
                        ]
                        Item {
                            id: pw
                            required property var modelData
                            function act(): void {
                                const m = pw.modelData;
                                Dashboard.hide();
                                if (!m.confirm) { Session.powerAction(m.id); return; }
                                GlobalStates.sessionArm = m.id; // SessionScreen arms it on open (countdown + warnings)
                                GlobalStates.sessionOpen = true;
                            }
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            MaterialShape {
                                anchors.centerIn: parent
                                width: 44; height: 44
                                implicitSize: 44
                                shape: pwMouse.containsMouse ? MaterialShape.Shape.Cookie7Sided : MaterialShape.Shape.Circle
                                // a press state (it had hover only): the cookie darkens and tightens like the DashTile press
                                color: pwMouse.pressed ? ColorUtils.mix(Appearance.colors.colSecondaryContainer, Appearance.colors.colOnSecondaryContainer, 0.82) : Appearance.colors.colSecondaryContainer
                                scale: pwMouse.pressed ? 0.92 : 1
                                Behavior on scale { Anim { type: Anim.FastSpatial } }
                            }
                            MaterialSymbol {
                                anchors.centerIn: parent
                                text: pw.modelData.icon
                                iconSize: 22
                                color: Appearance.colors.colOnSecondaryContainer
                            }
                            MouseArea {
                                id: pwMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: pw.act()
                            }
                            // the power row is reachable with Tab; Space / Enter acts like a click
                            activeFocusOnTab: true
                            Accessible.role: Accessible.Button
                            Accessible.name: pw.modelData.name
                            Accessible.onPressAction: pw.act()
                            Keys.onPressed: event => {
                                if (event.key !== Qt.Key_Space && event.key !== Qt.Key_Return && event.key !== Qt.Key_Enter) return;
                                event.accepted = true;
                                pw.act();
                            }
                            FocusRing { show: pw.activeFocus; anchors.centerIn: parent; anchors.fill: undefined; width: 52; height: 52; radius: 26 }
                            PopupToolTip {
                                extraVisibleCondition: pwMouse.containsMouse
                                readonly property string remote: {
                                    const parts = [];
                                    if (RemoteSessions.ssh > 0) parts.push(RemoteSessions.ssh === 1 ? Translation.tr("1 SSH session") : Translation.tr("%1 SSH sessions").arg(RemoteSessions.ssh));
                                    if (RemoteSessions.rdp > 0) parts.push(Translation.tr("Remote desktop"));
                                    return parts.length ? Translation.tr("%1 will be disconnected").arg(parts.join(" and ")) : "";
                                }
                                text: pw.modelData.confirm && remote !== "" ? `${pw.modelData.name} · ${remote}` : pw.modelData.name
                            }
                        }
                    }
                }
            }
        }
    }

    // a one-line row has no room for buttons, so right-click / the Menu key lists them (GNOME, macOS)
    readonly property var notifIcons: ({ "nexus:open": "open_in_new", "nexus:edit": "edit", "nexus:reveal": "folder_open", "nexus:trash": "delete" })
    function notifMenu(n) {
        const id = n.notificationId;
        const out = (n.actions ?? []).filter(a => a.identifier !== "default" && (a.text ?? "") !== "").map(a => ({
            icon: root.notifIcons[a.identifier] ?? "arrow_forward", label: a.text, danger: a.identifier === "nexus:trash",
            act: () => { Notifications.attemptInvokeAction(id, a.identifier); if (a.identifier !== "nexus:trash") Dashboard.hide(); } }));
        out.push({ icon: "content_copy", label: Translation.tr("Copy text"), act: () => Quickshell.clipboardText = Notifications.plainText(n) });
        out.push(...Notifications.muteEntries(n.appName));
        out.push({ icon: "close", label: Translation.tr("Dismiss"), act: () => Notifications.discardNotification(id) });
        return out;
    }
    DashContextMenu { id: ctxMenu }

    // Wi-Fi / Bluetooth picker over column C (tile chevron or right-click); Back or Esc closes it
    property string picker: ""
    // the tile that opened it loses the keys while it is covered: they go back to it afterwards
    property Item before: null
    onPickerChanged: if (root.picker !== "" && colC.enabled) root.before = root.Window.activeFocusItem
    function within(item: Item, box: Item): bool {
        for (let at = item; at; at = at.parent) if (at === box) return true;
        return false;
    }
    function giveKeysBack() {
        const to = root.before;
        root.before = null;
        if (root.visible && root.within(to, colC) && !root.within(root.Window.activeFocusItem, root)) to.forceActiveFocus(Qt.TabFocusReason);
    }
    function takePicker() {
        const k = Dashboard.pickerRequest;
        if (k === "") return;
        Dashboard.pickerRequest = "";
        // checks without a click: "bell-menu" / "row-menu" open the bell's menu / the newest row's
        if (k === "bell-menu") ctxMenu.open(Notifications.dndEntries(), notifCard.mapToItem(ctxMenu, notifCard.width - 210, 40).x, notifCard.mapToItem(ctxMenu, 0, 40).y);
        else if (k === "row-menu") { const n = Notifications.list[Notifications.list.length - 1]; if (n) ctxMenu.open(root.notifMenu(n), notifCard.mapToItem(ctxMenu, 24, 0).x, notifCard.mapToItem(ctxMenu, 0, 70).y); }
        else if (k.startsWith("tile-menu:")) ctxMenu.open(quickTiles.tileMenu(k.slice(10)), quickTiles.mapToItem(ctxMenu, 40, 0).x, quickTiles.mapToItem(ctxMenu, 0, 40).y);
        else root.picker = k;
    }
    Component.onCompleted: root.takePicker()
    onVisibleChanged: if (!root.visible) { root.picker = ""; ctxMenu.close(); cal.monthOffset = 0; } // the next opening starts on the cards and this month
    Connections { target: Dashboard; function onPickerRequestChanged() { root.takePicker(); } }
    property int notifFocus: -1
    function showNotifs(id) { root.notifFocus = id; root.picker = "notifications"; }
    Loader {
        id: pickerLoader
        property string kind: "" // the last one, kept while it fades out
        Connections { target: root; function onPickerChanged() { if (root.picker !== "") pickerLoader.kind = root.picker; } }
        active: root.picker !== "" || reveal > 0
        enabled: root.picker !== ""
        // a solid sheet over the cards, from the right, as the tabs do (stage/TabStage.qml): two texts are never on top of each other
        property real reveal: root.picker !== "" ? 1 : 0
        Behavior on reveal { id: pickerSlide; Anim { type: Anim.EmphasizedDecel; baseDuration: pickerSlide.targetValue > 0 ? 220 : 180 } }
        x: colC.width * (1 - reveal)
        width: colC.width
        height: colC.height
        parent: pickerSheet
        visible: reveal > 0
        sourceComponent: pickerLoader.kind === "tiles" ? editorC : pickerLoader.kind === "notifications" ? notifsC : pickerC
    }
    Item {
        id: pickerSheet
        x: colC.x; y: colC.y
        width: colC.width; height: colC.height
        clip: pickerLoader.reveal < 1
        Rectangle { x: pickerLoader.x; width: parent.width; height: parent.height; visible: pickerLoader.reveal > 0; color: Appearance.m3colors.m3surfaceContainerLow } // the Dashboard's own ground
    }
    Component { id: notifsC; NotifList { focusId: root.notifFocus; onClosed: root.picker = "" } }
    Component { id: pickerC; DashPicker { kind: pickerLoader.kind; onClosed: root.picker = "" } }
    Component { id: editorC; TileEditor { onClosed: root.picker = "" } }
}
