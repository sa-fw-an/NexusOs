pragma Singleton
pragma ComponentBehavior: Bound

// From https://github.com/caelestia-dots/shell with modifications.
// License: GPLv3

import qs.modules.common
import qs.modules.common.functions
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import QtQuick
import qs.services.core

/**
 * For managing brightness of monitors. Supports both brightnessctl and ddcutil.
 */
Singleton {
    id: root
    signal brightnessChanged()

    property var ddcMonitors: []
    // One BrightnessMonitor per screen, kept while its screen exists (like Variants). Each has its own Process and
    // Timer, so they are reused when outputs come and go.
    readonly property var monitorCache: [] // [{ screen, mon }], changed in place only (no binding loop)
    readonly property list<BrightnessMonitor> monitors: Quickshell.screens.map(screen => root.monitorFor(screen))
    function monitorFor(screen) {
        const hit = root.monitorCache.find(e => e.screen === screen);
        if (hit) return hit.mon;
        const mon = monitorComp.createObject(root, { screen });
        root.monitorCache.push({ screen, mon });
        return mon;
    }

    function getMonitorForScreen(screen: ShellScreen): var {
        return monitors.find(m => m.screen === screen);
    }

    // a surface passes its own screen's monitor (caelestia Bar.qml / osd Wrapper.qml:
    // Brightness.getMonitorForScreen(screen)); keys and IPC keep using the focused screen
    function increaseBrightness(target) {
        const monitor = target ?? monitors.find(m => m.screen?.name === ActiveScreen.name);
        if (!monitor?.available)
            return;
        // if gamma is not yet 100, first increase gamma
        if (Hyprsunset.gamma !== 100) {
            Hyprsunset.setGamma(Hyprsunset.gamma + 5);
            return;
        }

        // the screen the user is on; a Remote Desktop screen (or an external one without DDC)
        // has no brightness control, so the keys do nothing there instead of changing the laptop backlight
        const before = monitor.brightness;
        monitor.setBrightness(before + 0.05);
        if (monitor.brightness === before) root.brightnessChanged(); // full already: the key still gets its answer
    }

    function decreaseBrightness(target) {
        const monitor = target ?? monitors.find(m => m.screen?.name === ActiveScreen.name);
        if (!monitor?.available)
            return;
        if (monitor.brightness > 0.051) // setBrightness stops at 5 %
            monitor.setBrightness(monitor.brightness - 0.05);
        // at the lowest brightness, decrease gamma
        else {
            Hyprsunset.setGamma(Hyprsunset.gamma - 5);
        }
    }

    reloadableId: "brightness"

    onMonitorsChanged: {
        for (let i = root.monitorCache.length - 1; i >= 0; i--) {
            const e = root.monitorCache[i];
            if (root.monitors.indexOf(e.mon) < 0) { root.monitorCache.splice(i, 1); e.mon.destroy(); }
        }
        root.detectDdc();
    }

    function detectDdc() {
        if (ddcProc.running) { ddcProc.again = true; return; } // displays changed meanwhile: start over when it is done
        ddcMonitors = [];
        ddcProc.running = true;
    }

    function initializeMonitor(i: int): void {
        if (i >= monitors.length)
            return;
        monitors[i].initialize();
    }

    function ddcDetectFinished(): void {
        initializeMonitor(0);
    }

    Process {
        id: ddcProc

        property bool again: false
        // through sh: a program that isn't installed never sends onExited, and the panel's brightness is read after it
        command: ["sh", "-c", "exec timeout -k 2 30 ddcutil detect --brief"]
        stdout: SplitParser {
            splitMarker: "\n\n"
            onRead: data => {
                if (data.startsWith("Display ")) {
                    const lines = data.split("\n").map(l => l.trim());
                    const name = lines.find(l => l.startsWith("DRM connector:"))?.split("-").slice(1).join('-');
                    const busNum = lines.find(l => l.startsWith("I2C bus:"))?.split("/dev/i2c-")[1];
                    if (name && busNum) root.ddcMonitors.push({ name, busNum }); // some drivers name no connector: no screen to match it with
                }
            }
        }
        onExited: {
            if (ddcProc.again) { ddcProc.again = false; Qt.callLater(root.detectDdc); }
            else root.ddcDetectFinished();
        }
    }

    component BrightnessMonitor: QtObject {
        id: monitor

        required property ShellScreen screen
        property bool isDdc
        // brightnessctl drives the laptop backlight, so only the built-in panel may use it;
        // Remote Desktop outputs and external displays without DDC have no brightness control
        readonly property bool internal: ActiveScreen.isInternal(monitor.screen?.name)
        readonly property bool available: (monitor.isDdc || monitor.internal) && !monitor.silent
        property bool silent: false // it was asked and gave no brightness: a panel without a backlight, a display that refuses
        property int tries: 0
        readonly property Timer againTimer: Timer { interval: 2000; onTriggered: monitor.initProc.running = true } // a display that wakes up answers late
        property string busNum
        property int rawMaxBrightness: 100
        property real brightness
        property real brightnessMultiplier: 1.0
        property real multipliedBrightness: Math.max(0, Math.min(1, brightness * (root.antiFlashbangPipeline ? brightnessMultiplier : 1)))
        property bool ready: false
        property bool animateChanges: !monitor.isDdc

        // The laptop panel: changed by another program too (its file in /sys tells), shown without the on-screen display.
        property string device: ""
        property bool fromOutside: false
        property double wroteAt: 0
        readonly property FileView watch: FileView {
            path: monitor.device ? `/sys/class/backlight/${monitor.device}/brightness` : ""
            watchChanges: true
            printErrors: false
            blockAllReads: true
            onFileChanged: outside.restart()
        }
        readonly property Timer outsideTimer: Timer {
            id: outside
            interval: 100
            onTriggered: {
                const left = monitor.wroteAt + 700 - Date.now();
                if (left > 0) { interval = left; restart(); return; } // our own change: look once it is done
                interval = 100;
                monitor.watch.reload();
                const raw = parseInt(monitor.watch.text());
                if (!monitor.ready || isNaN(raw) || root.antiFlashbangPipeline) return;
                const value = raw / monitor.rawMaxBrightness, percent = Math.floor(value * 100);
                if (Math.abs(percent - Math.floor(monitor.brightness * 100)) <= 1) return; // rounding
                monitor.lastWritten = percent;
                monitor.fromOutside = true;
                monitor.brightness = value;
                monitor.fromOutside = false;
            }
        }
        readonly property Process setProc: Process {} // one per screen: a second screen's change stopped the first one's
        readonly property Process panelProc: Process {} // one after the other: side by side an older value could arrive last

        onBrightnessChanged: {
            if (!monitor.ready || monitor.fromOutside) return;
            root.brightnessChanged();
        }

        Behavior on multipliedBrightness {
            // not while reading the initial value (a 0 -> current animation wrote low values)
            enabled: monitor.animateChanges && monitor.ready
            NumberAnimation {
                duration: Appearance.animation.motion.effect(Appearance.animation.motion.defaultEffects) // a fade
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.animationCurves.expressiveEffects
            }
        }
        // the hardware gets the TARGET value once per change, deduplicated by the rounded %
        // (caelestia services/Brightness.qml setBrightness). The 200 ms Behavior above only animates the shown value;
        // following it would run brightnessctl on every frame.
        readonly property real targetBrightness: Math.max(0, Math.min(1, brightness * (root.antiFlashbangPipeline ? brightnessMultiplier : 1))) // in the light theme nothing measures, so nothing may stay dimmed
        property int lastWritten: -1
        onTargetBrightnessChanged: setTimer.restart()

        function initialize() {
            monitor.ready = false;
            monitor.silent = false;
            monitor.tries = 0;
            const match = root.ddcMonitors.find(m => m.name === screen.name && !root.monitors.slice(0, root.monitors.indexOf(this)).some(mon => mon.busNum === m.busNum));
            isDdc = !!match;
            busNum = match?.busNum ?? "";
            if (!monitor.available) {
                root.initializeMonitor(root.monitors.indexOf(monitor) + 1);
                return;
            }
            initProc.command = isDdc ? ["timeout", "-k", "2", "15", "ddcutil", "-b", busNum, "getvcp", "10", "--brief"] : ["sh", "-c", `brightnessctl --class backlight -m | { IFS=, read -r d _ g _ m; echo "a b c $g $m $d"; }`];
            initProc.running = true;
        }

        readonly property Process initProc: Process {
            stdout: SplitParser {
                onRead: data => {
                    const [, , , current, max, device] = data.split(" ");
                    if (!(parseInt(current) >= 0 && parseInt(max) > 0)) return; // "VCP 10 ERR", no backlight
                    monitor.rawMaxBrightness = parseInt(max);
                    monitor.brightness = parseInt(current) / monitor.rawMaxBrightness;
                    monitor.lastWritten = monitor.isDdc ? parseInt(current) : Math.floor(monitor.brightness * 100);
                    monitor.device = monitor.isDdc ? "" : device ?? "";
                    monitor.ready = true;
                }
            }
            onExited: (exitCode, exitStatus) => {
                const first = monitor.tries === 0;
                monitor.silent = !monitor.ready;
                if (monitor.silent && monitor.isDdc && monitor.tries++ < 3) monitor.againTimer.restart();
                if (first) initializeMonitor(root.monitors.indexOf(monitor) + 1);
            }
        }

        // We need a delay for DDC monitors because they can be quite slow and might miss rapid changes
        property var setTimer: Timer {
            id: setTimer
            interval: monitor.isDdc ? 300 : 0
            onTriggered: {
                syncBrightness();
            }
        }

        function syncBrightness() {
            // a screen that was just connected starts at brightness 0 until its current value
            // is read; writing before that dropped the laptop backlight to 1/1500 on every display hotplug.
            if (!monitor.ready) return;
            const brightnessValue = Math.max(monitor.targetBrightness, 0);
            if (isDdc) {
                const rawValueRounded = Math.max(Math.floor(brightnessValue * monitor.rawMaxBrightness), 1);
                if (rawValueRounded === monitor.lastWritten) return;
                monitor.lastWritten = rawValueRounded;
                monitor.setProc.exec(["ddcutil", "-b", busNum, "setvcp", "10", rawValueRounded]);
            } else {
                const valuePercentNumber = Math.floor(brightnessValue * 100);
                if (valuePercentNumber === monitor.lastWritten) return;
                monitor.lastWritten = valuePercentNumber;
                monitor.wroteAt = Date.now();
                let valuePercent = `${valuePercentNumber}%`;
                if (valuePercentNumber == 0) valuePercent = "1"; // Prevent fully black
                monitor.panelProc.command = ["brightnessctl", "--class", "backlight", "s", valuePercent, "--quiet"];
                monitor.panelProc.running = true; // while it runs: once more afterwards, with the newest value
            }
        }

        function setBrightness(value: real): void {
            if (!monitor.available) return;
            value = Math.max(0.05, Math.min(1, value)); // never fully black
            monitor.brightness = value;
        }

        function setBrightnessMultiplier(value: real): void {
            monitor.brightnessMultiplier = value;
        }
    }

    Component {
        id: monitorComp

        BrightnessMonitor {}
    }

    // Anti-flashbang
    property int workspaceAnimationDelay: 500
    property int contentSwitchDelay: 30
    function brightnessMultiplierForLightness(x: real): real {
        // an exponential curve through values chosen by eye
        // 6.600135 + 216.360356 * e^(-0.0811129189x)
        // Division by 100 is to normalize to [0, 1]
        return (6.600135 + 216.360356 * Math.pow(Math.E, -0.0811129189 * x)) / 100.0;
    }
    // end-4/dots-hyprland#2828: the grim | magick pipeline below only exists while
    // light.antiFlashbang.enable is on (default off; the shader variant in HyprlandAntiFlashbangShader
    // is the supported one). Guarded at the trigger as well, and at most one capture per second.
    readonly property bool antiFlashbangPipeline: Config.options.light.antiFlashbang.enable && Appearance.m3colors.darkmode
    Variants {
        model: root.antiFlashbangPipeline ? Screens.screens : []
        Scope {
            id: screenScope
            required property var modelData
            property string screenName: modelData?.name ?? ""
            Connections {
                enabled: Config.options.light.antiFlashbang.enable && Appearance.m3colors.darkmode
                target: Hyprland
                function onRawEvent(event) {
                    if (["activewindowv2", "windowtitlev2"].includes(event.name)) {
                        screenshotTimer.interval = root.contentSwitchDelay;
                        screenshotTimer.restart();
                    } else if (["workspacev2"].includes(event.name)) {
                        screenshotTimer.interval = root.workspaceAnimationDelay;
                        screenshotTimer.restart();
                    }
                }
            }

            Timer {
                id: screenshotTimer
                interval: 700 // as long as the desktop change takes
                property double lastRun: 0
                onTriggered: {
                    if (!root.antiFlashbangPipeline || !HyprlandData.screensOn) return; // nothing to see, and titles go on changing all night
                    if (screenshotProc.running) { interval = 200; restart(); return; } // it looks at the window before this one
                    const since = Math.abs(Date.now() - lastRun); // the clock may have been set back
                    if (since < 1000) { interval = 1000 - since; restart(); return; }
                    lastRun = Date.now();
                    screenshotProc.running = true;
                }
            }

            Process {
                id: screenshotProc
                command: ["timeout", "-k", "1", "5", "bash", "-c", // a screen that goes off can leave grim waiting
                    `grim -o '${StringUtils.shellSingleQuoteEscape(screenScope.screenName)}' -`
                    + ` | magick png:- -colorspace Gray -format "%[fx:mean*100]" info:`
                ]
                stdout: StdioCollector {
                    id: lightnessCollector
                    onStreamFinished: {
                        const lightness = parseFloat(lightnessCollector.text)
                        if (isNaN(lightness)) return; // no picture (the screen went away): the brightness became "NaN%"
                        Brightness.getMonitorForScreen(screenScope.modelData)?.setBrightnessMultiplier(root.brightnessMultiplierForLightness(lightness))
                    }
                }
            }
        }
    }

    // External trigger points

    IpcHandler {
        target: "brightness"

        function increment() {
            onPressed: root.increaseBrightness()
        }

        function decrement() {
            onPressed: root.decreaseBrightness()
        }
    }

    GlobalShortcut {
        name: "brightnessIncrease"
        description: "Increase brightness"
        onPressed: root.increaseBrightness()
    }

    GlobalShortcut {
        name: "brightnessDecrease"
        description: "Decrease brightness"
        onPressed: root.decreaseBrightness()
    }
}
