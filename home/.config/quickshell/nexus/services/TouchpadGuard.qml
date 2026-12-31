pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common

/**
 * Settings > Mouse & touchpad, "Off while a mouse is connected": what libinput calls disabled-on-external-mouse and GNOME offers too;
 * Hyprland has no option for it. The kernel says when something is plugged in; nothing runs while the switch is off.
 */
Singleton {
    id: root
    property bool keeper: false // Settings can also run as a program of its own; only the shell switches
    readonly property bool wanted: root.keeper && Config.ready && Config.options.touchpad.offWithMouse
    property bool off: false // it is off because of us

    function load() { root.keeper = true; }
    onWantedChanged: root.wanted ? look.restart() : root.set(false)
    function set(off) {
        if (off === root.off) return;
        root.off = off;
        Quickshell.execDetached(["hyprctl", "eval", off ? root.offNow : root.onAgain]);
    }
    // one that was turned off with the key before stays off
    readonly property string offNow: "if NX_TOUCHPAD and NX_TOUCHPAD.set and NX_TOUCHPAD.on then NX_TOUCHPAD.guard = true NX_TOUCHPAD.set(false) end"
    readonly property string onAgain: "if NX_TOUCHPAD and NX_TOUCHPAD.set and NX_TOUCHPAD.guard then NX_TOUCHPAD.guard = nil NX_TOUCHPAD.set(true) end"

    Process {
        running: root.wanted
        command: ["udevadm", "monitor", "--udev", "--subsystem-match=input"]
        stdout: SplitParser { onRead: line => { if (line.startsWith("UDEV")) look.restart(); } }
    }
    Timer { id: look; interval: 400; onTriggered: finder.running = root.wanted } // one mouse is several devices
    Process { // a mouse by cable, receiver or Bluetooth; what is built in has another bus
        id: finder
        command: ["sh", "-c", "grep -lsxE 'E:ID_BUS=(usb|bluetooth)' /run/udev/data/c13:* | xargs -r grep -lsx 'E:ID_INPUT_MOUSE=1' | head -n 1"]
        stdout: StdioCollector { onStreamFinished: if (root.wanted) root.set(text.trim() !== "") }
    }
    // the shell was started again while the touchpad was off and the mouse has gone since
    Component.onCompleted: Quickshell.execDetached(["hyprctl", "eval", root.onAgain])
}
