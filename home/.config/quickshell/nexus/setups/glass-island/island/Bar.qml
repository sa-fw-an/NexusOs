import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs
import qs.services
import qs.services.core
import qs.services.dashboard
import qs.services.media
import qs.modules.common
import qs.modules.ii.bar

// Stands in for the bar: the island on every screen, the Dashboard under it, and the bar's own calls and shortcuts.
Scope {
    id: root
    property bool alone: false // the usual panel is still there for a moment after a switch, with the same names
    Timer { running: true; interval: 600; onTriggered: root.alone = true }
    signal asked(string screen, string page)
    signal flipped(string screen, string page) // the same again closes it
    readonly property var wanted: Config.options.bar.screenList ?? []
    function onBar(name: string): bool { return GlobalStates.barOpen && !GlobalStates.screenLocked && (root.wanted.length === 0 || root.wanted.includes(name)); }

    Variants {
        model: root.wanted.length === 0 ? Screens.screens : Screens.screens.filter(s => root.wanted.includes(s.name))
        LazyLoader {
            id: slot
            required property var modelData
            active: GlobalStates.barOpen && !GlobalStates.screenLocked
            component: Island { screen: slot.modelData; caller: root }
        }
    }
    LazyLoader {
        id: board
        readonly property bool here: root.onBar(Dashboard.screenName) // elsewhere it has a place of its own
        readonly property bool now: here && Dashboard.mapped
        activeAsync: here && Dashboard.built
        onNowChanged: if (now) active = true
        Component.onDestruction: if (board.loading) board.item; // as BarContent.qml
        component: DashboardPanel {
            screen: Screens.screens.find(s => s.name === Dashboard.screenName) ?? ActiveScreen.screen
            fromClock: false
            anchorRect: Qt.rect((screen?.width ?? 1920) / 2 - 80, 8, 160, 28)
        }
    }
    Connections { // the island's own music page stands in for the media card
        target: MediaIsland
        function onOpenChanged() {
            if (!MediaIsland.open) return;
            const name = MediaIsland.screenName || ActiveScreen.name;
            Qt.callLater(() => { MediaIsland.hide(); MediaIsland.closed(); if (root.onBar(name)) root.flipped(name, "media"); else Dashboard.show(name, "media"); });
        }
    }

    IpcHandler {
        enabled: root.alone
        target: "bar"
        function toggle(): void { GlobalStates.setBar(!GlobalStates.barOpen, "ipc"); }
        function close(): void { GlobalStates.setBar(false, "ipc"); }
        function open(): void { GlobalStates.setBar(true, "ipc"); }
        function state(): string {
            return JSON.stringify({ open: GlobalStates.barOpen, hiddenBy: GlobalStates.barHiddenBy, hiddenForS: GlobalStates.barHiddenAt > 0 ? Math.round((Date.now() - GlobalStates.barHiddenAt) / 1000) : 0 });
        }
    }
    IpcHandler {
        enabled: root.alone
        target: "islandPage"
        function open(page: string): void { root.asked(ActiveScreen.name, page); }
        function close(): void { root.asked(ActiveScreen.name, ""); }
    }
    GlobalShortcut { name: "barToggle"; description: "Toggles bar on press"; onPressed: GlobalStates.setBar(!GlobalStates.barOpen, "user") }
    GlobalShortcut { name: "barOpen"; description: "Opens bar on press"; onPressed: GlobalStates.setBar(true, "user") }
    GlobalShortcut { name: "barClose"; description: "Closes bar on press"; onPressed: GlobalStates.setBar(false, "user") }
}
