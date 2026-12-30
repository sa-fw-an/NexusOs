import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell.Io
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland

Scope { // Scope
    id: root
    property bool pinned: Config.options?.osk.pinnedOnStartup ?? false
    Component.onCompleted: {
        Ydotool.load(); // lets go what the shell before this one left pressed
        placeFile.setText("{}\n");
    }

    // $XDG_RUNTIME_DIR/nexus-osk.json: { screen, x, y, width, height } of the keys in logical pixels of that screen, {} while there is no
    // keyboard. Read by Spotlight, another program. A window does not know its own place (a bar below or beside moves it): Hyprland is asked
    FileView {
        id: placeFile
        path: `${Quickshell.env("XDG_RUNTIME_DIR")}/nexus-osk.json`
        preload: false
        printErrors: false
    }
    Timer {
        id: placeDelay
        interval: 60
        onTriggered: if (oskLoader.item?.keysBox) placeAsk.running = true; else placeFile.setText("{}\n")
    }
    Connections { target: oskLoader; function onItemChanged() { placeDelay.restart(); } }
    Process {
        id: placeAsk
        command: ["hyprctl", "-j", "layers"]
        stdout: StdioCollector {
            onStreamFinished: {
                const win = oskLoader.item;
                if (!win?.keysBox) return;
                const [x, y, w, h] = JSON.parse(win.keysBox);
                let name = win.screen?.name ?? "", at = null;
                try {
                    const all = JSON.parse(text);
                    for (const n in all) for (const l of Object.values(all[n].levels).flat())
                        if (l.namespace === "quickshell:osk") { name = n; at = l; }
                } catch (e) {}
                const s = Quickshell.screens.find(q => q.name === name) ?? win.screen;
                if (!s) return;
                const wx = at ? at.x - s.x : (s.width - win.width) / 2, wy = at ? at.y - s.y : s.height - win.height;
                placeFile.setText(JSON.stringify({ screen: name, x: Math.round(wx + x), y: Math.round(wy + y), width: Math.round(w), height: Math.round(h) }) + "\n");
            }
        }
    }

    // The dock keeps its place at the lower edge and the keyboard stands above it, also while the dock is hidden: it comes when the
    // pointer goes there, and the keyboard would lie over it. Not for a dock that reserves its room: Hyprland has moved us already.
    readonly property real dockRoom: {
        const dock = Config.options.dock, bar = Config.options.bar;
        if (!dock.enable || (Setups.has("dock") && dock.pinnedOnStartup && !dock.smartHide)) return 0;
        const icon = Math.round(Math.max(32, Math.min(104, dock.height * 56 / 60)));
        const room = icon + Math.round(icon * 0.12) + Math.round(icon * 0.16) + 8; // modules/ii/dock/Dock.qml; the docks of the setups are lower
        return Math.max(0, room - (bar.bottom && !bar.vertical && !bar.autoHide.enable ? Appearance.sizes.barHeight : 0));
    }

    component OskControlButton: GroupButton { // Pin button
        baseWidth: 40
        baseHeight: 40
        clickedWidth: baseWidth
        clickedHeight: baseHeight + 10
        buttonRadius: Appearance.rounding.normal
    }

    Loader {
        id: oskLoader
        active: GlobalStates.oskOpen
        onActiveChanged: {
            if (!oskLoader.active) {
                Ydotool.releaseAllKeys();
            }
        }
        
        sourceComponent: PanelWindow { // Window
            id: oskRoot
            visible: oskLoader.active && !GlobalStates.screenLocked

            anchors {
                bottom: true
                left: true
                right: true
            }
            margins.bottom: root.dockRoom

            function hide() {
                GlobalStates.oskOpen = false
            }
            exclusiveZone: root.pinned ? implicitHeight - Appearance.sizes.hyprlandGapsOut : 0
            implicitWidth: oskBackground.width + Appearance.sizes.elevationMargin * 2
            implicitHeight: oskBackground.height + Appearance.sizes.elevationMargin * 2
            WlrLayershell.namespace: "quickshell:osk"
            WlrLayershell.layer: WlrLayer.Overlay
            // Hyprland 0.49: Focus is always exclusive and setting this breaks mouse focus grab
            color: "transparent"

            mask: Region {
                item: oskBackground
            }

            // Make it usable with other panels
            Component.onCompleted: {
                GlobalFocusGrab.addPersistent(oskRoot);
                GlobalFocusGrab.keyboard = oskRoot;
            }
            Component.onDestruction: {
                GlobalFocusGrab.removePersistent(oskRoot);
                GlobalFocusGrab.keyboard = null;
            }
            // Where the keys are (the window is as wide as the screen), for Spotlight, which must not take a tap on them for a click outside
            readonly property string keysBox: oskRoot.visible && oskRoot.backingWindowVisible
                ? JSON.stringify([oskBackground.x, oskBackground.y, oskBackground.width, oskBackground.height, oskRoot.width, oskRoot.height, root.pinned, root.dockRoom]) : ""
            onKeysBoxChanged: placeDelay.restart()

            // Background
            StyledRectangularShadow {
                target: oskBackground
            }
            Rectangle {
                id: oskBackground
                anchors.centerIn: parent
                color: Appearance.colors.colLayer0
                radius: Appearance.rounding.windowRounding
                property real padding: Appearance.spacing.s
                implicitWidth: oskRowLayout.implicitWidth + padding * 2
                implicitHeight: oskRowLayout.implicitHeight + padding * 2

                Keys.onPressed: (event) => { // Esc to close
                    if (event.key === Qt.Key_Escape) {
                        oskRoot.hide()
                    }
                }

                RowLayout {
                    id: oskRowLayout
                    anchors.centerIn: parent
                    spacing: Appearance.spacing.xs
                    VerticalButtonGroup {
                        OskControlButton { // Pin button
                            Accessible.name: Translation.tr("Pin")
                            toggled: root.pinned
                            downAction: () => root.pinned = !root.pinned
                            contentItem: MaterialSymbol {
                                text: "keep"
                                horizontalAlignment: Text.AlignHCenter
                                iconSize: Appearance.font.pixelSize.larger
                                color: root.pinned ? Appearance.m3colors.m3onPrimary : Appearance.colors.colOnLayer0
                            }
                        }
                        OskControlButton {
                            Accessible.name: Translation.tr("Hide keyboard")
                            onClicked: () => {
                                oskRoot.hide()
                            }
                            contentItem: MaterialSymbol {
                                horizontalAlignment: Text.AlignHCenter
                                text: "keyboard_hide"
                                iconSize: Appearance.font.pixelSize.larger
                            }
                        }
                    }
                    Rectangle {
                        Layout.topMargin: Appearance.spacing.l
                        Layout.bottomMargin: Appearance.spacing.l
                        Layout.fillHeight: true
                        implicitWidth: 1
                        color: Appearance.colors.colOutlineVariant
                    }
                    OskContent {
                        id: oskContent
                        Layout.fillWidth: true
                    }
                }
            }

        }
    }

    IpcHandler {
        target: "osk"

        // where its buttons in the bar are, for Spotlight: a click there must reach them
        function buttons(): string { return OskButtons.places(); }

        function toggle(): void {
            GlobalStates.oskOpen = !GlobalStates.oskOpen;
        }

        function close(): void {
            GlobalStates.oskOpen = false
        }

        function open(): void {
            GlobalStates.oskOpen = true
        }
    }

    GlobalShortcut {
        name: "oskToggle"
        description: "Toggles on screen keyboard on press"

        onPressed: {
            GlobalStates.oskOpen = !GlobalStates.oskOpen;
        }
    }

    GlobalShortcut {
        name: "oskOpen"
        description: "Opens on screen keyboard on press"

        onPressed: {
            GlobalStates.oskOpen = true
        }
    }

    GlobalShortcut {
        name: "oskClose"
        description: "Closes on screen keyboard on press"

        onPressed: {
            GlobalStates.oskOpen = false
        }
    }

}
