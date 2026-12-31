// From iNiR by snowarch (https://github.com/snowarch/inir), GPL-3.0-only
// (families/iris/dock/IrisDock.qml): the apps in a wave of the lower edge. It sinks into the frame while windows need the room.
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import qs
import qs.services
import qs.services.core
import qs.modules.common
import qs.modules.common.motion
import qs.modules.ii.dock
import ".."
import "../../shared"

Scope {
    id: root
    property bool alone: false // the usual panel is still there for a moment after a switch, with the same names
    Timer { running: true; interval: 600; onTriggered: root.alone = true }
    DockApps { id: apps }
    IpcHandler {
        enabled: root.alone
        target: "dock"
        function reindexIcons(): string { return "ok"; }
        function iconTheme(): string { return ""; }
        function preview(app: string, live: int): string { return ""; } // it has no window previews
        function previewState(): string { return "[]"; }
    }
    Variants {
        model: Config.options.dock.enable ? Screens.screens.filter(s => Config.options.dock.showOn !== "primary" || s.name === ActiveScreen.name) : []
        LazyLoader {
            id: slot
            required property var modelData
            active: !GlobalStates.screenLocked
            component: PanelWindow {
                id: win
                screen: slot.modelData
                readonly property int workspace: Hyprland.monitorFor(screen)?.activeWorkspace?.id ?? -1
                readonly property var windows: HyprlandData.windowList.filter(w => w.workspace?.id === win.workspace && !w.hidden)
                readonly property real top: (screen?.height ?? 1080) - dock.full
                // a window in the way: one that reaches down to the dock and under it
                readonly property bool blocked: windows.some(w => w.fullscreen > 0 || (w.at[1] + w.size[1] - (screen?.y ?? 0) > win.top
                    && w.at[0] - (screen?.x ?? 0) < (win.screen.width + dock.width) / 2 && w.at[0] + w.size[0] - (screen?.x ?? 0) > (win.screen.width - dock.width) / 2))
                readonly property bool pinned: Config.options.dock.pinnedOnStartup && !Config.options.dock.smartHide
                property bool near: false
                readonly property bool out: pinned || !blocked || near || menu.open
                color: "transparent"
                exclusionMode: pinned ? ExclusionMode.Normal : ExclusionMode.Ignore
                exclusiveZone: pinned ? dock.full : 0
                WlrLayershell.namespace: "nexus-setup-dock"
                WlrLayershell.layer: WlrLayer.Top
                WlrLayershell.keyboardFocus: menu.open ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
                anchors.bottom: true
                implicitWidth: Math.min(screen?.width ?? 1920, Math.max(700, dock.width + 200))
                implicitHeight: 340
                mask: Region { regions: menu.open ? [whole] : [shape] }
                Region { id: whole; item: all }
                Region { id: shape; item: reach }
                Look { id: look }
                Item { id: all; anchors.fill: parent }
                MouseArea { anchors.fill: parent; enabled: menu.open; acceptedButtons: Qt.LeftButton | Qt.RightButton; onClicked: menu.close() }

                Item { // what the pointer can reach: the dock, or the edge it waits behind
                    id: reach
                    anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter }
                    width: dock.width + (win.out ? 0 : 60)
                    height: Math.max(dock.height, Config.options.dock.hoverToReveal ? Math.max(2, Config.options.dock.hoverRegionHeight) : 0)
                    HoverHandler { onHoveredChanged: { if (hovered) { away.stop(); if (Config.options.dock.hoverToReveal) win.near = true; } else away.restart(); } }
                    Timer { id: away; interval: 350; onTriggered: win.near = false }
                }
                Item {
                    id: dock
                    readonly property int places: apps.keys.length + 1
                    readonly property real fit: Math.floor((win.screen.width - 110 - 8 * places) / places) - 4 // with many apps the icons shrink until all are on the screen
                    readonly property real icon: Math.max(16, Math.min(fit, Math.max(30, Math.min(64, Config.options.dock.height * 0.68))))
                    readonly property real full: icon + 24
                    width: row.width + 34
                    height: win.out ? full : 8
                    anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter }
                    Behavior on height { Anim { type: Anim.SlowSpatial } }
                    Behavior on width { Anim { type: Anim.DefaultSpatial } }
                    Bump { anchors.fill: parent; up: true; color: look.surface; flank: 34; corner: 20 }
                    Row {
                        id: row
                        x: 17
                        y: 7
                        height: dock.icon + 6
                        spacing: 8
                        opacity: win.out ? 1 : 0
                        Behavior on opacity { Anim { type: Anim.DefaultEffects } }
                        Slot { name: Translation.tr("Apps"); onUsed: Hyprland.dispatch('hl.dsp.global("spotlight:apps")'); Symbol { look: look; anchors.centerIn: parent; text: "apps"; size: dock.icon * 0.62 } }
                        Rectangle { width: 1; height: dock.icon * 0.55; anchors.verticalCenter: parent.verticalCenter; color: look.fillHover }
                        Repeater {
                            model: ScriptModel { values: apps.keys }
                            Slot {
                                id: slotItem
                                required property string modelData
                                readonly property var app: apps.byKey(slotItem.modelData)
                                name: apps.name(app)
                                running: app.windows.length
                                focused: app.windows.some(w => w.activated)
                                onUsed: apps.activate(app)
                                onMore: menu.show([
                                    { text: Translation.tr("New window"), icon: "add", action: () => apps.newWindow(slotItem.app) },
                                    { text: slotItem.app.pinned ? Translation.tr("Unpin") : Translation.tr("Pin"), icon: "keep", action: () => apps.togglePin(slotItem.app) },
                                    { separator: true },
                                    { text: Translation.tr("Close"), icon: "close", enabled: slotItem.running > 0, action: () => apps.closeAll(slotItem.app) }
                                ], slotItem.mapToItem(all, slotItem.width / 2, 0).x, all.height - dock.full - 6)
                                DockIcon { width: dock.icon; height: width; anchors.centerIn: parent; restSize: width; maxSize: width; source: apps.icon(slotItem.app); dark: look.dark }
                            }
                        }
                    }
                }
                Rectangle { // the name over the icon under the pointer
                    id: tip
                    property var over: null
                    visible: opacity > 0
                    opacity: over && win.out && !menu.open ? 1 : 0
                    Behavior on opacity { Anim { type: Anim.FastEffects } }
                    property string text: ""
                    property real middle: 0
                    onOverChanged: if (over) { text = over.name; middle = over.mapToItem(all, over.width / 2, 0).x; }
                    x: Math.round(middle - width / 2)
                    y: all.height - dock.full - height - 8
                    width: tipText.implicitWidth + 24; height: 28; radius: 14
                    color: look.surface
                    Label { id: tipText; look: look; anchors.centerIn: parent; text: tip.text; size: 12.5 }
                }
                DockMenu { id: menu }

                component Slot: Item {
                    id: cell
                    property string name: ""
                    property int running: 0
                    property bool focused: false
                    default property alias inner: art.data
                    signal used()
                    signal more()
                    width: dock.icon + 4; height: dock.icon + 6
                    Item {
                        id: art
                        width: parent.width; height: dock.icon
                        scale: press.pressed ? 0.92 : 1
                        y: press.containsMouse ? -3 : 0
                        Behavior on y { Anim { type: Anim.FastSpatial } }
                        Behavior on scale { Anim { type: Anim.FastSpatial } }
                    }
                    Rectangle {
                        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: -1 }
                        visible: cell.running > 0
                        width: cell.focused ? 14 : 4; height: 4; radius: 2
                        color: cell.focused ? look.accent : look.second
                        Behavior on width { Anim { type: Anim.FastSpatial } }
                    }
                    MouseArea {
                        id: press
                        anchors { fill: parent; margins: -4 }
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        cursorShape: Qt.PointingHandCursor
                        onContainsMouseChanged: { if (containsMouse) tip.over = cell; else if (tip.over === cell) tip.over = null; }
                        onClicked: mouse => mouse.button === Qt.RightButton ? cell.more() : cell.used()
                    }
                    Component.onDestruction: if (tip.over === cell) tip.over = null // its app was closed under the pointer
                    Accessible.role: Accessible.Button
                    Accessible.name: cell.name
                    Accessible.onPressAction: cell.used()
                }
            }
        }
    }
}
