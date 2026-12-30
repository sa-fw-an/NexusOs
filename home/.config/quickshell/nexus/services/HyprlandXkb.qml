pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.modules.common

/**
 * Exposes the active Hyprland Xkb keyboard layout name and code for indicators.
 */
Singleton {
    id: root
    // Read by other components
    property list<string> layoutCodes: []
    property var cachedLayoutCodes: ({})
    property string currentLayoutName: ""
    property string currentLayoutCode: ""
    // Used by this service only
    property var baseLayoutFilePath: "/usr/share/X11/xkb/rules/base.lst"

    // Update the layout code according to the layout name (Hyprland gives the name not the code)
    onCurrentLayoutNameChanged: root.updateLayoutCode()
    function updateLayoutCode() {
        if (cachedLayoutCodes.hasOwnProperty(currentLayoutName)) {
            root.currentLayoutCode = cachedLayoutCodes[currentLayoutName];
        } else {
            getLayoutProc.running = true;
        }
    }

    // Get the layout code from the base.lst file by grabbing the line with the current layout name
    Process {
        id: getLayoutProc
        command: ["cat", root.baseLayoutFilePath]

        stdout: StdioCollector {
            id: layoutCollector

            onStreamFinished: {
                const lines = layoutCollector.text.split("\n");
                const targetDescription = root.currentLayoutName;
                const foundLine = lines.find(line => {
                    // Skip comment lines and empty lines
                    if (!line.trim() || line.trim().startsWith('!'))
                        return false;

                    // Match layout: (whitespace + ) key + whitespace + description
                    const matchLayout = line.match(/^\s*(\S+)\s+(.+)$/);
                    if (matchLayout && matchLayout[2] === targetDescription) {
                        root.cachedLayoutCodes[matchLayout[2]] = matchLayout[1];
                        root.currentLayoutCode = matchLayout[1];
                        return true;
                    }

                    // Match variant: (whitespace + ) variant + whitespace + key + whitespace + description
                    const matchVariant = line.match(/^\s*(\S+)\s+(\S+)\s+(.+)$/);
                    if (matchVariant && matchVariant[3] === targetDescription) {
                        const complexLayout = matchVariant[2] + matchVariant[1];
                        root.cachedLayoutCodes[matchVariant[3]] = complexLayout;
                        root.currentLayoutCode = complexLayout;
                        return true;
                    }
                    
                    return false;
                });
                // a layout of one's own is not in the list: better its name than the code of the layout before
                if (!foundLine) root.currentLayoutCode = targetDescription.slice(0, 2).toLowerCase();
            }
        }
    }

    // Find out available layouts and current active layout: at the start, and whenever Hyprland names a layout. It does so
    // for every keyboard when the list changes (Settings applies a new one without a config reload), so once for all of them.
    Timer {
        id: fetchTimer
        interval: 150
        onTriggered: fetchLayoutsProc.running = true
    }
    property string mainKeyboard: ""
    Process {
        id: fetchLayoutsProc
        running: true
        property bool switched: false // Hyprland named a layout: the on-screen keyboard follows
        command: ["hyprctl", "-j", "devices"]

        stdout: StdioCollector {
            id: devicesCollector
            onStreamFinished: {
                // hyprctl can print an error instead of JSON (socket not ready, compositor
                // restarting), and a setup with no "main" keyboard (none plugged, a virtual one only) has no
                // match: keep the defaults instead of a TypeError on every reload
                let parsedOutput;
                try { parsedOutput = JSON.parse(devicesCollector.text); } catch (e) { return; }
                const kbs = parsedOutput?.keyboards ?? [];
                const hyprlandKeyboard = kbs.find(kb => kb.main === true) ?? kbs[0];
                if (!hyprlandKeyboard) return;
                root.mainKeyboard = hyprlandKeyboard.name ?? "";
                root.layoutCodes = `${hyprlandKeyboard.layout ?? ""}`.split(",").filter(c => c.length > 0);
                root.currentLayoutName = hyprlandKeyboard.active_keymap ?? "";
                if (fetchLayoutsProc.switched && root.layoutCodes.length > 1 && root.currentLayoutName !== "")
                    Config.options.osk.layout = root.currentLayoutName.split(" (")[0];
                fetchLayoutsProc.switched = false;
            }
        }
    }

    // Update the layout name when it changes
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "activelayout") {
                fetchLayoutsProc.switched = true;
                fetchTimer.restart();

                // If there's only one layout, the updated layout is always the same
                if (root.layoutCodes.length <= 1) return;

                // At once for the keyboard in use. Programs that type have one of their own with another layout: those wait for the answer
                if (root.mainKeyboard !== "" && event.data.startsWith(`${root.mainKeyboard},`))
                    root.currentLayoutName = event.data.slice(root.mainKeyboard.length + 1);
            }
        }
    }
}
