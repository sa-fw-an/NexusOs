pragma ComponentBehavior: Bound
import qs
import qs.services
import qs.modules.common
import qs.modules.common.motion
import qs.modules.common.panelmotion
import qs.modules.common.widgets
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland

/**
 * The label under a button of a window's title bar: what it does and its shortcut. The hyprbars plugin says which button the
 * pointer is on ("nexusbarhover", src/nexus-hyprplugins/hyprbars), only when that changes; its window exists while a label is shown.
 */
Scope {
    id: root
    property var tip: null // { address, button, x, y, height }: the button under the pointer
    property bool shown: false
    property bool loaded: false
    property ShellScreen screen: null

    function hover(data: string) {
        const a = data.split(",");
        if (!a[1]) {
            if (a[0] === root.tip?.address) root.leave();
            return;
        }
        if (GlobalStates.screenLocked) return;
        const next = { address: a[0], button: a[1] === "maximize" && a[5] === "1" ? "restore" : a[1], x: +a[2], y: +a[3], height: +a[4] };
        const on = root.screenAt(next.x, next.y - next.height / 2);
        if (!on) { root.leave(); return; }
        const same = root.loaded && on === root.screen;
        if (root.loaded && !same) root.drop();
        root.tip = next;
        root.screen = on;
        if (same) root.shown = true;
        else rest.restart();
    }
    function leave() {
        rest.stop();
        root.tip = null;
        root.shown = false; // fades out
    }
    function drop() { // at once
        root.leave();
        root.loaded = false;
    }
    function screenAt(x: real, y: real): var {
        return Quickshell.screens.find(s => x >= s.x && x < s.x + s.width && y >= s.y && y < s.y + s.height) ?? null;
    }

    Connections {
        target: Hyprland
        function onRawEvent(ev) {
            if (ev.name === "nexusbarhover") root.hover(ev.data);
            else if (root.tip && ["workspacev2", "activespecialv2", "fullscreen", "monitorremovedv2"].includes(ev.name)) root.drop();
        }
    }
    Connections {
        target: GlobalStates
        function onScreenLockedChanged() { if (GlobalStates.screenLocked) root.drop(); }
    }
    Connections {
        target: Quickshell
        enabled: root.loaded
        function onScreensChanged() { if (!Quickshell.screens.includes(root.screen)) root.drop(); }
    }

    Timer {
        id: rest
        interval: 500
        onTriggered: WindowKeys.refresh() // the shortcuts of now
    }
    Connections {
        target: WindowKeys
        enabled: root.tip !== null && !root.shown && !rest.running
        function onAnswered() { root.shown = root.loaded = true; }
    }

    LazyLoader {
        active: root.loaded

        component: PanelWindow { // a strip across the screen, so that going from button to button moves only the label
            id: win
            readonly property var tip: root.tip ?? last
            property var last: null
            readonly property bool above: win.tip ? win.tip.y - root.screen.y + win.implicitHeight > root.screen.height : false
            screen: root.screen
            anchors { top: true; left: true; right: true }
            margins.top: win.tip ? win.tip.y - root.screen.y - (win.above ? win.tip.height + win.implicitHeight : 0) : 0
            implicitHeight: label.implicitHeight + 8
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.namespace: "quickshell:popup"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            mask: Region {}

            // what it says while it fades out
            Component.onCompleted: win.last = root.tip
            Connections {
                target: root
                function onTipChanged() { if (root.tip) win.last = root.tip; }
            }
            PanelMotion {
                id: motion
                wanted: root.shown
                enterMs: 140
                exitMs: 90
                onClosed: root.loaded = false
            }

            StyledToolTipContent {
                id: label
                text: win.tip ? WindowKeys.name(win.tip.button) : ""
                keys: win.tip ? WindowKeys.keys(win.tip.button, win.tip.address, win.tip.height) : ""
                shown: true
                x: win.tip ? Math.round(Math.max(8, Math.min(win.width - width - 8, win.tip.x - root.screen.x - width / 2))) : 0
                y: win.above ? 4 : 2
                width: implicitWidth
                height: implicitHeight
                opacity: motion.fade
                transform: Translate { y: 4 * motion.shift }
                Behavior on x {
                    enabled: root.shown && motion.fade > 0.5
                    Anim { type: Anim.StandardSmall; baseDuration: 140 }
                }
            }
        }
    }
}
