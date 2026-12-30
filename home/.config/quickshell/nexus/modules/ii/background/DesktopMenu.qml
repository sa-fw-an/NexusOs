pragma ComponentBehavior: Bound
import qs
import qs.services
import qs.modules.common
import qs.modules.common.menu
import qs.modules.common.motion
import qs.services.perfcount
import qs.modules.ii.background.widgets
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.modules.common.act

/**
 * NexusOS desktop (wallpaper) right-click menu.
 * One per screen, owned by Background.qml. The menu surface is a small Overlay layer
 * that only exists while the menu is open (or fading out), so it costs nothing when idle.
 * popup(x, y) takes screen-local logical coordinates.
 */
Scope {
    id: root
    required property var screen
    property bool widgetsHere: true // false on a Remote Desktop screen that shows none
    property bool open: false
    property real clickX: 0
    property real clickY: 0

    readonly property string home: Quickshell.env("HOME")
    readonly property string settingsScript: Quickshell.shellPath("scripts/settings/open.sh")

    // Entries shown: the desktop list, or a caller-provided list (widget menu) via popupWith().
    // Entry kinds: MenuList's, plus run, and instant / delay for actions that need the menu gone first
    property var customEntries: null
    readonly property var entries: customEntries ?? desktopEntries
    // the empty desktop of custom/showdesktop.lua
    readonly property bool desktopShown: (Hyprland.focusedWorkspace?.name ?? "").startsWith("nx-desktop-")
    readonly property var desktopEntries: [
        { icon: "folder_open", text: Translation.tr("Open Files"), run: () => Act.launch(["nautilus", "--new-window", root.home], Translation.tr("Couldn't open Files")) },
        { separator: true },
        { icon: "wallpaper", text: Translation.tr("Change wallpaper"), run: () => Quickshell.execDetached([root.settingsScript, "Wallpaper"]) },
        ...(Wallpapers.canUndo ? [{ icon: "undo", text: Translation.tr("Previous wallpaper"), run: () => Wallpapers.undo() }] : []),
        { icon: "monitor", text: Translation.tr("Display settings"), run: () => Quickshell.execDetached([root.settingsScript, "Displays"]) },
        { icon: "settings", text: Translation.tr("Settings"), run: () => Quickshell.execDetached([root.settingsScript]) },
        ...(root.widgetsHere ? [{ icon: "widgets", text: Translation.tr("Widgets"), run: () => WidgetRegistry.openStore(root.screen?.name ?? "") }] : []),
        ...(WidgetRegistry.canUndo ? [{ icon: "undo", text: WidgetRegistry.undoText, run: () => WidgetRegistry.undo() }] : []),
        { separator: true },
        { icon: MaterialThemeLoader.effectiveDark ? "light_mode" : "dark_mode",
          text: MaterialThemeLoader.effectiveDark ? Translation.tr("Light appearance") : Translation.tr("Dark appearance"),
          // the circle wipe freezes a frame of the screen: let the menu unmap first
          instant: true, delay: 70, run: () => MaterialThemeLoader.toggleLightDark() },
        { icon: "desktop_windows", text: root.desktopShown ? Translation.tr("Bring windows back") : Translation.tr("Show desktop"),
          instant: true, delay: 70, run: () => Act.run([root.home + "/.local/bin/nexus-show-desktop"], Translation.tr("Couldn't show the desktop")) },
        { icon: "grid_view", text: Translation.tr("Mission Control"), run: () => Act.launch(["qs", "-c", "mission", "ipc", "call", "mission", "open"], Translation.tr("Couldn't open Mission Control")) },
        { icon: "terminal", text: Translation.tr("New terminal"), run: () => Act.launch(["env", "-C", root.home, "kitty", "--directory", root.home], Translation.tr("Couldn't open a terminal")) },
        { separator: true },
        { icon: "lock", text: Translation.tr("Lock screen"), instant: true, delay: 70, run: () => Quickshell.execDetached([Act.tool, "--lock"]) },
    ]

    function popupWith(x, y, list) {
        if (!list || list.length === 0) { close(); return; } // a widget that is gone has no menu
        show(x, y, list);
    }
    function popup(x, y) { show(x, y, null); }
    function show(x, y, list) {
        customEntries = list;
        clickX = x;
        clickY = y;
        fadeOut.stop();
        open = true;
    }
    function close() {
        if (!open) return;
        fadeOut.restart(); // first: the window lives as long as one of the two is true
        open = false;
    }
    function trigger(i) {
        const e = entries[i];
        if (!e || e.separator || e.header !== undefined) return;
        if (e.instant) {
            open = false;
            fadeOut.stop(); // unmap now, no fade
        } else {
            close();
        }
        if (e.delay) {
            runLater.fn = e.run;
            runLater.interval = e.delay;
            runLater.restart();
        } else {
            e.run();
        }
    }
    Connections {
        target: GlobalStates
        function onScreenLockedChanged() { if (GlobalStates.screenLocked) { root.open = false; fadeOut.stop(); } }
    }

    Timer { id: fadeOut; interval: Appearance.animation.motion.effect(110) + 20 }
    Timer {
        id: runLater
        property var fn: null
        onTriggered: { fn?.(); fn = null; }
    }

    LazyLoader {
        active: root.open || fadeOut.running
        component: PanelWindow {
            id: win
            FrameTap { name: "menu" } // perfProbe frame counter
            readonly property real pad: 14 // room for the shadow
            readonly property real boxW: box.width
            readonly property real boxH: box.height
            // flip to the other side of the cursor near the right / bottom edges, macOS style
            readonly property real boxX: {
                const sw = root.screen.width;
                let x = root.clickX + 2;
                if (x + boxW > sw - 6) x = root.clickX - boxW - 2;
                return Math.round(Math.max(6, Math.min(sw - boxW - 6, x)));
            }
            readonly property real boxY: {
                const sh = root.screen.height;
                let y = root.clickY + 2;
                if (y + boxH > sh - 6) y = root.clickY - boxH - 2;
                return Math.round(Math.max(6, Math.min(sh - boxH - 6, y)));
            }

            screen: root.screen
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "noanim" // our own fade; no Hyprland map animation
            WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            anchors { top: true; left: true }
            margins { left: boxX - pad; top: boxY - pad }
            implicitWidth: boxW + pad * 2
            implicitHeight: boxH + pad * 2
            mask: Region { item: box }

            HyprlandFocusGrab {
                windows: [win]
                active: root.open
                onCleared: root.close()
            }

            Item {
                id: content
                anchors.fill: parent
                property bool shown: false // the window is made while `open` is already true: start from 0, so the fade in plays
                Component.onCompleted: shown = true
                opacity: root.open && shown ? 1 : 0
                Behavior on opacity {
                    id: fade // its target decides the length: root.open may still read as before when the fade starts
                    Anim { type: Anim.FastEffects; baseDuration: fade.targetValue > 0 ? 150 : 110 }
                }
                Keys.onEscapePressed: root.close()

                MenuSurface {
                    id: box
                    x: win.pad
                    y: win.pad
                    width: list.width + padding * 2
                    height: list.implicitHeight + padding * 2

                    MenuList {
                        id: list
                        x: box.padding
                        y: box.padding
                        width: implicitWidth
                        height: implicitHeight
                        minWidth: 220
                        focus: true
                        entries: root.entries
                        onTriggered: index => root.trigger(index)
                    }
                }
            }
        }
    }
}
