pragma ComponentBehavior: Bound
import qs
import qs.services
import qs.services.media
import qs.services.dashboard
import qs.modules.common
import qs.modules.common.motion
import qs.modules.common.panelmotion
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.ii.bar.dashboard
import qs.modules.common.widgets.states
import QtQuick
import qs.services.perfcount
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland

/**
 * NexusOS Dashboard: drops from under the bar clock, laid out at its final size; only its offset and opacity
 * move (panelmotion/PanelMotion.qml). Left icon rail with the tabs; only the active tab is loaded. Esc closes, 1-6 pick a
 * tab, Ctrl+Tab cycles. Click outside closes (focus grab). Built once in idle time and kept
 * (Dashboard.built): while hidden the window is unmapped and nothing in it runs.
 */
PanelWindow {
    id: win
    // RTL languages mirror the layout (omarchy recoverykey/Panel.qml pattern)
    Binding { target: win.contentItem; property: "LayoutMirroring.enabled"; value: Translation.rightToLeft }
    Binding { target: win.contentItem; property: "LayoutMirroring.childrenInherit"; value: true }

    property bool fromClock: true // false when opened standalone (bar hidden): no clock to fly from
    property rect anchorRect: Qt.rect((screen?.width ?? 1920) / 2 - 80, 6, 160, 28)
    // (DMS DPopoutHost clamps the popout to the screen minus edge gaps): the panel is designed at
    // 940 x 648; on a smaller screen (1366x768 @1.25 = 1093x614 logical) the whole body scales down to fit
    // below the bar, instead of running off the bottom edge
    readonly property real designW: 940
    readonly property real designH: 648 // room for three notification rows
    readonly property real screenH: win.screen?.height ?? 1080
    readonly property real fit: Math.max(0.5, Math.min(1, (screenW - 16) / designW, (screenH - Appearance.sizes.barHeight - 6 - 12) / designH))
    readonly property real panelW: Math.round(designW * fit)
    readonly property real panelH: Math.round(designH * fit)
    readonly property real screenW: win.screen?.width ?? 1920
    readonly property real panelX: Math.max(8, Math.min(screenW - panelW - 8, anchorRect.x + anchorRect.width / 2 - panelW / 2))
    readonly property real panelY: Appearance.sizes.barHeight + 6
    readonly property real winX: 0 // full-screen window: a scrim dims the desktop (and its widgets) behind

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
    mask: Dashboard.open ? openMask : passThrough
    Region { id: openMask; item: inputArea } // everything below the bar (the bar stays clickable)
    Region { id: passThrough } // while it leaves

    property bool ready: false // mapped only once its namespace and anchors are set
    Component.onCompleted: win.ready = true
    visible: win.ready && (motion.mapped || firstFrames.running)
    // drawn once unseen (opacity PanelMotion.idle, no input, no focus) right after it was built, so fonts, icons and
    // shaders are on the GPU before the first real opening
    Timer { id: firstFrames; interval: 500; onRunningChanged: if (!running) win.pageWarm = false }
    property bool pageWarm: false // the empty panel first, the page a moment later: two short steps instead of a long one
    Timer { running: firstFrames.running; interval: 200; onTriggered: win.pageWarm = true }
    Timer { // the page is still being built when the window is complete: wait for it, and leave a pause after it
        running: win.ready && pageLoader.status === Loader.Ready
        interval: 500
        onTriggered: if (!motion.mapped) firstFrames.start()
    }
    FrameTap { name: "dashboard" } // perfProbe frame counter
    PanelMotion {
        id: motion
        wanted: Dashboard.open
        onClosed: { // the focus grab is held until then: dropping and taking it again within a reopen dismisses the panel
            GlobalFocusGrab.removeDismissable(win);
            Dashboard.closed();
        }
    }
    Timer { // join the focus grab once mapped (every opening: the window outlives a close)
        running: Dashboard.open && motion.mapped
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
            if (Dashboard.open) keys.forceActiveFocus();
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
    Rectangle { // scrim: quiets the desktop widgets behind the panel; click to close
        id: inputArea
        y: Appearance.sizes.barHeight
        width: parent.width
        height: parent.height - y
        color: Appearance.m3colors.m3scrim
        opacity: 0.38 * motion.fade
        MouseArea { anchors.fill: parent; onClicked: Dashboard.hide() }
    }

    Rectangle {
        id: panel
        x: win.panelX - win.winX
        y: win.panelY
        width: win.panelW
        height: win.panelH
        radius: Appearance.rounding.windowRounding
        opacity: motion.fade
        transform: Translate { y: -14 * motion.shift }
        // opaque, like the Settings window: surfaceContainerLow under surfaceContainer cards
        color: Appearance.m3colors.m3surfaceContainerLow
        border.width: Appearance.style.border
        border.color: Appearance.style.isDefault ? Qt.alpha(Appearance.colors.colOutlineVariant, 0.5)
            : Appearance.colors.colCardBorder
        clip: true

        MouseArea { anchors.fill: parent } // clicks on the panel's own surface never reach the scrim

        Item {
            id: keys
            focus: true
            Component.onCompleted: forceActiveFocus()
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
            scale: win.fit
            visible: motion.mapped || firstFrames.running // hidden: every visibility-gated poll and timer inside stops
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
                visible: motion.mapped || win.pageWarm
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
                    // entrance: fade + slight rise on every tab switch
                    onLoaded: {
                        if (!motion.mapped || motion.fade < 1) return; // it arrives with the panel
                        item.opacity = 0;
                        item.y = Appearance.reduceMotion ? 0 : 8;
                        enterAnim.restart();
                    }
                    ParallelAnimation {
                        id: enterAnim
                        Anim { target: pageLoader.item; property: "opacity"; to: 1; type: Anim.DefaultEffects }
                        Anim { target: pageLoader.item; property: "y"; to: 0; type: Anim.EmphasizedDecel; baseDuration: 220 }
                    }
                }
            }
        }
    }

    Component { id: overviewTab; DashOverview { onOpenTab: name => Dashboard.tab = name } }
    Component { id: mediaTab; DashMedia {} }
    Component { id: pinsTab; DashPins {} }
    Component { id: kanbanTab; DashKanban {} }
    Component { id: wallpapersTab; DashWallpapers {} }
    Component { id: weatherTab; DashWeather {} }
}
