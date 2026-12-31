pragma Singleton
pragma ComponentBehavior: Bound

// Parts taken from https://github.com/caelestia-dots/shell (GPLv3)

import Quickshell
import Quickshell.Io
import Quickshell.Networking
import QtQuick
import qs.modules.common.act
import qs.services.network
import "network/NetworkState.js" as State

/**
 * The network as it is. The state comes from NetworkManager over D-Bus (Quickshell.Networking), as one snapshot per change;
 * nmcli only acts and lists the networks around. Where that source has nothing to say (no NetworkManager, an unmanaged
 * device, a shell that started before NetworkManager) the kernel's own files answer. NetworkState.js says what it means.
 */
Singleton {
    id: root

    // ---- facts, written by sync() only
    property var facts: ({ known: false })
    readonly property var view: State.decide(root.facts)
    readonly property bool known: root.facts.known // false: no answer yet, nothing is claimed
    property bool available: true // false: NetworkManager is not installed or not running
    readonly property bool wifiEnabled: root.known && (root.facts.wifiEnabled || root.facts.wifi === "connected")
    readonly property bool ethernet: root.view.ethernet // the cable carries the connection
    // "connected" | "portal" | "limited" (connected, no internet) | "hotspot" | "connecting" | "disconnected" | "disabled" | "unknown"
    readonly property string wifiStatus: root.view.wifiStatus
    readonly property string networkName: root.view.name
    readonly property int networkStrength: Math.max(0, root.facts.strength ?? 0)
    readonly property string materialSymbol: root.view.icon
    readonly property bool noInternet: root.known && ["portal", "limited"].includes(root.facts.internet)
    readonly property bool wifiLinked: ["connected", "portal", "limited"].includes(root.wifiStatus) // with or without internet
    // the network you're on, for the lists of networks: "Connected, secured, no internet"
    readonly property string wifiNote: {
        const a = root.active, line = !a || a.bssid === "" ? Translation.tr("Connected") // its details are on their way
            : a.security !== "" ? Translation.tr("Connected, secured") : Translation.tr("Connected, open");
        return root.wifiStatus === "portal" ? Translation.tr("%1, sign-in needed").arg(line) : root.wifiStatus === "limited" ? Translation.tr("%1, no internet").arg(line) : line;
    }
    // the same in words, for every tip and tile
    readonly property string statusText: !root.known ? Translation.tr("Checking the network…")
        : root.ethernet ? (root.noInternet ? Translation.tr("Wired network, no internet") : Translation.tr("Wired network"))
        : root.wifiStatus === "connected" ? (root.networkName || Translation.tr("Wi-Fi"))
        : root.wifiStatus === "portal" ? Translation.tr("%1, sign-in needed").arg(root.networkName || Translation.tr("Wi-Fi"))
        : root.wifiStatus === "limited" ? Translation.tr("%1, no internet").arg(root.networkName || Translation.tr("Wi-Fi"))
        : root.wifiStatus === "hotspot" ? Translation.tr("Hotspot on")
        : root.facts.wired === "connecting" ? Translation.tr("Connecting by cable") : root.wifiStatus === "connecting" ? Translation.tr("Connecting to Wi-Fi")
        : root.wifiStatus === "disabled" && root.facts.wifiDevice ? Translation.tr("Wi-Fi off") : Translation.tr("No network")

    // ---- the networks around, for the pickers (nmcli)
    property bool wifiScanning: false
    property WifiAccessPoint wifiConnectTarget
    readonly property list<WifiAccessPoint> wifiNetworks: []
    readonly property string wifiName: root.known && root.facts.wifi === "connected" && !root.facts.hotspot ? root.facts.wifiName : "" // also beside a cable
    readonly property WifiAccessPoint active: wifiNetworks.find(n => n.active) ?? null
    readonly property list<var> friendlyWifiNetworks: [...wifiNetworks].sort((a, b) => {
        if (a.active && !b.active)
            return -1;
        if (!a.active && b.active)
            return 1;
        return b.strength - a.strength;
    })

    // Control
    // Turning Wi-Fi off cuts SSH and Remote Desktop, and nobody far away can turn it on
    // again. So "off" needs a second, deliberate step, whoever asks. Not when a cable carries the connection or
    // when there is no connection to lose.
    // Not known yet counts as a connection to lose.
    readonly property bool remoteAtRisk: !root.ethernet && !["disconnected", "disabled"].includes(root.wifiStatus)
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
        Act.run(["nmcli", "radio", "wifi", cmd], enabled ? Translation.tr("Couldn't turn Wi-Fi on") : Translation.tr("Couldn't turn Wi-Fi off"));
        return true;
    }

    function toggleWifi(): bool {
        return enableWifi(!wifiEnabled);
    }

    function rescanWifi(): void {
        root.checkInternet();
        wifiScanning = true;
        rescanProcess.running = true;
    }

    function connectToWifiNetwork(accessPoint: WifiAccessPoint): void {
        root.joinWifi(accessPoint, "");
    }

    // One try at a time. A network chosen meanwhile waits for the running one to end (stopping nmcli halfway leaves
    // its profile behind); only the last choice counts, and only its result is shown.
    function joinWifi(accessPoint: WifiAccessPoint, password: string): void {
        accessPoint.askingPassword = false;
        root.wifiConnectTarget = accessPoint;
        const same = connectProc.running && connectProc.ssid === accessPoint.ssid && password === "";
        connectProc.next = same ? null : { ssid: accessPoint.ssid, password: password };
        connectProc.go();
    }

    function disconnectWifiNetwork(): void {
        const device = root.pick(DeviceType.Wifi)?.name ?? ""; // the profile may have another name than the network
        if (active) disconnectProc.exec(device ? ["nmcli", "device", "disconnect", device] : ["nmcli", "connection", "down", active.ssid]);
    }

    function openPublicWifiPortal() {
        Quickshell.execDetached(["xdg-open", "http://nmcheck.gnome.org/"]) // plain http: the network can only send that on to its own page
    }

    function changePassword(network: WifiAccessPoint, password: string, username = ""): void {
        // Enterprise Wi-Fi with a user name is not supported here
        root.joinWifi(network, password);
    }

    Process { // the password goes to nmcli's own prompt over stdin, never on a command line
        id: connectProc
        property string ssid: ""
        property string secret: ""
        property var next: null // { ssid, password }
        function go() {
            if (connectProc.running || !connectProc.next) return;
            const n = connectProc.next;
            connectProc.next = null;
            connectProc.ssid = n.ssid;
            connectProc.secret = n.password;
            connectProc.environment = { SSID: n.ssid, ASK: n.password !== "" ? "1" : "0", HIDDEN: "0" };
            connectProc.stdinEnabled = true;
            connectProc.running = true;
        }
        command: ["bash", Quickshell.shellPath("modules/ii/bar/dashboard/pickers/wifi-join.sh")]
        stdout: StdioCollector { id: connectOut }
        onStarted: {
            if (connectProc.secret !== "") connectProc.write(connectProc.secret + "\n");
            connectProc.secret = "";
            connectProc.stdinEnabled = false; // closes it: a second prompt ends the try instead of waiting
        }
        onExited: code => {
            getNetworks.running = true;
            if (!connectProc.next) {
                const wrong = connectOut.text.trim() === "password";
                // a rescan may have replaced the entry
                const ap = root.wifiConnectTarget ?? root.friendlyWifiNetworks.find(n => n?.ssid === connectProc.ssid);
                if (ap) ap.askingPassword = code !== 0 && wrong;
                root.wifiConnectTarget = null;
                if (code !== 0 && !wrong) Quickshell.execDetached(["notify-send", "-a", "Network", "--", Translation.tr("Couldn't connect to “%1”.").arg(connectProc.ssid)]);
            }
            Qt.callLater(connectProc.go);
        }
    }

    Process {
        id: disconnectProc
        stdout: SplitParser {
            onRead: getNetworks.running = true
        }
        stderr: StdioCollector { id: disconnectError }
        onExited: code => { if (code !== 0) Act.say(Translation.tr("Couldn't disconnect from Wi-Fi"), disconnectError.text.trim().split("\n").pop()); }
    }

    Process {
        id: rescanProcess
        command: ["nmcli", "dev", "wifi", "list", "--rescan", "yes"]
        // on exit, not on the first line: with no network around there is no line, and "Scanning" stayed for ever
        onRunningChanged: if (!running) { root.wifiScanning = false; root.listNetworks(); }
    }

    // ---- state
    // Handlers and a snapshot, no bindings on the native lists: see BluetoothStatus.qml (hot reload).
    readonly property bool overDbus: Networking.backend === NetworkBackendType.NetworkManager
    function update() { syncLater.restart(); } // asked for after an action; the change also comes by itself
    Timer { id: syncLater; interval: 0; onTriggered: root.sync() }
    Component.onCompleted: root.sync()

    function word(s) {
        return s === ConnectionState.Connected ? "connected" : s === ConnectionState.Connecting || s === ConnectionState.Disconnecting ? "connecting"
            : s === ConnectionState.Disconnected ? "disconnected" : "unknown";
    }
    // NetworkManager keeps a pulled cable "connected" for some seconds; the link itself is known at once
    function stateOf(d) { return d.type === DeviceType.Wired && d.connected && !d.hasLink ? "disconnected" : root.word(d.state); }
    function pick(type) { // the device that says most: connected, connecting, disconnected, the rest
        const order = ["connected", "connecting", "disconnected", "unknown"];
        return Networking.devices.values.filter(d => d?.type === type).sort((a, b) => order.indexOf(root.stateOf(a)) - order.indexOf(root.stateOf(b)))[0] ?? null;
    }
    property bool limitedSettled: false // NetworkManager calls every fresh link "limited" until its first probe is back
    Timer { id: limitedTimer; interval: 3000; onTriggered: { root.limitedSettled = true; root.sync(); } }
    function internetOf(c) {
        if (!Networking.connectivityCheckEnabled) return "unknown";
        const limited = c === NetworkConnectivity.Limited || c === NetworkConnectivity.None;
        if (!limited) { limitedTimer.stop(); root.limitedSettled = false; }
        else if (!root.limitedSettled && !limitedTimer.running) limitedTimer.start();
        return c === NetworkConnectivity.Full ? "full" : c === NetworkConnectivity.Portal ? "portal" : limited && root.limitedSettled ? "limited" : "unknown";
    }

    // NetworkManager looks only every 5 minutes, and a router that loses its line keeps the Wi-Fi up: until then all said "connected"
    function checkInternet(): void { if (root.overDbus && Networking.canCheckConnectivity && Networking.connectivityCheckEnabled) Networking.checkConnectivity(); }
    Timer { interval: 60000; repeat: true; running: root.known && (root.ethernet || root.wifiLinked) && HyprlandData.screensOn; onTriggered: root.checkInternet() }

    function sync() {
        const wifi = root.overDbus ? root.pick(DeviceType.Wifi) : null, wired = root.overDbus ? root.pick(DeviceType.Wired) : null;
        const manages = d => !!d && d.nmManaged;
        const linked = [wifi, wired].some(d => manages(d) && root.stateOf(d) === "connected");
        // nothing of NetworkManager's is connected: look whether something else carries the traffic
        root.kernelWatch = !linked;
        let other = ""; // a cable or phone that NetworkManager leaves alone: it carries the traffic, but says nothing about the Wi-Fi
        if (!linked) {
            const out = root.routeDevice();
            other = out !== "" && !Networking.devices.values.some(d => d?.name === out && d.nmManaged) ? out : "";
            if (!manages(wifi) && (!manages(wired) || other !== "")) {
                root.strengthWatch = false;
                root.setFacts(root.kernelFacts(out));
                return;
            }
        }
        root.available = true;
        const net = wifi?.networks.values.find(n => n?.connected) ?? null;
        const wifiWord = manages(wifi) ? root.stateOf(wifi) : "unknown", wiredWord = other !== "" ? "connected" : manages(wired) ? root.stateOf(wired) : "unknown";
        const level = Math.round((net?.signalStrength ?? 0) * 100);
        // a hidden network has no strength there (its access point had no name when it was found)
        const strength = level > 0 ? level : wifiWord === "connected" ? root.kernelStrength(wifi.name) : -1;
        root.strengthWatch = wifiWord === "connected" && level <= 0;
        if (!linked) { limitedTimer.stop(); root.limitedSettled = false; } // the next link starts anew
        root.setFacts({ known: true, managed: true, wifiEnabled: Networking.wifiEnabled && Networking.wifiHardwareEnabled, wifiDevice: !!wifi,
            wifi: wifiWord, wired: wiredWord, hotspot: wifi?.mode === WifiDeviceMode.AccessPoint, wifiName: net?.name ?? "", wiredName: other || (wired?.name ?? ""),
            strength: strength, wifiFirst: wifiWord === "connected" && wiredWord === "connected" && root.routeDevice() === wifi.name,
            internet: linked ? root.internetOf(Networking.connectivity) : "unknown" });
    }
    function setFacts(f) {
        if (JSON.stringify(f) === JSON.stringify(root.facts)) return;
        const before = root.wifiName;
        root.facts = f;
        if (root.wifiName !== before) root.markActive();
    }

    Connections {
        target: Networking
        enabled: root.overDbus
        function onWifiEnabledChanged() { syncLater.restart(); }
        function onWifiHardwareEnabledChanged() { syncLater.restart(); }
        function onConnectivityChanged() { syncLater.restart(); }
        function onConnectivityCheckEnabledChanged() { syncLater.restart(); }
    }
    Connections {
        target: Networking.devices
        function onValuesChanged() { syncLater.restart(); }
    }
    Instantiator {
        model: Networking.devices
        delegate: Instantiator {
            id: dev
            required property var modelData
            readonly property Connections watch: Connections {
                target: dev.modelData
                ignoreUnknownSignals: true // modeChanged: Wi-Fi only, hasLinkChanged: cable only
                function onStateChanged() { syncLater.restart(); }
                function onNmManagedChanged() { syncLater.restart(); }
                function onModeChanged() { syncLater.restart(); }
                function onHasLinkChanged() { syncLater.restart(); }
                function onNameChanged() { syncLater.restart(); }
            }
            readonly property Connections list: Connections {
                target: dev.modelData.networks
                function onValuesChanged() { syncLater.restart(); }
            }
            model: dev.modelData.networks
            delegate: Connections {
                required property var modelData
                target: modelData
                ignoreUnknownSignals: true // signalStrengthChanged: Wi-Fi only
                function onConnectedChanged() { syncLater.restart(); }
                function onSignalStrengthChanged() { if (modelData.connected) syncLater.restart(); }
            }
        }
    }

    // ---- the kernel's view (in-process reads), only while NetworkManager has nothing connected
    FileView { id: route4; path: "/proc/net/route"; printErrors: false; blockAllReads: true }
    FileView { id: route6; path: "/proc/net/ipv6_route"; printErrors: false; blockAllReads: true }
    FileView { id: wireless; path: "/proc/net/wireless"; printErrors: false; blockAllReads: true }
    FileView { id: carrier; printErrors: false; blockAllReads: true }
    function dead(device): bool { // the route of a pulled cable stays in the table when nobody manages it any more
        carrier.path = `/sys/class/net/${device}/carrier`;
        carrier.reload();
        return carrier.text().trim() === "0";
    }
    function routeDevice(): string {
        route4.reload();
        const d = State.routeDevice(route4.text(), root.dead);
        if (d) return d;
        route6.reload();
        return State.routeDevice6(route6.text(), root.dead);
    }
    function kernelStrength(device): int { wireless.reload(); return State.wirelessStrength(wireless.text(), device); }
    property bool kernelWatch: false
    property bool strengthWatch: false
    Timer { // these files tell nobody when they change
        interval: root.kernelWatch ? 1000 : 5000
        repeat: true
        running: (root.kernelWatch || root.strengthWatch) && HyprlandData.screensOn
        onTriggered: root.sync()
    }
    property bool settled: false
    Timer { running: true; interval: 1000; onTriggered: { root.settled = true; syncLater.restart(); } }
    property var nm: null // parseNmcli's answer, for a shell that is older than the running NetworkManager
    function kernelFacts(d) {
        wireless.reload();
        const radios = State.wirelessDevices(wireless.text());
        const byWifi = d !== "" && radios.includes(d), n = root.nm;
        root.available = !!n || (root.overDbus && Networking.devices.values.length > 0);
        // no way out in the first moment may only mean that nobody has answered yet
        const known = d !== "" || !!n || root.settled;
        return { known: known, managed: !!n, wifiEnabled: n ? n.wifiEnabled : byWifi, wifiDevice: radios.length > 0 || !!n?.wifi,
            wifi: byWifi ? "connected" : n?.wifi?.state ?? "unknown", wired: d !== "" && !byWifi ? "connected" : n?.wired?.state ?? "unknown", hotspot: false,
            wifiName: n?.wifi?.name ?? "", wiredName: d !== "" && !byWifi ? d : n?.wired?.device ?? "", strength: byWifi ? State.wirelessStrength(wireless.text(), d) : -1,
            wifiFirst: byWifi, internet: n?.internet === "portal" ? "portal" : "unknown" };
    }
    // Quickshell looks for NetworkManager once, when it starts. When it came later, nmcli tells: one command per burst of changes.
    Process {
        id: subscriber
        running: !root.overDbus
        command: ["nmcli", "monitor"]
        stdout: SplitParser { onRead: askTimer.restart() }
    }
    Timer { id: askTimer; interval: 100; onTriggered: ask.start() }
    Process {
        id: ask
        property bool again: false // an event during a run: its answer may be older than the event
        function start() { if (running) again = true; else running = true; }
        running: !root.overDbus
        command: ["sh", "-c", "nmcli -t -f RUNNING,CONNECTIVITY,WIFI g; nmcli -t -f DEVICE,TYPE,STATE,CONNECTION d"]
        environment: ({ LC_ALL: "C.UTF-8" }) // the states are matched as English text
        stdout: StdioCollector { onStreamFinished: { root.nm = State.parseNmcli(text); syncLater.restart(); } }
        onRunningChanged: if (!running && again) { again = false; askTimer.restart(); }
    }

    // ---- the list
    property bool listAgain: false
    function listNetworks() { if (getNetworks.running) root.listAgain = true; else getNetworks.running = true; }
    // the connected network is in the list from the moment it is connected, and nothing else is marked so
    function markActive() {
        if (root.wifiName !== "" && !wifiNetworks.some(n => n.ssid === root.wifiName))
            wifiNetworks.push(apComp.createObject(root, { lastIpcObject: { ssid: root.wifiName, bssid: "", strength: root.networkStrength, frequency: 0, security: "" } }));
        root.listNetworks(); // its details
    }

    Process {
        id: getNetworks
        running: true
        onRunningChanged: if (!running && root.listAgain) { root.listAgain = false; Qt.callLater(root.listNetworks); }
        command: ["nmcli", "-g", "ACTIVE,SIGNAL,FREQ,SSID,BSSID,SECURITY", "d", "w"]
        environment: ({
            LANGUAGE: "C",
            LC_ALL: "C.UTF-8" // in plain "C" the names lose every letter that is not ASCII, and joining looks for "Caf?"
        })
        stdout: StdioCollector {
            onStreamFinished: {
                const allNetworks = text.trim().split("\n").map(n => {
                    const net = State.splitLine(n);
                    return {
                        active: net[0] === "yes",
                        strength: parseInt(net[1]),
                        frequency: parseInt(net[2]),
                        ssid: net[3] ?? "",
                        bssid: net[4] ?? "",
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

                // one row per name (above), so the name is the identity; the connected one stays even when a scan missed it, and so
                // does, for two minutes, the one a password is being typed for
                const destroyed = rNetworks.filter(rn => !rn.active && !(rn.askingPassword && Date.now() - rn.seenAt < 120000) && !wifiNetworks.find(n => n.ssid === rn.ssid));
                for (const network of destroyed)
                    rNetworks.splice(rNetworks.indexOf(network), 1).forEach(n => n.destroy());

                for (const network of wifiNetworks) {
                    const match = rNetworks.find(n => n.ssid === network.ssid);
                    if (match) {
                        match.lastIpcObject = network;
                        match.seenAt = Date.now();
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

        WifiAccessPoint {
            id: ap
            active: root.wifiName !== "" && ap.ssid === root.wifiName
            strength: ap.active ? root.networkStrength : ap.lastIpcObject.strength
        }
    }
}
