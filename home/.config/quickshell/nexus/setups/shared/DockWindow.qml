import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs
import qs.services
import qs.modules.common
import qs.modules.ii.dock

// The window of a setup's dock: when it is out, what takes the pointer, the menu and the name under the pointer. The setup draws the dock in it.
PanelWindow {
    id: win
    required property DockApps apps
    required property Item dock             // what is drawn, at the lower edge
    required property real full             // its height when it is out
    // how much wider the screen counts: a bar at the left or right moves the middle
    readonly property real shift: ({ left: 1, right: -1 })[GlobalStates.barOpen ? Setups.barPlace : ""] * Appearance.sizes.verticalBarWidth || 0
    readonly property int workspace: Hyprland.monitorFor(screen)?.activeWorkspace?.id ?? -1
    readonly property var windows: HyprlandData.windowList.filter(w => w.workspace?.id === win.workspace && !w.hidden)
    readonly property real top: (screen?.height ?? 1080) - win.full
    // a window in the way: one that reaches down to the dock and under it
    readonly property bool blocked: windows.some(w => w.fullscreen > 0 || (w.at[1] + w.size[1] - (screen?.y ?? 0) > win.top
        && w.at[0] - (screen?.x ?? 0) < (win.screen.width + win.shift + dock.width) / 2 && w.at[0] + w.size[0] - (screen?.x ?? 0) > (win.screen.width + win.shift - dock.width) / 2))
    readonly property bool pinned: Config.options.dock.pinnedOnStartup && !Config.options.dock.smartHide
    property bool near: false
    readonly property bool out: pinned || !blocked || near || menu.open
    // the slot under the pointer, and its name for the DockTip
    property Item over: null
    property string overName: ""
    property real overMiddle: 0
    onOverChanged: if (over) { overName = over.name; overMiddle = over.mapToItem(all, over.width / 2, 0).x; }
    readonly property bool tipShown: over !== null && out && !menu.open
    function showMenu(slot, entries) { menu.show(entries, slot.mapToItem(all, slot.width / 2, 0).x, all.height - win.full - 6); }

    color: "transparent"
    exclusionMode: pinned ? ExclusionMode.Normal : ExclusionMode.Ignore
    exclusiveZone: pinned ? win.full : 0
    WlrLayershell.namespace: "nexus-setup-dock"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: menu.open ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    anchors.bottom: true
    implicitWidth: Math.min(screen?.width ?? 1920, Math.max(700, dock.width + 200))
    implicitHeight: 340
    mask: Region { regions: menu.open ? [whole] : [shape] }
    Region { id: whole; item: all }
    Region { id: shape; item: reach }
    Item { id: all; anchors.fill: parent }
    MouseArea { anchors.fill: parent; enabled: menu.open; acceptedButtons: Qt.LeftButton | Qt.RightButton; onClicked: menu.close() }

    Item { // what the pointer can reach: the dock, or the edge it waits behind
        id: reach
        anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter }
        width: win.dock.width + (win.out ? 0 : 60)
        height: Math.max(win.dock.height, Config.options.dock.hoverToReveal ? Math.max(2, Config.options.dock.hoverRegionHeight) : 0)
    }
    // for the whole window, which only gets the pointer in `reach`: the icons take it from an item beside them, also while they are out of sight
    HoverHandler { onHoveredChanged: { if (hovered) { away.stop(); if (Config.options.dock.hoverToReveal) win.near = true; } else away.restart(); } }
    Timer { id: away; interval: 350; onTriggered: win.near = false }
    DockMenu { id: menu; z: 10 }
}
