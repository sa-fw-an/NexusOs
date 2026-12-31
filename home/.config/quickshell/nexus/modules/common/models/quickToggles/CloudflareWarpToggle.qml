import QtQuick
import qs
import qs.services
import Quickshell
import Quickshell.Io

QuickToggleModel {
    id: root
    name: Translation.tr("Cloudflare WARP")

    toggled: false
    // unavailable (greyed, as the classic toggle hides itself) until `warp-cli status` answers; it used
    // to look usable without warp-cli installed and the click only flipped the switch
    available: false
    icon: "cloud_lock"
    
    mainAction: () => {
        if (!root.available) return;
        if (toggled) {
            root.toggled = false
            disconnectProc.running = true
        } else {
            root.toggled = true
            if (root.unregistered) registrationProc.running = true;
            else connectProc.running = true;
        }
    }
    property bool unregistered: false // the first click registers, then connects

    Connections { // it may have been changed elsewhere meanwhile
        target: GlobalStates
        function onSidebarRightOpenChanged() {
            if (GlobalStates.sidebarRightOpen && !connectProc.running && !disconnectProc.running && !registrationProc.running) fetchActiveState.running = true;
        }
    }

    Process {
        id: disconnectProc
        command: ["warp-cli", "disconnect"]
        onExited: (exitCode, exitStatus) => {
            if (exitCode === 0) return;
            root.toggled = true
            Quickshell.execDetached(["notify-send",
                Translation.tr("Cloudflare WARP"),
                Translation.tr("Still connected. Please inspect manually with the <tt>warp-cli</tt> command"),
                "-a", "Shell"
            ])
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
                connectProc.running = true
            } else {
                root.toggled = false
                Quickshell.execDetached(["notify-send", 
                    Translation.tr("Cloudflare WARP"), 
                    Translation.tr("Registration failed. Please inspect manually with the <tt>warp-cli</tt> command"),
                    "-a", "Shell"
                ])
            }
        }
    }

    Connections { // it may have been changed elsewhere meanwhile
        target: GlobalStates
        function onSidebarRightOpenChanged() { if (GlobalStates.sidebarRightOpen && !connectProc.running) fetchActiveState.running = true; }
    }
    Process {
        id: fetchActiveState
        running: true
        command: ["bash", "-c", "warp-cli status"]
        stdout: StdioCollector {
            id: warpStatusCollector
            onStreamFinished: {
                if (warpStatusCollector.text.length > 0) {
                    root.available = true
                }
                if (/registration missing|missing registration/i.test(warpStatusCollector.text)) {
                    root.unregistered = true
                } else if (warpStatusCollector.text.includes("Connected")) {
                    root.toggled = true
                } else if (warpStatusCollector.text.includes("Disconnected")) {
                    root.toggled = false
                }
            }
        }
    }
    tooltipText: Translation.tr("Cloudflare WARP (1.1.1.1)")
}
