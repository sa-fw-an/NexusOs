pragma Singleton
pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Bluetooth
import QtQuick

Singleton {
    id: root

    readonly property bool available: Bluetooth.adapters.values.length > 0
    readonly property bool enabled: Bluetooth.defaultAdapter?.enabled ?? false
    // pattern, see DateTime.qml: the device state below is a snapshot written only from
    // signal handlers, never a binding on the native device lists. During a hot reload the old singleton outlives its
    // interrupted engine; a device change in that gap re-ran the bindings there ("Unable to assign [undefined]").
    property BluetoothDevice firstActiveDevice: null
    property int activeDeviceCount: 0
    property bool connected: false

    function sortFunction(a, b) {
        // Ones with meaningful names before MAC addresses
        const macRegex = /^([0-9A-Fa-f]{2}-){5}[0-9A-Fa-f]{2}$/;
        const aIsMac = macRegex.test(a.name);
        const bIsMac = macRegex.test(b.name);
        if (aIsMac !== bIsMac)
            return aIsMac ? 1 : -1;

        // Alphabetical by name
        return a.name.localeCompare(b.name);
    }
    property list<var> connectedDevices: []
    property list<var> pairedButNotConnectedDevices: []
    property list<var> unpairedDevices: []

    // battery of connected devices, for the Dashboard tile. DMS BatteryService.qml (MIT): a device that
    // sleeps or hasn't reported yet says 0 %, which means "unknown", not empty. -1 = unknown.
    function batteryOf(d) {
        const p = d?.batteryAvailable ? Math.round(d.battery * 100) : 0;
        return p > 0 ? Math.min(100, p) : -1;
    }
    function lowestOf(devices) { // { name, percent } or null
        return devices.map(d => ({ name: d.name, percent: root.batteryOf(d) })).filter(x => x.percent > 0)
            .reduce((a, b) => !a || b.percent < a.percent ? b : a, null);
    }
    property var lowestBattery: null

    function sync() {
        const all = Bluetooth.devices.values;
        const mine = Bluetooth.defaultAdapter?.devices.values ?? [];
        root.firstActiveDevice = mine.find(d => d.connected) ?? null;
        root.activeDeviceCount = mine.filter(d => d.connected).length;
        root.connected = all.some(d => d.connected);
        root.connectedDevices = all.filter(d => d.connected).sort(root.sortFunction);
        root.lowestBattery = root.lowestOf(root.connectedDevices);
        root.pairedButNotConnectedDevices = all.filter(d => d.paired && !d.connected).sort(root.sortFunction);
        root.unpairedDevices = all.filter(d => !d.paired && !d.connected).sort(root.sortFunction);
    }
    // coalesce bursts (a scan adds many devices; a connect flips several properties)
    Timer { id: syncLater; interval: 0; onTriggered: root.sync() }
    Component.onCompleted: root.sync()
    Connections {
        target: Bluetooth.devices
        function onValuesChanged() { syncLater.restart(); }
    }
    Connections {
        target: Bluetooth
        function onDefaultAdapterChanged() { syncLater.restart(); }
    }
    Instantiator {
        model: Bluetooth.devices
        delegate: Connections {
            required property BluetoothDevice modelData
            target: modelData
            function onConnectedChanged() { syncLater.restart(); }
            function onPairedChanged() { syncLater.restart(); }
            function onNameChanged() { syncLater.restart(); }
            function onBatteryChanged() { syncLater.restart(); }
            function onBatteryAvailableChanged() { syncLater.restart(); }
        }
    }
    // Pairing alone does not always connect. Kept here: the row in a list goes away when its device is paired.
    property var pairTarget: null
    function pair(d) {
        root.pairTarget = d;
        distrust.wasTrusted = d.trusted;
        d.trusted = true;
        d.pair();
    }
    Connections {
        target: root.pairTarget
        function onPairingChanged() { root.pairEnd(); }
        function onPairedChanged() { root.pairEnd(); }
    }
    function pairEnd() {
        const d = root.pairTarget;
        if (!d || d.pairing) return;
        root.pairTarget = null;
        if (!d.paired && !distrust.wasTrusted) { distrust.device = d; distrust.restart(); }
        if (d.paired && !d.connected) d.connect();
    }
    // The pairing failed or was refused: such a device must not be allowed to connect without asking from now on
    Timer {
        id: distrust
        property BluetoothDevice device: null
        property bool wasTrusted: false
        interval: 2000 // "paired" may arrive a little later than the end of the pairing
        onTriggered: if (distrust.device && !distrust.device.paired && root.pairTarget !== distrust.device) distrust.device.trusted = false
    }
    property list<var> friendlyDeviceList: [
        ...connectedDevices,
        ...pairedButNotConnectedDevices,
        ...unpairedDevices
    ]
}
