pragma ComponentBehavior: Bound
import qs
import qs.services
import qs.services.media
import qs.services.dashboard
import qs.modules.common
import qs.modules.common.motion
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.ii.bar.dashboard
import qs.modules.common.widgets.states
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

/**
 * NexusOS Dashboard: drops out of the bar clock (the clock's rectangle springs into the panel, like the
 * media island). Left icon rail with the tabs; only the active tab is loaded. Esc closes, 1-6 pick a
 * tab, Ctrl+Tab cycles. Click outside closes (focus grab). Costs nothing while closed (not loaded).
 */
PanelWindow {
    id: win
    // RTL languages mirror the layout (omarchy recoverykey/Panel.qml pattern)
    Binding { target: win.contentItem; property: "LayoutMirroring.enabled"; value: Translation.rightToLeft }
    Binding { target: win.contentItem; property: "LayoutMirroring.childrenInherit"; value: true }

    property bool fromClock: true // false when opened standalone (bar hidden): no clock to fly from
    property rect anchorRect: Qt.rect((screen?.width ?? 1920) / 2 - 80, 6, 160, 28)
    // (DMS DPopoutHost clamps the popout to the screen minus edge gaps): the panel is designed at
    // 940 x 600; on a smaller screen (1366x768 @1.25 = 1093x614 logical) the whole body scales down to fit
    // below the bar, instead of running off the bottom edge
    readonly property real designW: 940
    readonly property real designH: 600
    readonly property real screenH: win.screen?.height ?? 1080
    readonly property real fit: Math.max(0.5, Math.min(1, (screenW - 16) / designW, (screenH - Appearance.sizes.barHeight - 6 - 12) / designH))
    readonly property real panelW: Math.round(designW * fit)
    readonly property real panelH: Math.round(designH * fit)
    readonly property real screenW: win.screen?.width ?? 1920
    readonly property real panelX: Math.max(8, Math.min(screenW - panelW - 8, anchorRect.x + anchorRect.width / 2 - panelW / 2))
    readonly property real panelY: Appearance.sizes.barHeight + 6
    readonly property real winX: 0 // full-screen window: a scrim dims the desktop (and its widgets) behind

    property real pw: 0
    property real ph: 0
    function lerp(a, b, t) { return a + (b - a) * t; }

    readonly property var tabMeta: ({
        overview: { icon: "dashboard", name: Translation.tr("Overview") },
        media: { icon: "music_note", name: Translation.tr("Media") },
        pins: { icon: "keep", name: Translation.tr("Pins") },
        kanban: { icon: "view_kanban", name: Translation.tr("Board") },
        wallpapers: { icon: "wallpaper", name: Translation.tr("Wallpapers") },
        weather: { icon: "partly_cloudy_day", name: Translation.tr("Weather") },
    })

    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    exclusiveZone: 0
    anchors {
        top: true
        left: true
        right: true
        bottom: true
    }
    WlrLayershell.namespace: "noanim"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: Dashboard.open ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    mask: Region { item: inputArea } // everything below the bar (the bar stays clickable)

    Component.onCompleted: win.animateOpen()
    Timer { // join the focus grab once mapped
        running: true
        interval: 120
        onTriggered: if (Dashboard.open) GlobalFocusGrab.addDismissable(win)
    }
    Component.onDestruction: GlobalFocusGrab.removeDismissable(win)
    Connections {
        target: GlobalFocusGrab
        function onDismissed() { Dashboard.hide(); }
    }
    Connections {
        target: Dashboard
        function onOpenChanged() {
            if (Dashboard.open) win.animateOpen();
            else win.animateClose();
        }
    }
    // (macOS / GNOME: Esc dismisses the innermost layer first): the Wi-Fi / Bluetooth picker and the
    // wallpaper preview go back one step; only then does Esc close the Dashboard
    function goBack() {
        const it = pageLoader.item;
        if (it && typeof it.picker === "string" && it.picker !== "") { it.picker = ""; return; }
        if (Dashboard.wallPreview !== "") { Dashboard.wallPreview = ""; return; }
        Dashboard.hide();
    }
    function animateOpen() {
        closeAnim.stop();
        openAnim.restart();
        keys.forceActiveFocus();
    }
    function animateClose() {
        openAnim.stop();
        closeAnim.restart();
    }
    // Motion: shared Anim (modules/common/motion/Anim.qml, M3 expressive tokens, obeys reduce motion). Width springs
    // on the expressive spatial curve, height follows on emphasized decelerate; close accelerates away.
    ParallelAnimation {
        id: openAnim
        Anim { target: win; property: "pw"; to: 1; type: Anim.DefaultSpatial; baseDuration: 260 }
        Anim { target: win; property: "ph"; to: 1; type: Anim.EmphasizedDecel }
    }
    ParallelAnimation {
        id: closeAnim
        Anim { target: win; property: "ph"; to: 0; type: Anim.EmphasizedAccel }
        Anim { target: win; property: "pw"; to: 0; type: Anim.EmphasizedAccel; baseDuration: 220 }
        onFinished: Dashboard.closed()
    }

    Rectangle { // scrim: quiets the desktop widgets behind the panel; click to close
        id: inputArea
        y: Appearance.sizes.barHeight
        width: parent.width
        height: parent.height - y
        color: Appearance.m3colors.m3scrim
        opacity: 0.38 * Math.max(0, Math.min(1, win.ph))
        MouseArea { anchors.fill: parent; onClicked: Dashboard.hide() }
    }

    Rectangle {
        id: panel
        x: win.lerp(win.anchorRect.x, win.panelX, win.pw) - win.winX
        y: win.lerp(win.anchorRect.y, win.panelY, win.ph)
        width: Math.max(1, win.lerp(win.anchorRect.width, win.panelW, win.pw))
        height: Math.max(1, win.lerp(win.anchorRect.height, win.panelH, win.ph))
        radius: win.lerp(win.anchorRect.height / 2, Appearance.rounding.windowRounding, Math.min(1, win.ph * 1.5))
        // opaque, like the Settings window: surfaceContainerLow under surfaceContainer cards
        color: ColorUtils.mix(Appearance.m3colors.m3surfaceContainer, Appearance.m3colors.m3surfaceContainerLow, Math.min(1, win.ph * 1.6))
        border.width: Appearance.style.border
        border.color: Appearance.style.isDefault ? Qt.alpha(Appearance.colors.colOutlineVariant, 0.5 * Math.min(1, win.ph * 2))
            : Qt.alpha(Appearance.colors.colCardBorder, Math.min(1, win.ph * 2))
        clip: true

        MouseArea { anchors.fill: parent } // clicks on the panel's own surface never reach the scrim

        Item {
            id: keys
            focus: true
            Keys.onPressed: event => {
                if (event.key === Qt.Key_Escape) {
                    win.goBack();
                } else if ((event.modifiers & Qt.ControlModifier) && (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab
                        || event.key === Qt.Key_PageDown || event.key === Qt.Key_PageUp)) {
                    // (browser / GNOME notebook tabs): Ctrl+Shift+Tab and Ctrl+Page Up go back a tab
                    const back = event.key === Qt.Key_Backtab || event.key === Qt.Key_PageUp || (event.modifiers & Qt.ShiftModifier);
                    const n = Dashboard.tabs.length, i = Dashboard.tabs.indexOf(Dashboard.tab);
                    Dashboard.tab = Dashboard.tabs[(i + (back ? n - 1 : 1)) % n];
                } else if (event.key >= Qt.Key_1 && event.key <= Qt.Key_6) {
                    Dashboard.tab = Dashboard.tabs[event.key - Qt.Key_1];
                } else {
                    return;
                }
                event.accepted = true;
            }
        }

        Item {
            id: body
            // Esc still closes when a tile / button has keyboard focus (keys bubble up to here)
            Keys.onEscapePressed: win.goBack()
            width: win.designW
            height: win.designH
            x: (panel.width - win.designW) / 2
            y: (1 - win.ph) * -12
            opacity: Math.max(0, Math.min(1, (win.ph - 0.12) / 0.5))
            scale: (0.97 + 0.03 * win.ph) * win.fit
            transformOrigin: Item.Top

            // ---- icon rail ----
            Column {
                id: rail
                x: 12
                y: 16
                width: 56
                spacing: Appearance.spacing.s
                Repeater {
                    id: railRepeater
                    model: Dashboard.tabs
                    Item {
                        id: railItem
                        required property string modelData
                        required property int index
                        readonly property bool active: Dashboard.tab === railItem.modelData
                        width: 56
                        height: 60
                        Rectangle { // Settings nav selection: secondaryContainer, radius verysmall
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: 2
                            width: 48; height: 36
                            radius: Appearance.rounding.verysmall
                            color: "transparent"
                            // (M3 navigation rail; caelestia modules/dashboard/Tabs.qml indicator Anim): the
                            // active indicator grows from the centre (FastSpatial) and fades its colour in
                            Rectangle {
                                anchors.centerIn: parent
                                height: parent.height
                                width: railItem.active ? parent.width : parent.width * 0.4
                                radius: parent.radius
                                color: Appearance.colors.colSecondaryContainer
                                opacity: railItem.active ? 1 : 0
                                Behavior on width { Anim { type: Anim.FastSpatial } }
                                Behavior on opacity { Anim { type: Anim.FastEffects } }
                            }
                            HoverLayer {
                                hovered: railMouse.containsMouse && !railItem.active
                                pressed: railMouse.pressed
                            }
                        }
                        MaterialSymbol {
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: 2 + (36 - height) / 2
                            text: win.tabMeta[railItem.modelData].icon
                            fill: railItem.active ? 1 : 0
                            iconSize: 22
                            color: railItem.active ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer1
                        }
                        StyledText {
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.bottom: parent.bottom
                            text: win.tabMeta[railItem.modelData].name
                            // wide fonts (Terminal mono, Pixel) pushed "Wallpapers" past the rail onto the border;
                            // keep it inside a 64 px column and shrink it to fit
                            width: Math.min(implicitWidth, 64)
                            horizontalAlignment: Text.AlignHCenter
                            fontSizeMode: Text.HorizontalFit
                            minimumPixelSize: 8
                            elide: Text.ElideRight
                            color: railItem.active ? Appearance.colors.colOnLayer0 : Appearance.colors.colSubtext
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            font.weight: railItem.active ? Font.Medium : Font.Normal
                        }
                        MouseArea {
                            id: railMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Dashboard.tab = railItem.modelData
                        }
                        // rail reachable with Tab, Space / Enter selects
                        activeFocusOnTab: true
                        Keys.onPressed: event => {
                            const k = event.key, n = Dashboard.tabs.length;
                            if (k === Qt.Key_Space || k === Qt.Key_Return || k === Qt.Key_Enter) { Dashboard.tab = railItem.modelData; event.accepted = true; }
                            // a vertical rail: Up / Down / Home / End move along it and open that tab (M3 navigation rail)
                            else if (k === Qt.Key_Up || k === Qt.Key_Down || k === Qt.Key_Home || k === Qt.Key_End) {
                                const i = k === Qt.Key_Home ? 0 : k === Qt.Key_End ? n - 1 : (railItem.index + (k === Qt.Key_Up ? n - 1 : 1)) % n;
                                Dashboard.tab = Dashboard.tabs[i];
                                railRepeater.itemAt(i)?.forceActiveFocus(Qt.TabFocusReason);
                                event.accepted = true;
                            }
                        }
                        FocusRing { show: railItem.activeFocus; anchors.margins: 0; radius: Appearance.rounding.verysmall }
                    }
                }
            }

            // ---- content: only the active tab is alive ----
            Item {
                id: page
                anchors {
                    left: rail.right
                    right: parent.right
                    top: parent.top
                    bottom: parent.bottom
                    leftMargin: Appearance.spacing.m
                    rightMargin: Appearance.spacing.l
                    topMargin: Appearance.spacing.l
                    bottomMargin: Appearance.spacing.l
                }
                Loader {
                    id: pageLoader
                    anchors.fill: parent
                    asynchronous: false
                    // (M3 fade through: outgoing ~90 ms, incoming ~210 ms; SettingsApp does the same):
                    // the old page fades out first, then the new one is loaded and rises in
                    property string shownTab: Dashboard.tab
                    Connections {
                        target: Dashboard
                        function onTabChanged() {
                            if (!pageLoader.item || !Dashboard.open || Appearance.reduceMotion) { pageLoader.shownTab = Dashboard.tab; return; }
                            fadeOut.restart();
                        }
                    }
                    SequentialAnimation {
                        id: fadeOut
                        Anim { target: pageLoader.item; property: "opacity"; to: 0; type: Anim.FastEffects; baseDuration: 90 }
                        ScriptAction { script: pageLoader.shownTab = Dashboard.tab }
                    }
                    sourceComponent: {
                        switch (pageLoader.shownTab) {
                        case "media": return mediaTab;
                        case "pins": return pinsTab;
                        case "kanban": return kanbanTab;
                        case "wallpapers": return wallpapersTab;
                        case "weather": return weatherTab;
                        default: return overviewTab;
                        }
                    }
                    // staggered-feeling entrance: fade + slight rise on every tab switch
                    onLoaded: { item.opacity = 0; item.y = 8; enterAnim.restart(); }
                    ParallelAnimation {
                        id: enterAnim
                        Anim { target: pageLoader.item; property: "opacity"; to: 1; type: Anim.DefaultEffects }
                        Anim { target: pageLoader.item; property: "y"; to: 0; type: Anim.EmphasizedDecel; baseDuration: 220 }
                    }
                }
            }
        }
    }

    // ---- shared element (#4): the bar's time flies into the Overview's cookie clock and grows ----
    StyledText {
        id: flyClock
        visible: win.fromClock && Dashboard.tab === "overview" && Dashboard.open && win.ph > 0.01 && win.ph < 0.999 && win.anchorRect.x > 1
        readonly property real t: Math.min(1, win.ph)
        // target: centre of the clock tile (rail 80 px + page margin, first card 236 x 214)
        readonly property real tx: win.panelX + (80 + 118) * win.fit
        readonly property real ty: win.panelY + (16 + 107) * win.fit
        readonly property real sx: win.anchorRect.x + Math.min(win.anchorRect.width, 110) / 2
        readonly property real sy: win.anchorRect.y + win.anchorRect.height / 2
        x: win.lerp(sx, tx, t) - width / 2
        y: win.lerp(sy, ty, t) - height / 2
        scale: win.lerp(1, 2.6 * win.fit, t)
        opacity: t < 0.6 ? 1 : Math.max(0, 1 - (t - 0.6) / 0.4)
        text: DateTime.time
        color: Appearance.colors.colOnSurface
        font.family: Appearance.font.family.expressive
        font.weight: Font.Bold
        font.pixelSize: Appearance.font.pixelSize.large
    }

    Component { id: overviewTab; DashOverview { onOpenTab: name => Dashboard.tab = name } }
    Component { id: mediaTab; DashMedia {} }
    Component { id: pinsTab; DashPins {} }
    Component { id: kanbanTab; DashKanban {} }
    Component { id: wallpapersTab; DashWallpapers {} }
    Component { id: weatherTab; DashWeather {} }
}
