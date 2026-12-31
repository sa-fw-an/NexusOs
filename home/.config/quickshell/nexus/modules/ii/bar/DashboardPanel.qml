pragma ComponentBehavior: Bound
import qs.services
import qs.services.dashboard
import qs.modules.common
import qs.modules.common.motion
import qs.modules.common.panelmotion
import qs.modules.common.widgets
import qs.modules.ii.bar.dashboard.stage
import qs.modules.ii.bar.dashboard
import qs.modules.common.widgets.states
import QtQuick
import qs.services.perfcount
import Quickshell
import Quickshell.Wayland

/**
 * NexusOS Dashboard: drops from under the bar clock at the edge of the screen, laid out at its final size; only its offset and opacity
 * move (panelmotion/PanelMotion.qml). Left icon rail with the tabs; only the active tab runs. Esc closes, 1-8 pick a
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
    // DMS DPopoutHost clamps the popout to the screen minus edge gaps: the panel is designed at
    // 940 x 712; on a smaller screen (1366x768 @1.25 = 1093x614 logical) the whole body scales down to fit
    // below the bar, instead of running off the bottom edge
    readonly property real designW: Appearance.room(940)
    readonly property real designH: Appearance.room(712) // room for three rows of quick toggles and three notifications
    readonly property real screenH: win.screen?.height ?? 1080
    readonly property real fit: Math.max(0.5, Math.min(1, (screenW - 16 - startInset - edgeInset) / designW, (screenH - Appearance.sizes.barHeight - 6 - 12) / designH))
    readonly property real panelW: Math.round(designW * fit)
    readonly property real panelH: Math.round(designH * fit)
    readonly property real screenW: win.screen?.width ?? 1920
    property real edgeInset: 0 // a vertical bar along the edge it opens at
    property real startInset: 0 // the same at the left
    readonly property real edge: Appearance.spacing.s
    readonly property real panelX: Math.max(edge + startInset, Math.min(screenW - panelW - edge - edgeInset, anchorRect.x + anchorRect.width / 2 - panelW / 2))
    readonly property bool low: win.fromClock && Config.options.bar.bottom && !Config.options.bar.vertical // over a bar at the bottom
    readonly property real panelY: low ? screenH - Appearance.sizes.barHeight - 6 - panelH : Appearance.sizes.barHeight + 6
    readonly property real winX: 0 // full-screen window: a scrim dims the desktop (and its widgets) behind

    readonly property var tabMeta: ({
        overview: { icon: "dashboard", name: Translation.tr("Overview") },
        media: { icon: "music_note", name: Translation.tr("Media") },
        pins: { icon: "keep", name: Translation.tr("Pins") },
        kanban: { icon: "view_kanban", name: Translation.tr("Board") },
        wallpapers: { icon: "wallpaper", name: Translation.tr("Wallpapers") },
        weather: { icon: "partly_cloudy_day", name: Translation.tr("Weather") },
        clipboard: { icon: "content_paste", name: Translation.tr("Clipboard") },
        system: { icon: "monitor_heart", name: Translation.tr("System") },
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
        onClosed: Dashboard.closed()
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
            else GlobalFocusGrab.removeDismissable(win); // not when the fade is over: Hyprland gives the keyboard back once, when the panel lets go of it, and a grab that is still held refuses that
        }
    }
    // macOS / GNOME: Esc dismisses the innermost layer first: the Wi-Fi / Bluetooth picker and the
    // wallpaper preview go back one step; only then does Esc close the Dashboard
    function goBack() {
        const it = pageLoader.item;
        if (it && typeof it.picker === "string" && it.picker !== "") { it.picker = ""; return; }
        if (Dashboard.wallPreview !== "") { Dashboard.wallPreview = ""; return; }
        Dashboard.hide();
    }
    function panelKey(event) {
        const ctrl = event.modifiers & Qt.ControlModifier;
        if (event.key === Qt.Key_Escape) win.goBack();
        else if (ctrl && (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab || event.key === Qt.Key_PageDown || event.key === Qt.Key_PageUp)) {
            // browser / GNOME notebook tabs: Ctrl+Shift+Tab and Ctrl+Page Up go back a tab
            const back = event.key === Qt.Key_Backtab || event.key === Qt.Key_PageUp || (event.modifiers & Qt.ShiftModifier);
            const n = Dashboard.rail.length, i = Dashboard.rail.indexOf(Dashboard.tab);
            Dashboard.tab = Dashboard.rail[i < 0 ? (back ? n - 1 : 0) : (i + (back ? n - 1 : 1)) % n]; // -1: a page of the setup, not in the list
        } else if (!ctrl && event.key >= Qt.Key_1 && event.key < Qt.Key_1 + Dashboard.rail.length) Dashboard.tab = Dashboard.rail[event.key - Qt.Key_1];
        else return;
        event.accepted = true;
    }
    // What had the keys can go away with them: a finished editor, a deleted card, a note on a page that is left, a closed
    // menu or password field. Then nothing answers and Esc is dead; so the panel takes them back
    readonly property Item keysAt: panel.Window.activeFocusItem
    readonly property bool keysSeen: win.keysAt?.visible ?? false
    onKeysAtChanged: Qt.callLater(win.holdKeys)
    onKeysSeenChanged: Qt.callLater(win.holdKeys)
    function keysIn(where) {
        for (let i = win.keysAt; i; i = i.parent) if (i === where) return true;
        return false;
    }
    function holdKeys() {
        if (win.keysAt?.isWhileHeld) return; // something is carried: Esc gives that up (place/WhileHeld.qml), and it hands the keys back itself
        if (Dashboard.open && panel.Window.active && !(win.keysSeen && win.keysIn(panel))) keys.forceActiveFocus();
    }
    Connections { // another page: the one that is left still shows for a moment and must not get what is typed
        target: Dashboard
        function onTabChanged() { if (Dashboard.open && win.keysIn(pageLoader)) keys.forceActiveFocus(); }
    }
    Rectangle { // scrim: quiets the desktop widgets behind the panel; click to close
        id: inputArea
        readonly property real barRoom: win.fromClock && !Config.options.bar.vertical ? Appearance.sizes.barHeight : 0
        y: win.low ? 0 : inputArea.barRoom
        width: parent.width
        height: parent.height - inputArea.barRoom
        color: Appearance.m3colors.m3scrim
        opacity: (Appearance.style.glass ? 0.24 : 0.38) * motion.fade // glass: from 0.25 on Hyprland blurs this window, and the whole screen with it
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
        transform: Translate { y: (win.low ? 14 : -14) * motion.shift }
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
            Keys.onPressed: event => win.panelKey(event)
        }

        Item {
            id: body
            // the same keys when a tile, a button or a field has the focus (what it does not use bubbles up to here)
            Keys.onPressed: event => win.panelKey(event)
            width: win.designW
            height: win.designH
            x: (panel.width - win.designW) / 2
            scale: win.fit
            visible: motion.mapped || firstFrames.running // hidden: every visibility-gated poll and timer inside stops
            transformOrigin: Item.Top

            // ---- icon rail ----
            Column {
                id: rail
                anchors { left: parent.left; leftMargin: 12 } // not x: the page hangs on it and right-to-left turns only anchors round
                y: 16
                width: Appearance.room(56)
                spacing: Appearance.spacing.s
                Repeater {
                    id: railRepeater
                    model: ScriptModel { values: Dashboard.rail }
                    Item {
                        id: railItem
                        required property string modelData
                        required property int index
                        readonly property bool active: Dashboard.tab === railItem.modelData
                        width: Appearance.room(56)
                        height: 41 + Math.max(Appearance.room(19), label.implicitHeight)
                        Rectangle { // as the page list of Settings
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: 2
                            width: 48; height: 36
                            radius: Appearance.rounding.verysmall
                            color: "transparent"
                            // M3 navigation rail; caelestia modules/dashboard/Tabs.qml indicator Anim: the
                            // active indicator grows from the centre (FastSpatial) and fades its colour in
                            Rectangle {
                                anchors.centerIn: parent
                                height: parent.height
                                width: railItem.active ? parent.width : parent.width * 0.4
                                radius: parent.radius
                                color: Appearance.colors.colCurrent
                                opacity: railItem.active ? 1 : 0
                                Behavior on width { Anim { type: Anim.FastSpatial } }
                                Behavior on opacity { Anim { type: Anim.FastEffects } }
                            }
                            HoverLayer {
                                hovered: railMouse.containsMouse && !railItem.active
                                pressed: railMouse.pressed
                            }
                            FocusRing { show: railItem.activeFocus } // round the icon only: the name below is wider than the item
                        }
                        MaterialSymbol {
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: 2 + (36 - height) / 2
                            text: win.tabMeta[railItem.modelData].icon
                            fill: railItem.active ? 1 : 0
                            iconSize: 22
                            color: railItem.active ? Appearance.colors.colCurrentIcon : Appearance.colors.colOnLayer1
                        }
                        StyledText {
                            id: label
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.bottom: parent.bottom
                            text: win.tabMeta[railItem.modelData].name
                            // wide fonts (Terminal mono, Pixel) pushed "Wallpapers" past the rail onto the border;
                            // keep it inside a 64 px column and shrink it to fit
                            width: Math.min(implicitWidth, Appearance.room(64))
                            wrapMode: Text.WordWrap // "Área de transferência"
                            maximumLineCount: 2
                            horizontalAlignment: Text.AlignHCenter
                            fontSizeMode: Text.HorizontalFit
                            minimumPixelSize: 10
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
                            onContainsMouseChanged: if (railMouse.containsMouse) pageLoader.expect(railItem.modelData)
                            onClicked: Dashboard.tab = railItem.modelData
                        }
                        // rail reachable with Tab, Space / Enter selects
                        activeFocusOnTab: true
                        Accessible.role: Accessible.PageTab
                        Accessible.name: win.tabMeta[railItem.modelData].name
                        Accessible.selectable: true
                        Accessible.selected: railItem.active
                        Accessible.onPressAction: Dashboard.tab = railItem.modelData
                        Keys.onPressed: event => {
                            const k = event.key, n = Dashboard.rail.length;
                            if (k === Qt.Key_Space || k === Qt.Key_Return || k === Qt.Key_Enter) { Dashboard.tab = railItem.modelData; event.accepted = true; }
                            // a vertical rail: Up / Down / Home / End move along it and open that tab (M3 navigation rail)
                            else if (k === Qt.Key_Up || k === Qt.Key_Down || k === Qt.Key_Home || k === Qt.Key_End) {
                                const i = k === Qt.Key_Home ? 0 : k === Qt.Key_End ? n - 1 : (railItem.index + (k === Qt.Key_Up ? n - 1 : 1)) % n;
                                Dashboard.tab = Dashboard.rail[i];
                                railRepeater.itemAt(i)?.forceActiveFocus(Qt.TabFocusReason);
                                event.accepted = true;
                            }
                        }
                    }
                }
            }

            // ---- content: the active tab; the others wait unseen (stage/TabStage.qml) ----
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
                TabStage {
                    id: pageLoader
                    anchors.fill: parent
                    tab: Dashboard.tab
                    names: Dashboard.tabs
                    early: Dashboard.rail
                    ground: panel.color
                    ahead: !Battery.available || Battery.onAc // on battery a page is built when the pointer is on its tab
                    shown: Dashboard.open || motion.mapped
                    animate: Dashboard.open && motion.mapped && motion.fade > 0.99
                    pages: name => ({ media: mediaTab, pins: pinsTab, kanban: kanbanTab, wallpapers: wallpapersTab, weather: weatherTab, clipboard: clipboardTab, system: systemTab })[name] ?? overviewTab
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
    Component { id: clipboardTab; DashClipboard {} }
    Component { id: systemTab; DashSystem {} }
}
