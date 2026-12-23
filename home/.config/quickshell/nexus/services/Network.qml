pragma Singleton
pragma ComponentBehavior: Bound

// Took many bits from https://github.com/caelestia-dots/shell (GPLv3)

import Quickshell
import Quickshell.Io
import Quickshell.Networking
import QtQuick
import qs.services.network

/**
 * Network service with nmcli.
 */
Singleton {
    id: root

    property bool wifi: true
    property bool ethernet: false

    property bool wifiEnabled: false
    property bool wifiScanning: false
    property bool wifiConnecting: connectProc.running
    property WifiAccessPoint wifiConnectTarget
    readonly property list<WifiAccessPoint> wifiNetworks: []
    readonly property WifiAccessPoint active: wifiNetworks.find(n => n.active) ?? null
    readonly property list<var> friendlyWifiNetworks: [...wifiNetworks].sort((a, b) => {
        if (a.active && !b.active)
            return -1;
        if (!a.active && b.active)
            return 1;
        return b.strength - a.strength;
    })
    property string wifiStatus: "disconnected"

    property string networkName: ""
    property int networkStrength
    property string materialSymbol: root.ethernet
        ? "lan"
        : (root.wifiEnabled && root.wifiStatus === "connected")
            ? (
                (root.active?.strength ?? 0) > 83 ? "signal_wifi_4_bar" :
                (root.active?.strength ?? 0) > 67 ? "network_wifi" :
                (root.active?.strength ?? 0) > 50 ? "network_wifi_3_bar" :
                (root.active?.strength ?? 0) > 33 ? "network_wifi_2_bar" :
                (root.active?.strength ?? 0) > 17 ? "network_wifi_1_bar" :
                "signal_wifi_0_bar"
            )
            : (root.wifiStatus === "connecting")
                ? "signal_wifi_statusbar_not_connected"
                : (root.wifiStatus === "disconnected")
                    ? "wifi_find"
                    : (root.wifiStatus === "disabled")
                        ? "signal_wifi_off"
                        : "signal_wifi_bad"

    // Control
    // This laptop is used over SSH and Remote Desktop: turning Wi-Fi off cuts them, and nobody far away can turn it on
    // again. So "off" needs a second, deliberate step, whoever asks. Not when a cable carries the connection or
    // when there is no connection to lose.
    readonly property bool remoteAtRisk: !root.ethernet && (root.active !== null || root.networkName !== ""
        || (root.wifiStatus !== "disconnected" && root.wifiStatus !== "disabled"))
    readonly property string dropText: Translation.tr("SSH and Remote Desktop will drop, and only someone at this laptop can bring them back.")
    property bool offAsked: false // waiting for the second step
    property double offAskedAt: 0
    Timer { id: offTimer; interval: 6000; onTriggered: root.offAsked = false }
    // false = nothing happened yet: ask, then call it again (or with confirmed = true)
    function enableWifi(enabled = true, confirmed = false): bool {
        if (!enabled && !confirmed && root.remoteAtRisk) {
            if (!root.offAsked) {
                root.offAsked = true;
                root.offAskedAt = Date.now();
                offTimer.restart();
                return false;
            }
            if (Date.now() - root.offAskedAt < 400) return false; // a double click is not a second step
        }
        root.offAsked = false;
        const cmd = enabled ? "on" : "off";
        enableWifiProc.exec(["nmcli", "radio", "wifi", cmd]);
        return true;
    }

    function toggleWifi(): bool {
        return enableWifi(!wifiEnabled);
    }

    function rescanWifi(): void {
        wifiScanning = true;
        rescanProcess.running = true;
    }

    function connectToWifiNetwork(accessPoint: WifiAccessPoint): void {
        accessPoint.askingPassword = false;
        root.wifiConnectTarget = accessPoint;
        // We use this instead of `nmcli connection up SSID` because this also creates a connection profile
        connectProc.exec(["nmcli", "dev", "wifi", "connect", accessPoint.ssid])

    }

    function disconnectWifiNetwork(): void {
        if (active) disconnectProc.exec(["nmcli", "connection", "down", active.ssid]);
    }

    function openPublicWifiPortal() {
        Quickshell.execDetached(["xdg-open", "https://nmcheck.gnome.org/"]) // From some StackExchange thread, seems to work
    }

    function changePassword(network: WifiAccessPoint, password: string, username = ""): void {
        // TODO: enterprise wifi with username
        network.askingPassword = false;
        changePasswordProc.exec({
            "environment": {
                "PASSWORD": password,
                "SSID": network.ssid
            },
            "command": ["bash", "-c", 'nmcli connection modify "$SSID" wifi-sec.psk "$PASSWORD"']
        })
    }

    Process {
        id: enableWifiProc
    }

    Process {
        id: connectProc
        environment: ({
            LANG: "C",
            LC_ALL: "C"
        })
        stdout: SplitParser {
            onRead: line => {
                // print(line)
                getNetworks.running = true
            }
        }
        stderr: SplitParser {
            onRead: line => {
                // print("err:", line)
                if (line.includes("Secrets were required")) {
                    root.wifiConnectTarget.askingPassword = true
                }
            }
        }
        onExited: (exitCode, exitStatus) => {
            root.wifiConnectTarget.askingPassword = (exitCode !== 0)
            root.wifiConnectTarget = null
        }
    }

    Process {
        id: disconnectProc
        stdout: SplitParser {
            onRead: getNetworks.running = true
        }
    }

    Process {
        id: changePasswordProc
        onExited: { // Re-attempt connection after changing password
            connectProc.running = false
            connectProc.running = true
        }
    }

    Process {
        id: rescanProcess
        command: ["nmcli", "dev", "wifi", "list", "--rescan", "yes"]
        stdout: SplitParser {
            onRead: {
                wifiScanning = false;
                getNetworks.running = true;
            }
        }
    }

    // Status update
    function update() {
        updateConnectionType.startCheck();
        wifiStatusProcess.running = true
        updateNetworkName.running = true;
        updateNetworkStrength.running = true;
    }

    // NexusOS pass3 change events come from NetworkManager over D-Bus, in-process (Quickshell.Networking,
    // as Omarchy 4's network panel does): no `nmcli monitor` child (10.6 MB RSS) any more. The nmcli status
    // readers below still run once per burst of events. `nmcli monitor` stays as the fallback when the
    // Networking backend is not NetworkManager.
    readonly property bool nativeEvents: Networking.backend === NetworkBackendType.NetworkManager
    Connections {
        target: Networking
        enabled: root.nativeEvents
        function onWifiEnabledChanged() { monitorDebounce.restart(); }
        function onConnectivityChanged() { monitorDebounce.restart(); }
    }
    Variants {
        model: root.nativeEvents ? Networking.devices.values : []
        Connections {
            required property var modelData
            target: modelData
            function onStateChanged() { monitorDebounce.restart(); }
            function onConnectedChanged() { monitorDebounce.restart(); }
        }
    }
    Process {
        id: subscriber
        running: !root.nativeEvents
        command: ["nmcli", "monitor"]
        stdout: SplitParser {
            // NexusOS perf: one update per burst of monitor lines (each update spawns 5 nmcli/sh)
            onRead: monitorDebounce.restart()
        }
    }
    Timer {
        id: monitorDebounce
        interval: 400
        onTriggered: root.update()
    }

    Process {
        id: updateConnectionType
        property string buffer
        command: ["sh", "-c", "nmcli -t -f TYPE,STATE d status && nmcli -t -f CONNECTIVITY g"]
        // the states ("connected", "unavailable", ...) are matched as English text: force untranslated output
        environment: ({ LC_ALL: "C.UTF-8" })
        running: true
        function startCheck() {
            buffer = "";
            updateConnectionType.running = true;
        }
        stdout: SplitParser {
            onRead: data => {
                updateConnectionType.buffer += data + "\n";
            }
        }
        onExited: (exitCode, exitStatus) => {
            const lines = updateConnectionType.buffer.trim().split('\n');
            const connectivity = lines.pop() // none, limited, full
            let hasEthernet = false;
            let hasWifi = false;
            let wifiStatus = "disconnected";
            lines.forEach(line => {
                // TYPE:STATE; "disconnected" also contains "connected", so compare the state itself
                // (an unplugged USB/dock ethernet port showed as connected)
                const [devType, devState] = [line.split(":")[0], line.split(":").slice(1).join(":")];
                if (devType === "ethernet" && devState.startsWith("connected"))
                    hasEthernet = true;
                else if (line.includes("wifi:")) {
                    if (line.includes("disconnected")) {
                        wifiStatus = "disconnected"
                    }
                    else if (line.includes("connected")) {
                        hasWifi = true;
                        wifiStatus = "connected"

                        if (connectivity === "limited") {
                            hasWifi = false;
                            wifiStatus = "limited"
                        }
                    }
                    else if (line.includes("connecting")) {
                        wifiStatus = "connecting"
                    }
                    else if (line.includes("unavailable")) {
                        wifiStatus = "disabled"
                    }
                }
            });
            root.wifiStatus = wifiStatus;
            root.ethernet = hasEthernet;
            root.wifi = hasWifi;
        }
    }

    Process {
        id: updateNetworkName
        // NetworkManager 1.4x lists the loopback "lo" as an active connection: with Wi-Fi off the name read
        // "lo", and with nothing active the old name stayed. Skip loopback, unescape "\:" and clear when none.
        command: ["nmcli", "-t", "-f", "NAME,TYPE", "c", "show", "--active"]
        environment: ({ LANG: "C", LC_ALL: "C" })
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n").filter(l => l.length > 0 && !/:loopback$/.test(l));
                root.networkName = lines.length > 0 ? lines[0].replace(/:[^:]*$/, "").replace(/\\(.)/g, "$1") : "";
            }
        }
    }

    Process {
        id: updateNetworkStrength
        running: true
        command: ["sh", "-c", "nmcli -f IN-USE,SIGNAL,SSID device wifi | awk '/^\\*/{if (NR!=1) {print $2}}'"]
        environment: ({ LC_ALL: "C.UTF-8" }) // parsed as columns: untranslated output
        // no output when not on Wi-Fi: the last signal used to stay (and "NaN" on a bad line)
        stdout: StdioCollector {
            onStreamFinished: {
                const n = parseInt(text.trim().split("\n")[0]);
                root.networkStrength = isNaN(n) ? 0 : n;
            }
        }
    }

    Process {
        id: wifiStatusProcess
        command: ["nmcli", "radio", "wifi"]
        Component.onCompleted: running = true
        environment: ({
            LANG: "C",
            LC_ALL: "C"
        })
        stdout: StdioCollector {
            onStreamFinished: {
                root.wifiEnabled = text.trim() === "enabled";
            }
        }
    }

    Process {
        id: getNetworks
        running: true
        command: ["nmcli", "-g", "ACTIVE,SIGNAL,FREQ,SSID,BSSID,SECURITY", "d", "w"]
        environment: ({
            LANG: "C",
            LC_ALL: "C"
        })
        stdout: StdioCollector {
            onStreamFinished: {
                const PLACEHOLDER = "STRINGWHICHHOPEFULLYWONTBEUSED";
                const rep = new RegExp("\\\\:", "g");
                const rep2 = new RegExp(PLACEHOLDER, "g");

                const allNetworks = text.trim().split("\n").map(n => {
                    const net = n.replace(rep, PLACEHOLDER).split(":");
                    return {
                        active: net[0] === "yes",
                        strength: parseInt(net[1]),
                        frequency: parseInt(net[2]),
                        // an SSID with ":" came out as "Cafe<placeholder>Guest"; `-g` also escapes "\\"
                        ssid: (net[3] ?? "").replace(rep2, ":").replace(/\\\\/g, "\\"),
                        bssid: net[4]?.replace(rep2, ":") ?? "",
                        security: net[5] || ""
                    };
                }).filter(n => n.ssid && n.ssid.length > 0);

                // Group networks by SSID and prioritize connected ones
                const networkMap = new Map();
                for (const network of allNetworks) {
                    const existing = networkMap.get(network.ssid);
                    if (!existing) {
                        networkMap.set(network.ssid, network);
                    } else {
                        // Prioritize active/connected networks
                        if (network.active && !existing.active) {
                            networkMap.set(network.ssid, network);
                        } else if (!network.active && !existing.active) {
                            // If both are inactive, keep the one with better signal
                            if (network.strength > existing.strength) {
                                networkMap.set(network.ssid, network);
                            }
                        }
                        // If existing is active and new is not, keep existing
                    }
                }

                const wifiNetworks = Array.from(networkMap.values());

                const rNetworks = root.wifiNetworks;

                const destroyed = rNetworks.filter(rn => !wifiNetworks.find(n => n.frequency === rn.frequency && n.ssid === rn.ssid && n.bssid === rn.bssid));
                for (const network of destroyed)
                    rNetworks.splice(rNetworks.indexOf(network), 1).forEach(n => n.destroy());

                for (const network of wifiNetworks) {
                    const match = rNetworks.find(n => n.frequency === network.frequency && n.ssid === network.ssid && n.bssid === network.bssid);
                    if (match) {
                        match.lastIpcObject = network;
                    } else {
                        rNetworks.push(apComp.createObject(root, {
                            lastIpcObject: network
                        }));
                    }
                }
            }
        }
    }

    Component {
        id: apComp

        WifiAccessPoint {}
    }
}
