pragma ComponentBehavior: Bound
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.widgets.surface
import qs.modules.common.widgets.states
import qs.modules.common.motion
import qs.modules.ii.captureBar.flow
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.modules.common.store

/**
 * NexusOS capture toolbar, macOS Screenshot (Cmd+Shift+5) behaviour on SUPER+SHIFT+5:
 * a flat toolbar at the bottom centre: Close | Entire screen · Window · Selection | Record screen · Record selection |
 * Options | Capture. Pick a mode (click, arrows or 1–5), then Capture / Enter (double-click a mode = go). Options:
 * save to Pictures/Screenshots or the clipboard only, a 5 / 10 s timer, sound for recordings; remembered in
 * ~/.config/nexusos/capture.json, like macOS remembers the last mode. While wf-recorder runs, the main button is
 * "Stop recording" with the elapsed time (Caelestia services/Recorder.qml: a `pidof` check decides running state,
 * so recordings started by SUPER+SHIFT+R are seen too).
 * Look and window: DisplayModePanel (fixed full-screen overlay surface input-masked to the box, focus grab,
 * Esc / click outside closes). Backend: capture.sh (grim / slurp / wl-copy) and scripts/videos/record.sh.
 * The Selection modes open the area selector (regionSelector), the same one as Shift+Print; the timer is
 * flow/CaptureFlow (visible countdown with Cancel; the toolbar shortcut cancels it too).
 */
Scope {
    id: root
    property bool open: false
    property string openedOn: ""
    property bool optionsOpen: false
    property int sel: opts.mode
    property bool recording: false
    property real recStart: 0
    property int recSecs: 0
    readonly property var targetScreen: Quickshell.screens.find(s => s.name === root.openedOn) ?? ActiveScreen.screen

    readonly property var modes: [
        { id: "screen", icon: "fullscreen", name: Translation.tr("Capture entire screen"), record: false },
        { id: "window", icon: "select_window", name: Translation.tr("Capture selected window"), record: false },
        { id: "selection", icon: "screenshot_region", name: Translation.tr("Capture selected portion"), record: false },
        { id: "screen", icon: "screen_record", name: Translation.tr("Record entire screen"), record: true },
        { id: "selection", icon: "crop_free", name: Translation.tr("Record selected portion"), record: true }
    ]
    readonly property bool selIsRecord: root.modes[root.sel]?.record ?? false

    SafeStore { // the options, remembered between uses (not in Config.qml: this panel owns them)
        label: "capture options"
        path: `${Quickshell.env("HOME")}/.config/nexusos/capture.json`
        JsonAdapter {
            id: opts
            property int mode: 2            // last mode: Selection, like macOS's default
            property string saveTo: "folder" // "folder" (Pictures/Screenshots, also copied) | "clipboard"
            property int timer: 0           // seconds
            property bool sound: false      // recordings: system sound
            property bool voice: false      // recordings: the microphone
        }
    }

    function show() {
        if (GlobalStates.screenLocked) return;
        root.openedOn = ActiveScreen.name;
        root.optionsOpen = false;
        root.sel = opts.mode;
        recCheck.running = true;
        root.open = true;
    }
    function hide() { root.open = false; root.optionsOpen = false; }
    function toggle() { CaptureFlow.counting ? CaptureFlow.cancel() : root.open ? root.hide() : root.show(); }
    function choose(i) { if (root.recording) return; root.sel = i; opts.mode = i; }

    function go(timer = opts.timer, saveTo = opts.saveTo) {
        if (root.recording) { root.stopRecording(); return; }
        const m = root.modes[root.sel];
        if (!m) return;
        const script = Quickshell.shellPath("modules/ii/captureBar/capture.sh");
        const scr = root.targetScreen?.name ?? ActiveScreen.name;
        root.hide();
        if (m.id === "selection") {
            areaSoon.record = m.record;
            areaSoon.timer = timer;
            areaSoon.saveTo = saveTo;
            areaSoon.restart();
        } else if (m.id === "window") {
            pick.scr = scr;
            pick.timer = timer;
            pick.saveTo = saveTo;
            pick.running = true; // which window first, then the timer (macOS)
        } else if (m.record) {
            CaptureFlow.start(timer, scr, ["bash", script, "record", m.id, opts.sound ? "1" : "0", scr, opts.voice ? "1" : "0"]);
            root.followRecording();
        } else {
            CaptureFlow.start(timer, scr, ["bash", script, "shot", m.id, saveTo, scr]);
        }
    }
    Timer { // the selector freezes the screen as it opens: let the toolbar fade out first
        id: areaSoon
        property bool record: false
        property int timer: 0
        property string saveTo: ""
        interval: 350
        onTriggered: CaptureFlow.areaRequested(areaSoon.record, opts.sound, areaSoon.saveTo, areaSoon.timer, opts.voice)
    }
    Process {
        id: pick
        property string scr: ""
        property int timer: 0
        property string saveTo: ""
        command: ["bash", Quickshell.shellPath("modules/ii/captureBar/capture.sh"), "pick"]
        stdout: StdioCollector {
            onStreamFinished: {
                const address = text.trim();
                if (address.length > 0) // empty = Esc
                    CaptureFlow.start(pick.timer, pick.scr, ["env", "CAPTURE_NOWAIT=1", "bash",
                        Quickshell.shellPath("modules/ii/captureBar/capture.sh"), "shot", "window", pick.saveTo, pick.scr, address]);
            }
        }
    }
    CaptureCountdown {}
    function stopRecording() {
        root.hide();
        Quickshell.execDetached(["bash", Directories.recordScriptPath, "--stop"]);
        root.recording = false;
        root.followRecording();
    }
    function count() { root.recSecs = root.recStart > 0 ? Math.max(0, Math.floor((Date.now() - root.recStart) / 1000)) : 0; }
    property var afterCheck: null // nobody looks at the recorder while the toolbar is closed
    function followRecording() { recPoll.ticks = 0; recPoll.start(); }

    // Caelestia Recorder.qml pattern: `pidof` decides; polled only while the toolbar shows or right after a start/stop
    Process {
        id: recCheck
        // record.sh leaves the start time (s) in its state file
        command: ["bash", "-c", 'pidof wf-recorder >/dev/null || exit 0; s=$(cut -f1 "$XDG_RUNTIME_DIR/nexus-recording" 2>/dev/null); echo "${s:-unknown}"']
        stdout: StdioCollector {
            onStreamFinished: {
                // unknown: there is no state file, so count from when it was first seen
                root.recStart = text.trim() === "unknown" ? (root.recording ? root.recStart : Date.now()) : (parseInt(text) || 0) * 1000;
                root.recording = root.recStart > 0;
                root.count();
                const next = root.afterCheck;
                root.afterCheck = null;
                if (next) next();
            }
        }
    }
    Timer {
        id: recPoll
        interval: 1000
        repeat: true
        property int ticks: 0
        onRunningChanged: ticks = 0
        onTriggered: {
            recCheck.running = true;
            root.count();
            ticks++;
            if (!root.open && ticks > 15) stop(); // after a start / stop: follow it for 15 s, then go quiet
        }
    }

    IpcHandler {
        target: "capture"
        function toggle(): void { root.toggle(); }
        function open(): void { root.show(); }
        function close(): void { root.hide(); }
        function cancel(): void { CaptureFlow.cancel(); }
        // mode index 0-4, seconds to wait, "folder" | "clipboard": the toolbar's Capture button for scripts
        function start(mode: int, timer: int, saveTo: string): void {
            if (GlobalStates.screenLocked || !root.modes[mode]) return;
            root.openedOn = ActiveScreen.name;
            root.sel = mode;
            root.afterCheck = () => root.go(timer, saveTo);
            recCheck.running = true;
        }
        // what a capture would do, without capturing (test hook): mode index 0-4
        function plan(mode: int): string {
            const m = root.modes[mode];
            if (!m) return "no such mode";
            return `${m.record ? "record" : "shot"} ${m.id} saveTo=${opts.saveTo} timer=${opts.timer} sound=${opts.sound} voice=${opts.voice} screen=${root.targetScreen?.name ?? ""} recording=${root.recording}`;
        }
        function status(): string {
            return JSON.stringify({ open: root.open, mode: root.sel, options: root.optionsOpen, recording: root.recording, saveTo: opts.saveTo, timer: opts.timer, sound: opts.sound, voice: opts.voice, countdown: CaptureFlow.left });
        }
    }
    GlobalShortcut {
        name: "captureToolbar"
        description: "Screenshot and recording toolbar (macOS Cmd+Shift+5)"
        onPressed: root.toggle()
    }
    Connections {
        target: GlobalStates
        function onScreenLockedChanged() {
            if (!GlobalStates.screenLocked) return;
            root.hide();
            CaptureFlow.cancel();
            if (pick.running) Quickshell.execDetached(["pkill", "-x", "slurp"]); // it would wait for a click after the unlock
        }
    }
    Timer { id: fadeOut; interval: Appearance.animation.motion.effect(110) + 30 }
    onOpenChanged: root.open ? recPoll.start() : fadeOut.restart()

    // one toolbar button: a 44 px flat square, selected = secondary container (SettingsSegmented look)
    component ToolButton: Rectangle {
        id: tb
        property string icon: ""
        property string name: ""
        property bool selected: false
        property bool recordDot: false
        signal activated()
        signal doubleActivated()
        implicitWidth: 44
        implicitHeight: 44
        radius: Appearance.rounding.verysmall
        color: tb.selected ? Appearance.colors.colSelected : "transparent"
        Behavior on color { CAnim { baseDuration: Appearance.animation.motion.fastEffects } }
        Accessible.role: Accessible.Button
        Accessible.name: tb.name
        Accessible.onPressAction: tb.activated()
        HoverLayer {
            hovered: tbMouse.containsMouse && !tb.selected
            pressed: tbMouse.pressed
        }
        MaterialSymbol {
            anchors.centerIn: parent
            text: tb.icon
            iconSize: 22
            fill: tb.selected ? 1 : 0
            color: tb.selected ? Appearance.colors.colOnSelected : Appearance.colors.colOnLayer0
        }
        Rectangle { // recording modes: a small red dot, like macOS's record buttons
            visible: tb.recordDot
            width: 8; height: 8; radius: 4
            anchors { right: parent.right; bottom: parent.bottom; margins: 7 }
            color: Appearance.m3colors.m3error
        }
        MouseArea {
            id: tbMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: tb.activated()
            onDoubleClicked: tb.doubleActivated()
        }
        PopupToolTip {
            extraVisibleCondition: tbMouse.containsMouse
            text: tb.name
        }
    }
    component Sep: Rectangle {
        implicitWidth: 1
        implicitHeight: 28
        color: Qt.alpha(Appearance.colors.colOutlineVariant, 0.8)
    }

    LazyLoader {
        active: (root.open || fadeOut.running) && root.targetScreen !== null
        component: PanelWindow {
            id: win
            screen: root.targetScreen
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "noanim" // own fade, no Hyprland map animation
            WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
            anchors { top: true; bottom: true; left: true; right: true }
            mask: Region { item: stack }

            // a focus grab activated before the surface is mapped is cleared by Hyprland at once (onCleared ->
            // hide, so the bar never showed): arm it a moment after the window exists (quickshell focus-grab pattern)
            property bool grabArmed: false
            Timer { interval: 120; running: true; onTriggered: win.grabArmed = true }
            HyprlandFocusGrab {
                windows: [win]
                active: root.open && win.grabArmed
                onCleared: root.hide()
            }

            Item {
                id: content
                anchors.fill: parent
                focus: true
                opacity: root.open ? 1 : 0
                Behavior on opacity { id: fade; Anim { type: Anim.FastEffects; baseDuration: fade.targetValue > 0 ? 140 : 110 } }

                Connections { // a hidden option kept the keys
                    target: root
                    function onOptionsOpenChanged() { if (!root.optionsOpen) content.forceActiveFocus(); }
                }
                Keys.onPressed: event => {
                    const k = event.key;
                    if (k === Qt.Key_Escape) { if (root.optionsOpen) root.optionsOpen = false; else root.hide(); }
                    else if (k === Qt.Key_Right || k === Qt.Key_Down) root.choose((root.sel + 1) % root.modes.length);
                    else if (k === Qt.Key_Left || k === Qt.Key_Up) root.choose((root.sel + root.modes.length - 1) % root.modes.length);
                    else if (k === Qt.Key_Return || k === Qt.Key_Enter || k === Qt.Key_Space) root.go();
                    else if (k >= Qt.Key_1 && k <= Qt.Key_5) root.choose(k - Qt.Key_1);
                    else if (k === Qt.Key_O) root.optionsOpen = !root.optionsOpen;
                    else return;
                    event.accepted = true;
                }

                ColumnLayout { // options card above the toolbar, toolbar at the bottom centre (above the dock)
                    id: stack
                    x: Math.round((win.width - width) / 2)
                    readonly property bool overBar: Config.options.bar.bottom && !Config.options.bar.vertical && !Config.options.bar.autoHide.enable
                    y: win.height - height - 104 - (overBar ? Appearance.sizes.barHeight : 0)
                    spacing: Appearance.spacing.s

                    Rectangle {
                        id: optsCard
                        visible: root.optionsOpen
                        Layout.alignment: Qt.AlignRight
                        implicitWidth: optsCol.implicitWidth + 32
                        implicitHeight: optsCol.implicitHeight + 24
                        radius: Appearance.rounding.card
                        color: Appearance.colors.colLayer0
                        border.width: 1
                        border.color: Appearance.colors.colCardBorder
                        GridLayout {
                            id: optsCol
                            x: 16; y: 12
                            columns: 2
                            rowSpacing: Appearance.spacing.s
                            columnSpacing: Appearance.spacing.l
                            StyledText { text: Translation.tr("Save to"); color: Appearance.colors.colOnLayer0; font.pixelSize: Appearance.font.pixelSize.smallie }
                            SettingsSegmented {
                                Layout.alignment: Qt.AlignRight
                                Accessible.name: Translation.tr("Save to")
                                options: [{ label: Translation.tr("Screenshots folder"), value: "folder" }, { label: Translation.tr("Clipboard only"), value: "clipboard" }]
                                currentValue: opts.saveTo
                                onSelected: v => opts.saveTo = v
                            }
                            StyledText { text: Translation.tr("Timer"); color: Appearance.colors.colOnLayer0; font.pixelSize: Appearance.font.pixelSize.smallie }
                            SettingsSegmented {
                                Layout.alignment: Qt.AlignRight
                                Accessible.name: Translation.tr("Timer")
                                options: [{ label: Translation.tr("None"), value: 0 }, { label: Translation.tr("5 seconds"), value: 5 }, { label: Translation.tr("10 seconds"), value: 10 }]
                                currentValue: opts.timer
                                onSelected: v => opts.timer = v
                            }
                            StyledText { text: Translation.tr("Record sound"); color: Appearance.colors.colOnLayer0; font.pixelSize: Appearance.font.pixelSize.smallie }
                            SettingsSegmented {
                                Layout.alignment: Qt.AlignRight
                                Accessible.name: Translation.tr("Record sound")
                                options: [{ label: Translation.tr("Off"), value: false }, { label: Translation.tr("System sound"), value: true }]
                                currentValue: opts.sound
                                onSelected: v => opts.sound = v
                            }
                            StyledText { text: Translation.tr("Record voice"); color: Appearance.colors.colOnLayer0; font.pixelSize: Appearance.font.pixelSize.smallie }
                            SettingsSegmented {
                                Layout.alignment: Qt.AlignRight
                                Accessible.name: Translation.tr("Record voice")
                                options: [{ label: Translation.tr("Off"), value: false }, { label: Translation.tr("Microphone"), value: true }]
                                currentValue: opts.voice
                                onSelected: v => opts.voice = v
                            }
                        }
                    }

                    Rectangle {
                        id: box
                        Layout.alignment: Qt.AlignHCenter
                        implicitWidth: bar.implicitWidth + 16
                        implicitHeight: bar.implicitHeight + 16
                        radius: Appearance.rounding.card
                        color: Appearance.colors.colLayer0
                        border.width: 1
                        border.color: Appearance.colors.colCardBorder
                        StyledRectangularShadow { target: box; z: -1 }

                        RowLayout {
                            id: bar
                            x: 8; y: 8
                            spacing: Appearance.spacing.xs

                            ToolButton {
                                icon: "close"
                                name: Translation.tr("Close")
                                onActivated: root.hide()
                            }
                            Sep {}
                            Repeater {
                                model: root.modes
                                delegate: RowLayout {
                                    id: slot
                                    required property var modelData
                                    required property int index
                                    spacing: Appearance.spacing.xs
                                    Sep { visible: slot.index === 3 }
                                    ToolButton {
                                        icon: slot.modelData.icon
                                        name: slot.modelData.name
                                        recordDot: slot.modelData.record
                                        selected: root.sel === slot.index && !root.recording
                                        enabled: !root.recording
                                        opacity: root.recording ? 0.4 : 1
                                        onActivated: root.choose(slot.index)
                                        onDoubleActivated: { root.choose(slot.index); root.go(); }
                                    }
                                }
                            }
                            Sep {}
                            Rectangle { // Options ▾
                                id: optBtn
                                implicitWidth: optRow.implicitWidth + 20
                                implicitHeight: 44
                                radius: Appearance.rounding.verysmall
                                color: root.optionsOpen ? Appearance.colors.colSecondaryContainer : "transparent"
                                Accessible.role: Accessible.Button
                                Accessible.name: Translation.tr("Options")
                                Accessible.onPressAction: root.optionsOpen = !root.optionsOpen
                                HoverLayer { hovered: optMouse.containsMouse && !root.optionsOpen; pressed: optMouse.pressed }
                                RowLayout {
                                    id: optRow
                                    anchors.centerIn: parent
                                    spacing: 2
                                    StyledText {
                                        text: Translation.tr("Options")
                                        font.pixelSize: Appearance.font.pixelSize.smallie
                                        color: root.optionsOpen ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer0
                                    }
                                    MaterialSymbol {
                                        text: root.optionsOpen ? "expand_less" : "expand_more"
                                        iconSize: 18
                                        color: root.optionsOpen ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer0
                                    }
                                }
                                MouseArea {
                                    id: optMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.optionsOpen = !root.optionsOpen
                                }
                            }
                            Rectangle { // the action: Capture / Record / Stop recording 0:12
                                id: goBtn
                                implicitWidth: Math.max(112, goText.implicitWidth + 32)
                                implicitHeight: 44
                                radius: Appearance.rounding.verysmall
                                readonly property bool held: goMouse.pressed && goMouse.containsMouse
                                color: root.recording ? (goBtn.held ? Appearance.colors.colErrorActive : goMouse.containsMouse ? Appearance.colors.colErrorHover : Appearance.colors.colError)
                                    : goBtn.held ? Appearance.colors.colPrimaryActive : goMouse.containsMouse ? Appearance.colors.colPrimaryHover : Appearance.colors.colPrimary
                                Behavior on color { CAnim { baseDuration: Appearance.animation.motion.fastEffects } }
                                Accessible.role: Accessible.Button
                                Accessible.name: goText.text
                                Accessible.onPressAction: root.go()
                                StyledText {
                                    id: goText
                                    anchors.centerIn: parent
                                    text: root.recording
                                        ? (root.recStart > 0 ? Translation.tr("Stop recording · %1").arg(`${Math.floor(root.recSecs / 60)}:${String(root.recSecs % 60).padStart(2, "0")}`) : Translation.tr("Stop recording"))
                                        : root.selIsRecord ? Translation.tr("Record") : Translation.tr("Capture")
                                    font.pixelSize: Appearance.font.pixelSize.smallie
                                    font.weight: Font.Medium
                                    color: root.recording ? Appearance.m3colors.m3onError : Appearance.colors.colOnPrimary
                                }
                                MouseArea {
                                    id: goMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.go()
                                }
                            }
                        }
                    }
                    Rectangle { // keyboard hint: a box of its own, it lies on whatever the screen shows (as in RegionSelection.qml)
                        Layout.alignment: Qt.AlignHCenter
                        implicitWidth: keysHint.implicitWidth + 28
                        implicitHeight: Appearance.sizes.fieldHeight
                        radius: Appearance.rounding.verysmall
                        color: Qt.alpha(Appearance.m3colors.m3surfaceContainerHigh, 1) // solid in Glass too
                        StyledText {
                            id: keysHint
                            anchors.centerIn: parent
                            text: Translation.tr("Arrows or 1–5 pick · Enter captures · O options · Esc closes")
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: Appearance.m3colors.m3onSurface
                        }
                    }
                }
            }
        }
    }
}
