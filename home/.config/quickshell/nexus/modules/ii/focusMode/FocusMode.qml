pragma ComponentBehavior: Bound
import qs.modules.common.motion
import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import qs
import qs.services
import qs.services.core
import qs.modules.common

/**
 * NexusOS Focus mode (SUPER+F12, `qs -c nexus ipc call focusMode toggle|on|off|state`).
 *   - a soft scrim dims every screen except the focused window: a hole, rounded like the windows,
 *     that morphs from window to window. The scrim takes no input at all (empty input region,
 *     no keyboard focus), so the focused window, and everything else, stays fully usable.
 *   - notifications go Do Not Disturb until it ends (the previous DND state is restored)
 *   - the pomodoro starts (TimerService; the island shows its ring), paused again on exit if
 *     Focus mode started it
 *   - GlobalStates.focusMode is the shared switch: desktop widgets fold into edge cookies and the
 *     island shows the pomodoro ring by reading it (their own code)
 * Motion (DESIGN.md "Motion spec"): scrim in 320 ms emphasizedDecel, out 220 ms emphasizedAccel,
 * hole morphs 260 ms emphasizedDecel. Nothing runs while it is off; while on, the focused window's
 * geometry follows Hyprland events + snapdrag drags, with a 2.5 s socket sample as fallback (no fork).
 */
Scope {
    id: root

    readonly property bool on: GlobalStates.focusMode && !GlobalStates.screenLocked
    readonly property real dim: Config.options.focusMode?.dim ?? 0.5

    // ---- side effects (DND, pomodoro) ----------------------------------------------------
    // Kept across shell reloads (GlobalStates.focusKept): a reload while Focus mode is on comes back
    // on, with DND re-applied and the pomodoro it started still owned by it.
    readonly property var saved: GlobalStates.focusKept
    readonly property bool startedPomodoro: saved.startedPomodoro
    Component.onCompleted: {
        if (saved.on && !GlobalStates.focusMode) {
            GlobalStates.focusMode = true; // restore; apply() skips the already-done side effects
        }
        root.endLeft();
    }
    // Focus mode does not come back after a restart of the shell: its pomodoro must not go on without it
    readonly property bool statesReady: Persistent.ready
    onStatesReadyChanged: root.endLeft()
    function endLeft() {
        if (!Persistent.ready || saved.on || !Persistent.states.timer.pomodoro.byFocus) return;
        Persistent.states.timer.pomodoro.byFocus = false;
        if (TimerService.pomodoroRunning) TimerService.togglePomodoro();
    }
    Connections {
        target: GlobalStates
        function onFocusModeChanged() { root.apply(GlobalStates.focusMode); }
    }
    function apply(enable) {
        if (enable) {
            if (saved.on) { // restored after a reload: only re-assert DND
                if (saved.setDnd) { Notifications.focusHold = true; Notifications.silent = true; }
                root.pollNow();
                return;
            }
            saved.on = true;
            saved.setDnd = false;
            if (Config.options.focusMode?.dnd ?? true) {
                // a timed Do Not Disturb is not "on" to restore: its own end time decides (dndUntil), like that of the quiet hours
                saved.savedSilent = Notifications.silent && Notifications.dndUntil === 0 && !Notifications.quietInWindow;
                saved.quietOff = Notifications.quietInWindow && !Notifications.silent;
                Notifications.focusHold = true;
                Notifications.silent = true;
                saved.setDnd = true;
            }
            saved.startedPomodoro = false;
            if ((Config.options.focusMode?.pomodoro ?? true) && !TimerService.pomodoroRunning) {
                TimerService.togglePomodoro();
                saved.startedPomodoro = true;
            }
            Persistent.states.timer.pomodoro.byFocus = saved.startedPomodoro;
            root.pollNow();
        } else {
            if (!saved.on) return;
            saved.on = false;
            // restore whenever Focus mode changed DND, whatever the option says now
            Notifications.focusHold = false;
            if (saved.setDnd) Notifications.silent = saved.savedSilent || Notifications.dndUntil > Date.now() || Notifications.quietInWindow && !saved.quietOff;
            saved.setDnd = false;
            if (saved.startedPomodoro && TimerService.pomodoroRunning) TimerService.togglePomodoro();
            saved.startedPomodoro = false;
            Persistent.states.timer.pomodoro.byFocus = false;
        }
    }

    // ---- focused window geometry -----------------------------------------------------------
    property var win: null // { x, y, w, h, bar, fullscreen } in global layout coordinates, or null
    // The title bar is drawn above the window's own area and belongs to it (as in regionSelector/RegionSelection.qml)
    property int barHeight: 0
    Process {
        running: root.on
        command: ["hyprctl", "getoption", "plugin:hyprbars:bar_height", "-j"]
        stdout: StdioCollector { onStreamFinished: { try { root.barHeight = JSON.parse(text).int ?? 0; } catch (e) { root.barHeight = 0; } } }
    }
    // tags set by ~/.config/hypr/custom/termbar.lua on windows without the title bar
    function hasBar(w) { return w.fullscreen !== 2 && !Array.from(w.tags ?? []).some(t => /^nx-(nobar|csd)\*?$/.test(t)); }
    Socket {
        id: poll
        property string buf: ""
        path: `${Quickshell.env("XDG_RUNTIME_DIR")}/hypr/${Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE")}/.socket.sock`
        parser: SplitParser {
            splitMarker: ""
            onRead: data => {
                poll.buf += data;
                if (/}\s*$/.test(poll.buf)) {
                    const text = poll.buf;
                    poll.buf = "";
                    poll.connected = false;
                    root.applyPoll(text);
                }
            }
        }
        onConnectedChanged: {
            if (connected) {
                buf = "";
                write("j/activewindow");
                flush();
            }
        }
    }
    function pollNow() { if (!poll.connected) poll.connected = true; }
    function applyPoll(text) {
        try {
            const w = JSON.parse(text);
            if (!w.address || !w.at || !w.size || w.hidden) { root.win = null; return; }
            const n = { x: w.at[0], y: w.at[1], w: w.size[0], h: w.size[1], bar: root.hasBar(w), fullscreen: (w.fullscreen ?? 0) > 0 };
            const o = root.win;
            if (!o || o.x !== n.x || o.y !== n.y || o.w !== n.w || o.h !== n.h || o.bar !== n.bar || o.fullscreen !== n.fullscreen) root.win = n;
        } catch (e) {
            root.win = null;
        }
    }
    // event-driven like the Dock (modules/ii/dock/Dock.qml snapdrag + 2.5 s fallback) instead of a
    // 250 ms socket poll: window events and the snapdrag plugin's begin/move/end (live mouse drags)
    // update the hole; a slow sample catches what sends no event (border resizes, keyboard moves).
    // Nothing runs while every screen is DPMS-off.
    property var drag: null // { cx, cy, x, y, w, h }
    Connections {
        target: Hyprland
        enabled: root.on
        function onRawEvent(ev) {
            if (ev.name !== "snapdrag") {
                if (["activewindowv2", "movewindowv2", "changefloatingmode", "fullscreen", "openwindow", "closewindow", "workspacev2", "focusedmonv2"].includes(ev.name)) root.pollNow();
                return;
            }
            const a = ev.data.split(",");
            if (a[0] === "begin" && a.length >= 8) {
                root.drag = { cx: +a[2], cy: +a[3], x: +a[4], y: +a[5], w: +a[6], h: +a[7] };
            } else if (a[0] === "move" && root.drag) {
                const d = root.drag;
                root.win = { x: d.x + (+a[1] - d.cx), y: d.y + (+a[2] - d.cy), w: d.w, h: d.h, bar: root.win?.bar ?? false, fullscreen: false };
            } else if (a[0] === "end") {
                root.drag = null;
                root.pollNow();
                settlePoll.restart(); // the snap overlay may place the window after the drop
            }
        }
    }
    Timer { id: settlePoll; interval: 450; onTriggered: root.pollNow() }
    Timer {
        running: root.on && root.drag === null && HyprlandData.screensOn
        interval: 2500
        repeat: true
        triggeredOnStart: true
        onTriggered: root.pollNow()
    }
    onOnChanged: if (!on) root.drag = null
    Connections { // focus changes / window events: update at once
        target: HyprlandData
        enabled: root.on
        function onWindowListChanged() { root.pollNow(); }
    }
    Connections {
        target: Hyprland
        enabled: root.on
        function onActiveToplevelChanged() { root.pollNow(); }
    }

    // ---- the scrim, one per output ---------------------------------------------------------
    Variants {
        model: Screens.screens // no FALLBACK/zero-size screens (quickshell#919)
        PanelWindow {
            id: scrimWindow
            required property var modelData
            screen: modelData
            // mapped only while on or fading out
            visible: root.on || scrim.opacity > 0
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.namespace: "nexus-focus"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            mask: Region {} // never takes a click, scroll or touch
            color: "transparent"

            // the hole, in this window's coordinates (collapsed when the window is elsewhere)
            readonly property bool here: {
                const w = root.win;
                if (!w) return false;
                const cx = w.x + w.w / 2, cy = w.y + w.h / 2;
                const s = scrimWindow.modelData;
                return cx >= s.x && cx < s.x + s.width && cy >= s.y && cy < s.y + s.height;
            }
            // with the window's line, which the compositor draws around it
            readonly property int line: Number(Appearance.style.get("hypr.border_size")) || 0
            readonly property real tx: here ? root.win.x - modelData.x - line : width / 2
            readonly property real bar: here && root.win.bar ? Math.max(0, Math.min(root.barHeight, root.win.y - modelData.y)) : 0
            readonly property real ty: here ? root.win.y - modelData.y - bar - line : height / 2
            readonly property real tw: here ? root.win.w + 2 * line : 0
            readonly property real th: here ? root.win.h + bar + 2 * line : 0
            readonly property real round: Appearance.rounding.windowRounding > 0 ? Appearance.rounding.windowRounding + line : 0
            property real hx: tx
            property real hy: ty
            property real hw: tw
            property real hh: th
            readonly property bool morph: scrim.opacity > 0.05
            Behavior on hx { enabled: scrimWindow.morph; Anim { easing.bezierCurve: Appearance.animationCurves.emphasizedDecel; type: Anim.Standard } }
            Behavior on hy { enabled: scrimWindow.morph; Anim { easing.bezierCurve: Appearance.animationCurves.emphasizedDecel; type: Anim.Standard } }
            Behavior on hw { enabled: scrimWindow.morph; Anim { easing.bezierCurve: Appearance.animationCurves.emphasizedDecel; type: Anim.Standard } }
            Behavior on hh { enabled: scrimWindow.morph; Anim { easing.bezierCurve: Appearance.animationCurves.emphasizedDecel; type: Anim.Standard } }

            Item {
                id: scrim
                anchors.fill: parent
                // a fullscreen window covers the screen anyway: nothing to dim
                opacity: root.on && !(scrimWindow.here && root.win?.fullscreen) ? 1 : 0
                visible: opacity > 0
                Behavior on opacity {
                    id: fade // its target decides the direction: root.on may still read as before when the fade starts
                    NumberAnimation {
                        duration: fade.targetValue > 0 ? 320 : 220
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: fade.targetValue > 0 ? Appearance.animationCurves.emphasizedDecel : Appearance.animationCurves.emphasizedAccel
                    }
                }
                Shape {
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        fillColor: Qt.alpha(Appearance.m3colors.m3scrim, root.dim)
                        strokeWidth: -1
                        fillRule: ShapePath.OddEvenFill
                        PathRectangle { x: 0; y: 0; width: scrim.width; height: scrim.height }
                        PathRectangle {
                            x: scrimWindow.hx; y: scrimWindow.hy
                            width: scrimWindow.hw; height: scrimWindow.hh
                            radius: Math.min(scrimWindow.round, scrimWindow.hw / 2, scrimWindow.hh / 2)
                        }
                    }
                }
            }
        }
    }

    IpcHandler {
        target: "focusMode"
        function toggle(): string { GlobalStates.focusMode = !GlobalStates.focusMode; return GlobalStates.focusMode ? "on" : "off"; }
        function on(): string { GlobalStates.focusMode = true; return "on"; }
        function off(): string { GlobalStates.focusMode = false; return "off"; }
        // start / pause the pomodoro itself (the island and Dashboard may use this too)
        function pomodoro(on: bool): string {
            if (on !== TimerService.pomodoroRunning) TimerService.togglePomodoro();
            return TimerService.pomodoroRunning ? "running" : "paused";
        }
        function state(): string {
            return JSON.stringify({ on: GlobalStates.focusMode, dnd: Notifications.silent, pomodoro: TimerService.pomodoroRunning,
                startedPomodoro: root.startedPomodoro, window: root.win });
        }
    }
    GlobalShortcut {
        name: "focusModeToggle"
        description: "Focus mode: dim everything but the focused window, Do Not Disturb, pomodoro"
        onPressed: GlobalStates.focusMode = !GlobalStates.focusMode
    }
    // a lock ends nothing, but the scrim hides under the lock (root.on) and returns after unlock
}
