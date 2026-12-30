pragma ComponentBehavior: Bound
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.widgets.surface
import qs.modules.common.motion
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland

/**
 * NexusOS "Project" panel (SUPER+P, Windows style): Laptop screen only / Duplicate / Extend /
 * Second screen only. A small centered card on the screen you are on; arrows or SUPER+P again
 * move, Enter / click applies (15 s "Keep these display settings?" countdown), Esc closes.
 * Logic and state: services/DisplayMode.qml (shared with Settings → Displays).
 */
Scope {
    id: root
    property string openedOn: ""
    property int sel: 0
    readonly property bool open: DisplayMode.panelOpen && !GlobalStates.screenLocked
    // the screen it opened on; if that one was just turned off, the one you are on now
    readonly property var targetScreen: Quickshell.screens.find(s => s.name === root.openedOn) ?? ActiveScreen.screen

    function usable(i) {
        const m = DisplayMode.modes[i];
        return !!m && DisplayMode.disabledReason(m.id) === "";
    }
    function selectCurrent() {
        const i = DisplayMode.modes.findIndex(m => m.id === DisplayMode.current);
        root.sel = i >= 0 ? i : 0;
        if (!root.usable(root.sel)) root.step(1);
    }
    function step(dir) {
        const n = DisplayMode.modes.length;
        let i = root.sel;
        for (let k = 0; k < n; k++) {
            i = (((i + dir) % n) + n) % n;
            if (root.usable(i)) { root.sel = i; return; }
        }
    }
    function apply(id) {
        if (DisplayMode.confirming) return;
        id = id ?? DisplayMode.modes[root.sel]?.id;
        if (!id || DisplayMode.disabledReason(id) !== "") return;
        if (id === DisplayMode.current) { DisplayMode.closePanel(); return; }
        DisplayMode.select(id);
    }
    // SUPER+P: open, or move to the next mode while open
    function cycle() {
        if (GlobalStates.screenLocked) return;
        if (!DisplayMode.panelOpen) DisplayMode.openPanel();
        else if (!DisplayMode.confirming) root.step(1);
    }
    function close() {
        if (DisplayMode.confirming) DisplayMode.revert();
        DisplayMode.closePanel();
    }

    Connections {
        target: DisplayMode
        function onPanelOpenChanged() {
            if (DisplayMode.panelOpen) {
                root.openedOn = ActiveScreen.name;
                root.selectCurrent();
                fadeOut.stop();
            } else {
                fadeOut.restart();
            }
        }
        function onConfirmingChanged() {
            // kept or reverted: done
            if (!DisplayMode.confirming && DisplayMode.panelOpen) DisplayMode.closePanel();
        }
    }
    Connections {
        target: GlobalStates
        function onScreenLockedChanged() { if (GlobalStates.screenLocked) DisplayMode.closePanel(); }
    }
    Timer { id: fadeOut; interval: Appearance.animation.motion.effect(110) + 20 }

    GlobalShortcut {
        name: "displayModeCycle"
        description: "Project: open the display mode panel, or move to the next mode"
        onPressed: root.cycle()
    }
    GlobalShortcut {
        name: "displayModeToggle"
        description: "Project: open / close the display mode panel"
        onPressed: DisplayMode.panelOpen ? root.close() : root.cycle()
    }

    LazyLoader {
        active: (root.open || fadeOut.running) && root.targetScreen !== null
        component: PanelWindow {
            id: win
            readonly property real pad: 16 // room for the shadow
            screen: root.targetScreen
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "noanim" // our own fade; no Hyprland map animation
            WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            // Caelestia drawer pattern: a fixed full-screen surface, input-masked to the box. The box grows
            // when the confirm row appears; a surface sized to it would be resized on that click and show the old
            // buffer in the new geometry for a frame.
            anchors { top: true; bottom: true; left: true; right: true }
            mask: Region { item: box }

            HyprlandFocusGrab {
                windows: [win]
                active: root.open && !DisplayMode.confirming
                onCleared: DisplayMode.closePanel()
            }

            Item {
                id: content
                anchors.fill: parent
                focus: true
                opacity: root.open ? 1 : 0
                Behavior on opacity {
                    id: fade // its target decides the length: root.open may still read as before when the fade starts
                    Anim { type: Anim.FastEffects; baseDuration: fade.targetValue > 0 ? 140 : 110 } // a fade = effect token (Reduce motion keeps it)
                }
                transform: Scale {
                    origin.x: content.width / 2
                    origin.y: content.height / 2
                    xScale: 0.96 + 0.04 * content.opacity
                    yScale: 0.96 + 0.04 * content.opacity
                }

                Keys.onPressed: event => {
                    const k = event.key;
                    if (DisplayMode.confirming) {
                        if (k === Qt.Key_Escape) DisplayMode.revert();
                        else if (k === Qt.Key_Left || k === Qt.Key_Right) (keepButton.activeFocus ? revertButton : keepButton).forceActiveFocus(Qt.TabFocusReason);
                        else return;
                    } else if (k === Qt.Key_Escape) DisplayMode.closePanel();
                    else if (k === Qt.Key_Right || k === Qt.Key_Down || k === Qt.Key_Tab) root.step(1);
                    else if (k === Qt.Key_Left || k === Qt.Key_Up || k === Qt.Key_Backtab) root.step(-1);
                    else if (k === Qt.Key_Return || k === Qt.Key_Enter || k === Qt.Key_Space) root.apply();
                    else if (k >= Qt.Key_1 && k <= Qt.Key_4) { if (root.usable(k - Qt.Key_1)) { root.sel = k - Qt.Key_1; root.apply(); } }
                    else return;
                    event.accepted = true;
                }

                StyledRectangularShadow {
                    target: box
                }

                Rectangle {
                    id: box
                    x: Math.round((win.width - width) / 2)
                    y: Math.round((win.height - height) / 2)
                    readonly property real padding: Appearance.spacing.l
                    width: column.implicitWidth + padding * 2
                    height: column.implicitHeight + padding * 2
                    radius: Appearance.rounding.card
                    color: Appearance.colors.colLayer0
                    border.width: 1
                    border.color: Appearance.colors.colCardBorder

                    ColumnLayout {
                        id: column
                        x: box.padding
                        y: box.padding
                        spacing: Appearance.spacing.m

                        // the shared Settings header (22 px primary icon + large Medium title, plain close
                        // button on the right) instead of a smaller one-off row
                        SurfaceHeader {
                            Layout.fillWidth: true
                            Layout.topMargin: -Appearance.spacing.s
                            Layout.bottomMargin: -Appearance.spacing.s
                            leftPadding: Appearance.spacing.xxs
                            rightPadding: 0
                            icon: "screen_share"
                            title: DisplayMode.confirming ? Translation.tr("Keep these display settings?") : Translation.tr("Project")
                            StyledText {
                                visible: DisplayMode.confirming
                                text: Translation.tr("Reverting in %1 s").arg(DisplayMode.countdown)
                                font.pixelSize: Appearance.font.pixelSize.smallie
                                color: Appearance.colors.colSubtext
                            }
                            HeaderIconButton {
                                visible: !DisplayMode.confirming
                                icon: "close"
                                danger: true
                                tooltip: Translation.tr("Close")
                                onClicked: DisplayMode.closePanel()
                            }
                        }

                        DisplayModeTiles {
                            Layout.preferredWidth: 4 * 148 + 3 * 8 // 132 px tiles cut "Laptop screen only" / "Second screen only"
                            selectedIndex: root.sel
                            onHovered: i => { if (i >= 0) root.sel = i; }
                            onActivated: id => root.apply(id)
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: Appearance.spacing.s

                            // Display settings…
                            Rectangle {
                                visible: !DisplayMode.confirming
                                implicitWidth: linkRow.implicitWidth + 16
                                implicitHeight: 28
                                radius: Appearance.rounding.verysmall
                                Accessible.role: Accessible.Button
                                Accessible.name: Translation.tr("Display settings…")
                                Accessible.onPressAction: DisplayMode.openSettings()
                                color: linkMouse.containsMouse ? Appearance.colors.colLayer1Hover : "transparent"
                                RowLayout {
                                    id: linkRow
                                    anchors.centerIn: parent
                                    spacing: Appearance.spacing.s
                                    MaterialSymbol { text: "settings"; iconSize: 16; color: Appearance.colors.colSubtext }
                                    StyledText { text: Translation.tr("Display settings…"); font.pixelSize: Appearance.font.pixelSize.smallie; color: Appearance.colors.colOnLayer0 }
                                }
                                MouseArea {
                                    id: linkMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: DisplayMode.openSettings()
                                }
                            }
                            Item { Layout.fillWidth: true }
                            StyledText {
                                visible: !DisplayMode.confirming
                                text: Translation.tr("Super+P or arrows to move · Enter to apply · Esc to close")
                                font.pixelSize: Appearance.font.pixelSize.smaller
                                color: Appearance.colors.colSubtext
                            }

                            SettingsButton {
                                id: revertButton
                                visible: DisplayMode.confirming
                                question: true
                                label: Translation.tr("Revert")
                                onClicked: DisplayMode.revert()
                                onVisibleChanged: if (visible) revertButton.forceActiveFocus(Qt.TabFocusReason); else content.forceActiveFocus()
                            }
                            SettingsButton { id: keepButton; visible: DisplayMode.confirming; question: true; label: Translation.tr("Keep changes"); suggested: true; onClicked: DisplayMode.keep() }
                        }

                        Rectangle { // countdown: drains along the bottom while confirming
                            visible: DisplayMode.confirming
                            Layout.fillWidth: true
                            implicitHeight: 2
                            radius: 1
                            color: Qt.alpha(Appearance.colors.colOutlineVariant, 0.6)
                            Rectangle {
                                height: parent.height
                                radius: 1
                                width: parent.width * Math.max(0, DisplayMode.countdown - 1) / DisplayMode.confirmSeconds
                                color: Appearance.colors.colPrimary
                                Behavior on width { NumberAnimation { duration: 1000; easing.type: Easing.Linear } } // motion-lint: ignore (countdown bar: functional 1 s timing)
                            }
                        }
                    }
                }
            }
        }
    }
}
