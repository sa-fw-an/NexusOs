import qs
import qs.modules.common
import qs.modules.common.act
import qs.modules.common.widgets
import qs.services
import QtQuick
import Quickshell.Io
import Quickshell

QuickToggleButton {
    id: root
    toggled: false
    visible: false
    // registering makes an account and connects: only for a click, not for opening the sidebar
    property bool unregistered: false

    Connections { // it may have been changed elsewhere meanwhile
        target: GlobalStates
        function onSidebarRightOpenChanged() { if (GlobalStates.sidebarRightOpen && !connectProc.running) fetchActiveState.running = true; }
    }

    Process {
        id: disconnectProc
        command: ["warp-cli", "disconnect"]
        onExited: exitCode => {
            if (exitCode === 0) return;
            Act.say(Translation.tr("Cloudflare WARP"), Translation.tr("Couldn't disconnect"));
            fetchActiveState.running = true;
        }
    }
    contentItem: CustomIcon {
        id: distroIcon
        source: 'cloudflare-dns-symbolic'

        anchors.centerIn: parent
        width: 16
        height: 16
        colorize: true
        color: root.toggled ? Appearance.m3colors.m3onPrimary : Appearance.colors.colOnLayer1

        Behavior on color {
            animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
        }
    }

    onClicked: {
        if (toggled) {
            root.toggled = false
            disconnectProc.running = true
        } else if (unregistered) {
            registrationProc.running = true
        } else {
            root.toggled = true
            connectProc.running = true
        }
    }

    Process {
        id: connectProc
        command: ["warp-cli", "connect"]
        onExited: (exitCode, exitStatus) => {
            if (exitCode !== 0) {
                root.toggled = false
                Quickshell.execDetached(["notify-send", 
                    Translation.tr("Cloudflare WARP"), 
                    Translation.tr("Connection failed. Please inspect manually with the <tt>warp-cli</tt> command")
                    , "-a", "Shell"
                ])
            }
        }
    }

    Process {
        id: registrationProc
        command: ["warp-cli", "registration", "new"]
        onExited: (exitCode, exitStatus) => {
            console.log("Warp registration exited with code and status:", exitCode, exitStatus)
            if (exitCode === 0) {
                root.unregistered = false
                root.toggled = true
                connectProc.running = true
            } else {
                Quickshell.execDetached(["notify-send", 
                    Translation.tr("Cloudflare WARP"), 
                    Translation.tr("Registration failed. Please inspect manually with the <tt>warp-cli</tt> command"),
                    "-a", "Shell"
                ])
            }
        }
    }

    Process {
        id: fetchActiveState
        running: true
        command: ["bash", "-c", "warp-cli status"]
        stdout: StdioCollector {
            id: warpStatusCollector
            onStreamFinished: {
                if (warpStatusCollector.text.length > 0) {
                    root.visible = true
                }
                root.unregistered = /registration missing|missing registration/i.test(warpStatusCollector.text) // not "Unable" alone: it says that without a network too
                if (root.unregistered) {
                    root.toggled = false
                } else if (warpStatusCollector.text.includes("Connected")) {
                    root.toggled = true
                } else if (warpStatusCollector.text.includes("Disconnected")) {
                    root.toggled = false
                }
            }
        }
    }
    StyledToolTip {
        text: Translation.tr("Cloudflare WARP (1.1.1.1)")
    }
}
