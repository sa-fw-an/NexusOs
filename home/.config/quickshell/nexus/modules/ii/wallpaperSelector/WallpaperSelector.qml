import qs
import qs.services
import qs.modules.common
import qs.modules.common.act
import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

Scope {
    id: root

    Loader {
        id: wallpaperSelectorLoader
        active: GlobalStates.wallpaperSelectorOpen

        sourceComponent: PanelWindow {
            id: panelWindow
            readonly property HyprlandMonitor monitor: Hyprland.monitorFor(panelWindow.screen)
            property bool monitorIsFocused: (Hyprland.focusedMonitor?.id == monitor?.id)

            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "quickshell:wallpaperSelector"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
            color: "transparent"

            readonly property real gap: Appearance.sizes.hyprlandGapsOut
            readonly property real barAcross: Config.options.bar.vertical ? 0 : Appearance.sizes.barHeight
            readonly property real barAtSide: Config.options.bar.vertical ? Appearance.sizes.verticalBarWidth : 0
            anchors.top: true
            margins {
                top: gap + (Config.options.bar.bottom ? 0 : barAcross)
            }

            mask: Region {
                item: content
            }

            implicitHeight: Math.min(Appearance.sizes.wallpaperSelectorHeight, (screen?.height ?? 1080) - barAcross - 2 * gap)
            implicitWidth: Math.min(Appearance.sizes.wallpaperSelectorWidth, (screen?.width ?? 1920) - 2 * (barAtSide + gap))

            Component.onCompleted: {
                GlobalFocusGrab.addDismissable(panelWindow);
            }
            Component.onDestruction: {
                GlobalFocusGrab.removeDismissable(panelWindow);
            }
            Connections {
                target: GlobalFocusGrab
                function onDismissed() {
                    GlobalStates.wallpaperSelectorOpen = false;
                }
            }

            WallpaperSelectorContent {
                id: content
                anchors {
                    fill: parent
                }
            }
        }
    }

    Connections { // the download goes on when the selector is closed, and the selector was the only one to say that it failed
        target: WallpaperCollection
        enabled: !GlobalStates.wallpaperSelectorOpen
        function onErrorChanged() {
            if (WallpaperCollection.error === "download") Act.say(Translation.tr("The download did not finish. Try again."), "");
            else if (WallpaperCollection.error === "exists") Act.say(Translation.tr("Another picture with this name is already in the folder"), "");
        }
    }

    // The file window takes a moment to come: asked for again before that, it closes as soon as it is there
    property bool unwanted: false
    readonly property var arrived: onTheWay.running ? root.findPicker() : null
    onArrivedChanged: if (root.arrived) Qt.callLater(root.greet) // later: it ends what `arrived` looks at
    function greet() {
        const picker = root.arrived;
        if (!picker) return;
        onTheWay.stop();
        if (root.unwanted) picker.close();
        root.unwanted = false;
    }
    Timer { id: onTheWay; interval: 5000 }
    function findPicker(): var { return ToplevelManager.toplevels.values.find(t => t.title === "Choose wallpaper") ?? null; }

    function toggleWallpaperSelector() {
        if (Config.options.wallpaperSelector.useSystemFileDialog) {
            // the same key closes it again; behind another window it comes to the front first
            const picker = root.findPicker();
            if (picker?.activated) { picker.close(); return; }
            if (!picker && onTheWay.running) { root.unwanted = !root.unwanted; return; }
            if (!picker) { root.unwanted = false; onTheWay.restart(); }
            Wallpapers.openFallbackPicker(Appearance.m3colors.darkmode);
            return;
        }
        GlobalStates.wallpaperSelectorOpen = !GlobalStates.wallpaperSelectorOpen
    }

    IpcHandler {
        target: "wallpaperSelector"

        function more(): void {
            GlobalStates.wallpaperSelectorOnline = true;
            GlobalStates.wallpaperSelectorOpen = true;
        }

        function toggle(): void {
            root.toggleWallpaperSelector();
        }

        function random(): void {
            Wallpapers.randomFromCurrentFolder();
        }
    }

    GlobalShortcut {
        name: "wallpaperSelectorToggle"
        description: "Toggle wallpaper selector"
        onPressed: {
            root.toggleWallpaperSelector();
        }
    }

    GlobalShortcut {
        name: "wallpaperSelectorRandom"
        description: "Select random wallpaper in current folder"
        onPressed: {
            Wallpapers.randomFromCurrentFolder();
        }
    }
}
