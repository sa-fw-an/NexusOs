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
import qs.modules.common.motion
import qs.modules.common.widgets
import qs.modules.ii.bar

// Loose pills on the desktop instead of a filled bar. The Dashboard, the player card and the notices are the usual ones,
// opened from the edge this bar is on.
Scope {
    id: root
    Variants {
        model: {
            const only = Config.options.bar.screenList;
            return only?.length > 0 ? Screens.screens.filter(s => only.includes(s.name)) : Screens.screens;
        }
        LazyLoader {
            id: loader
            required property ShellScreen modelData
            active: GlobalStates.barOpen && !GlobalStates.screenLocked
            component: PanelWindow {
                id: win
                readonly property bool atBottom: Config.options.bar.bottom
                readonly property bool hides: Config.options.bar.autoHide.enable
                readonly property bool out: !hides || edge.hovered || row.busy || superShow
                property bool superShow: false
                screen: loader.modelData
                color: "transparent"
                exclusionMode: ExclusionMode.Ignore
                exclusiveZone: hides && !(out && Config.options.bar.autoHide.pushWindows) ? 0 : Appearance.sizes.baseBarHeight
                implicitHeight: Appearance.sizes.barHeight
                anchors { left: true; right: true; top: !win.atBottom; bottom: win.atBottom }
                WlrLayershell.namespace: "nexus-setup-bar"
                mask: Region {
                    y: win.out ? 0 : win.atBottom ? win.height - height : 0
                    width: win.width
                    height: win.out ? win.height : Math.max(2, Config.options.bar.autoHide.hoverRegionWidth)
                }
                Binding { target: win.contentItem; property: "LayoutMirroring.enabled"; value: Translation.rightToLeft }
                Binding { target: win.contentItem; property: "LayoutMirroring.childrenInherit"; value: true }
                Component.onCompleted: GlobalFocusGrab.addPersistent(win)
                Component.onDestruction: GlobalFocusGrab.removePersistent(win)

                Timer { id: superLater; interval: Config.options.bar.autoHide.showWhenPressingSuper.delay; onTriggered: win.superShow = true }
                Connections {
                    target: GlobalStates
                    enabled: Config.options.bar.autoHide.showWhenPressingSuper.enable
                    function onSuperDownChanged() {
                        if (GlobalStates.superDown) superLater.restart();
                        else { superLater.stop(); win.superShow = false; }
                    }
                }
                HoverHandler { id: edge }
                BarRow {
                    id: row
                    width: parent.width
                    height: parent.height
                    screen: loader.modelData
                    y: win.out ? 0 : win.atBottom ? height : -height
                    Behavior on y { Anim { type: Anim.DefaultSpatial } }
                }

                readonly property string screenName: loader.modelData?.name ?? ""
                readonly property real below: Appearance.sizes.barHeight + 6

                LazyLoader {
                    id: dash
                    readonly property bool here: Dashboard.screenName === win.screenName
                    readonly property bool wantedNow: here && Dashboard.mapped
                    activeAsync: here && Dashboard.built
                    onWantedNowChanged: if (wantedNow) active = true
                    Component.onDestruction: if (dash.loading) dash.item; // as BarContent.qml
                    component: DashboardPanel {
                        id: panel
                        screen: loader.modelData
                        fromClock: false
                        margins.top: win.atBottom ? Math.max(0, screenH - panelH - 2 * win.below) : 0
                        anchorRect: row.clockRect()
                    }
                }
                PanelWindow { // the Dashboard's shade above the part that its own window covers
                    screen: loader.modelData
                    visible: win.atBottom && (dash.wantedNow || shade.opacity > 0)
                    color: "transparent"
                    exclusionMode: ExclusionMode.Ignore
                    anchors { top: true; left: true; right: true }
                    implicitHeight: Math.max(1, dash.item?.margins.top ?? 0)
                    WlrLayershell.layer: WlrLayer.Overlay
                    WlrLayershell.namespace: "noanim"
                    mask: Region { width: Dashboard.open ? win.width : 0; height: Dashboard.open ? 4000 : 0 }
                    Rectangle {
                        id: shade
                        anchors.fill: parent
                        color: Appearance.m3colors.m3scrim
                        opacity: dash.here && Dashboard.open ? 0.38 : 0
                        Behavior on opacity { Anim { type: Anim.DefaultEffects } }
                        MouseArea { anchors.fill: parent; onClicked: Dashboard.hide() }
                    }
                }
                LazyLoader {
                    active: MediaIsland.mapped && MediaIsland.screenName === win.screenName
                    component: MediaIslandCard {
                        screen: loader.modelData
                        pillRect: row.songRect()
                        margins.top: win.atBottom ? Math.max(0, (loader.modelData?.height ?? 1080) - cardH - 2 * win.below) : 0
                    }
                }
                LazyLoader {
                    active: DynamicIsland.mapped && !MediaIsland.mapped && win.screenName === ActiveScreen.name
                    component: IslandToast {
                        visible: shownEv !== null // a lock can cut a notice off while it closes, and leave an empty one
                        screen: loader.modelData
                        pillRect: row.songRect()
                        anchors { top: !win.atBottom; bottom: win.atBottom }
                        margins.bottom: win.atBottom ? win.below - 24 : 0
                    }
                }
            }
        }
    }

    Timer { id: usualBarGone; interval: 1000; running: true } // a target belongs to whoever has it first
    IpcHandler {
        target: "bar"
        enabled: !usualBarGone.running
        function toggle(): void { GlobalStates.setBar(!GlobalStates.barOpen, "ipc"); }
        function close(): void { GlobalStates.setBar(false, "ipc"); }
        function open(): void { GlobalStates.setBar(true, "ipc"); }
        function state(): string {
            return JSON.stringify({ open: GlobalStates.barOpen, hiddenBy: GlobalStates.barHiddenBy,
                hiddenForS: GlobalStates.barHiddenAt > 0 ? Math.round((Date.now() - GlobalStates.barHiddenAt) / 1000) : 0 });
        }
    }
    GlobalShortcut { name: "barToggle"; description: "Toggles bar on press"; onPressed: GlobalStates.setBar(!GlobalStates.barOpen, "user") }
    GlobalShortcut { name: "barOpen"; description: "Opens bar on press"; onPressed: GlobalStates.setBar(true, "user") }
    GlobalShortcut { name: "barClose"; description: "Closes bar on press"; onPressed: GlobalStates.setBar(false, "user") }
}
