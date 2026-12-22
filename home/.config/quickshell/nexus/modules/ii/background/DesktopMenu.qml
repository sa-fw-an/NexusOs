pragma ComponentBehavior: Bound
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.ii.background.widgets
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland

/**
 * NexusOS desktop (wallpaper) right-click menu.
 * One per screen, owned by Background.qml. The menu surface is a small Overlay layer
 * that only exists while the menu is open (or fading out), so it costs nothing when idle.
 * popup(x, y) takes screen-local logical coordinates.
 */
Scope {
    id: root
    required property var screen
    property bool open: false
    property real clickX: 0
    property real clickY: 0
    property int current: -1

    readonly property string home: Quickshell.env("HOME")
    readonly property string settingsScript: Quickshell.shellPath("scripts/settings/open.sh")

    // Entries shown: the desktop list, or a caller-provided list (widget menu) via popupWith().
    // Entry kinds: { icon, text, run, checked?, instant?, delay? } | { separator: true } | { header: "Text", small? }
    property var customEntries: null
    readonly property var entries: customEntries ?? desktopEntries
    readonly property var desktopEntries: [
        { icon: "terminal", text: "New Terminal", run: () => Quickshell.execDetached({ command: ["kitty", "--directory", root.home], workingDirectory: root.home }) },
        { icon: "folder_open", text: "Open Home", run: () => Quickshell.execDetached({ command: ["nautilus", "--new-window", root.home], workingDirectory: root.home }) },
        { separator: true },
        { icon: "wallpaper", text: "Change Wallpaper…", run: () => Quickshell.execDetached([root.settingsScript, "Appearance"]) },
        { icon: "monitor", text: "Display Settings", run: () => Quickshell.execDetached([root.settingsScript, "Displays"]) },
        { icon: "settings", text: "Settings", run: () => Quickshell.execDetached([root.settingsScript]) },
        { icon: "widgets", text: "Widgets…", run: () => WidgetRegistry.openStore(root.screen?.name ?? "") },
        { separator: true },
        { icon: MaterialThemeLoader.effectiveDark ? "light_mode" : "dark_mode",
          text: MaterialThemeLoader.effectiveDark ? "Light Appearance" : "Dark Appearance",
          // the circle wipe freezes a frame of the screen: let the menu unmap first
          instant: true, delay: 70, run: () => MaterialThemeLoader.toggleLightDark() },
        { icon: "grid_view", text: "Mission Control", run: () => Quickshell.execDetached(["qs", "-c", "mission", "ipc", "call", "mission", "open"]) },
        { icon: "lock", text: "Lock Screen", instant: true, delay: 70, run: () => Quickshell.execDetached(["qs", "-c", "nexus", "ipc", "call", "lock", "activate"]) },
    ]

    function popupWith(x, y, list) {
        popup(x, y);
        customEntries = list;
    }
    function popup(x, y) {
        customEntries = null;
        clickX = x;
        clickY = y;
        current = -1;
        fadeOut.stop();
        open = true;
    }
    function close() {
        if (!open) return;
        open = false;
        fadeOut.restart();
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
    function step(dir) {
        const n = entries.length;
        let i = current < 0 ? (dir > 0 ? -1 : n) : current;
        for (let k = 0; k < n; k++) {
            i = (((i + dir) % n) + n) % n;
            if (!entries[i].separator && entries[i].header === undefined) { current = i; return; }
        }
    }

    Connections {
        target: GlobalStates
        function onScreenLockedChanged() { if (GlobalStates.screenLocked) { root.open = false; fadeOut.stop(); } }
    }

    Timer { id: fadeOut; interval: 120 }
    Timer {
        id: runLater
        property var fn: null
        onTriggered: { fn?.(); fn = null; }
    }

    LazyLoader {
        active: root.open || fadeOut.running
        component: PanelWindow {
            id: win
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
                focus: true
                opacity: root.open ? 1 : 0
                Behavior on opacity {
                    NumberAnimation { duration: root.open ? 140 : 110; easing.type: Easing.OutCubic }
                }
                transform: Scale {
                    origin.x: root.clickX - win.boxX + win.pad
                    origin.y: root.clickY - win.boxY + win.pad
                    xScale: 0.96 + 0.04 * content.opacity
                    yScale: 0.96 + 0.04 * content.opacity
                }

                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Escape) root.close();
                    else if (event.key === Qt.Key_Down || event.key === Qt.Key_Tab) root.step(1);
                    else if (event.key === Qt.Key_Up || event.key === Qt.Key_Backtab) root.step(-1);
                    else if (event.key === Qt.Key_Home) { root.current = -1; root.step(1); }
                    else if (event.key === Qt.Key_End) { root.current = -1; root.step(-1); }
                    else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                        if (root.current >= 0) root.trigger(root.current);
                    } else return;
                    event.accepted = true;
                }

                StyledRectangularShadow {
                    target: box
                }

                Rectangle {
                    id: box
                    x: win.pad
                    y: win.pad
                    readonly property real padding: 5
                    width: 228
                    height: column.implicitHeight + padding * 2
                    radius: Appearance.rounding.small
                    color: Appearance.colors.colLayer0
                    border.width: 1
                    border.color: Appearance.colors.colCardBorder

                    ColumnLayout {
                        id: column
                        spacing: 0
                        x: box.padding
                        y: box.padding
                        width: box.width - box.padding * 2

                        Repeater {
                            model: root.entries
                            delegate: Item {
                                id: row
                                required property var modelData
                                required property int index
                                readonly property bool isSeparator: modelData.separator === true
                                readonly property bool isHeader: modelData.header !== undefined
                                readonly property bool highlighted: root.current === index
                                Layout.fillWidth: true
                                implicitHeight: isSeparator ? 9 : isHeader ? (modelData.small ? 22 : 28) : 30

                                Rectangle {
                                    visible: row.isSeparator
                                    anchors.verticalCenter: parent.verticalCenter
                                    x: 9
                                    width: parent.width - 18
                                    height: 1
                                    color: Appearance.colors.colOutlineVariant
                                }

                                StyledText {
                                    visible: row.isHeader
                                    anchors.left: parent.left
                                    anchors.leftMargin: 10
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: row.modelData.header ?? ""
                                    font.pixelSize: row.modelData.small ? 11 : 13
                                    font.weight: row.modelData.small ? Font.Medium : Font.DemiBold
                                    color: row.modelData.small ? Appearance.colors.colSubtext : Appearance.colors.colOnLayer0
                                }
                                Rectangle {
                                    visible: !row.isSeparator && !row.isHeader
                                    anchors.fill: parent
                                    radius: box.radius - box.padding // concentric with the menu box
                                    color: row.highlighted ? Appearance.colors.colSecondaryContainer : "transparent"

                                    MaterialSymbol {
                                        id: icon
                                        anchors.left: parent.left
                                        anchors.leftMargin: 9
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: row.modelData.icon ?? ""
                                        iconSize: 18
                                        color: row.highlighted ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colSubtext
                                    }
                                    StyledText {
                                        anchors.left: icon.right
                                        anchors.leftMargin: 10
                                        anchors.right: parent.right
                                        anchors.rightMargin: 10
                                        anchors.verticalCenter: parent.verticalCenter
                                        elide: Text.ElideRight
                                        font.pixelSize: Appearance.font.pixelSize.smallie
                                        text: row.modelData.text ?? ""
                                        color: row.highlighted ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer0
                                    }
                                    MaterialSymbol {
                                        visible: row.modelData.checked === true
                                        anchors.right: parent.right
                                        anchors.rightMargin: 9
                                        anchors.verticalCenter: parent.verticalCenter
                                        text: "check"
                                        iconSize: 18
                                        color: row.highlighted ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colPrimary
                                    }
                                }

                                MouseArea {
                                    visible: !row.isSeparator && !row.isHeader
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    onEntered: root.current = row.index
                                    onExited: if (root.current === row.index) root.current = -1
                                    onClicked: root.trigger(row.index)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
