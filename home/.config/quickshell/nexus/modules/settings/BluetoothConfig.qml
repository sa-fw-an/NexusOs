pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.settings.components

SettingsPage {
    id: page
    title: Translation.tr("Bluetooth")

    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool on: adapter?.enabled ?? false
    readonly property var devices: Bluetooth.devices.values
    readonly property var myDevices: devices.filter(d => d.paired || d.connected).sort(BluetoothStatus.sortFunction)
    readonly property var nearby: devices.filter(d => !d.paired && !d.connected && !/^([0-9A-Fa-f]{2}[-:]){5}[0-9A-Fa-f]{2}$/.test(d.name)).sort(BluetoothStatus.sortFunction)

    // (after caelestia NetworkList / BluetoothPairing): loading vs empty states, per-row progress,
    // a visible error when a connect or pair falls back, and a confirm before Remove.
    property string errorText: ""
    readonly property bool discovering: page.adapter?.discovering ?? false
    // "No devices found" only after a real search: not discovering any more, or 8 s without results
    property bool searchedLong: false
    onDiscoveringChanged: { page.searchedLong = false; if (page.discovering) searchTimer.restart(); }
    Timer { id: searchTimer; interval: 8000; onTriggered: page.searchedLong = true }
    function busy(d) {
        return d.state === BluetoothDeviceState.Connecting || d.state === BluetoothDeviceState.Disconnecting || d.pairing;
    }

    // Look for devices while the page is open, like GNOME
    // Only ask when no search runs yet: BlueZ answers a second StartDiscovery with "Operation already in progress"
    // the switch said "Visible as … while this page is open" but nothing made the adapter discoverable
    // (BlueZ Discoverable stayed false). GNOME's Bluetooth panel is discoverable exactly while it is open.
    function startSearch() {
        if (!page.on || !page.adapter) return;
        if (!page.adapter.discoverable) page.adapter.discoverable = true;
        if (!page.adapter.discovering) page.adapter.discovering = true;
    }
    // the Settings window stays alive 60 s after it is closed (SettingsWindow keepAliveMs) and pages
    // stay loaded behind other pages: search (radio scan) and stay visible only while this page is on screen
    readonly property bool shown: page.visible && (page.Window.window?.visible ?? false)
    function stopSearch() {
        if (page.adapter && page.adapter.discovering) page.adapter.discovering = false;
        if (page.adapter && page.adapter.discoverable) page.adapter.discoverable = false;
    }
    Component.onCompleted: if (page.shown) page.startSearch()
    Component.onDestruction: page.stopSearch()
    onShownChanged: page.shown ? page.startSearch() : page.stopSearch()
    onOnChanged: if (page.shown) page.startSearch()

    function deviceIcon(d) {
        const i = d.icon ?? "";
        if (i.includes("audio-headset") || i.includes("headphone")) return "headphones";
        if (i.includes("audio")) return "speaker";
        if (i.includes("phone")) return "smartphone";
        if (i.includes("mouse")) return "mouse";
        if (i.includes("keyboard")) return "keyboard";
        if (i.includes("computer")) return "computer";
        if (i.includes("gaming") || i.includes("joystick")) return "sports_esports";
        if (i.includes("watch")) return "watch";
        return "bluetooth";
    }

    function stateText(d) {
        if (d.state === BluetoothDeviceState.Connecting) return Translation.tr("Connecting…");
        if (d.state === BluetoothDeviceState.Disconnecting) return Translation.tr("Disconnecting…");
        if (d.pairing) return Translation.tr("Pairing…");
        if (d.connected) return BluetoothStatus.batteryOf(d) > 0 ? Translation.tr("Connected · Battery %1%").arg(BluetoothStatus.batteryOf(d)) : Translation.tr("Connected");
        if (d.paired) return Translation.tr("Not connected");
        return "";
    }

    SettingsGroup {
        visible: page.errorText.length > 0
        SettingsRow {
            icon: "error"
            iconColor: Appearance.m3colors.m3error
            title: page.errorText
            subtitle: Translation.tr("Make sure the device is on, in range and not connected to something else.")
            SettingsButton {
                label: Translation.tr("Dismiss")
                onClicked: page.errorText = ""
            }
        }
    }

    SettingsGroup {
        visible: !page.adapter
        SettingsRow {
            title: Translation.tr("No Bluetooth adapter found")
            subtitle: Translation.tr("Bluetooth is off in the hardware, or this computer doesn't have it.")
        }
    }

    SettingsGroup {
        visible: !!page.adapter
        SettingsSwitchRow {
            title: Translation.tr("Bluetooth")
            subtitle: page.on ? Translation.tr("Visible as “%1” while this page is open.").arg(page.adapter?.name ?? "") : Translation.tr("Off")
            checked: page.on
            onToggled: v => { if (page.adapter) page.adapter.enabled = v; }
        }
    }

    SettingsGroup {
        title: Translation.tr("Devices")
        visible: page.on && page.myDevices.length > 0
        Repeater {
            model: ScriptModel { values: page.myDevices } // rows survive list updates
            delegate: SettingsRow {
                id: devRow
                required property var modelData
                property bool wasConnecting: false
                title: modelData.name
                subtitle: page.stateText(modelData)
                Connections {
                    target: devRow.modelData
                    function onStateChanged() {
                        const s = devRow.modelData.state;
                        if (s === BluetoothDeviceState.Connecting) devRow.wasConnecting = true;
                        else if (s === BluetoothDeviceState.Connected) devRow.wasConnecting = false;
                        else if (s === BluetoothDeviceState.Disconnected && devRow.wasConnecting) {
                            devRow.wasConnecting = false;
                            page.errorText = Translation.tr("Couldn't connect to %1").arg(devRow.modelData.name);
                        }
                    }
                }
                MaterialLoadingIndicator {
                    visible: page.busy(devRow.modelData)
                    loading: visible
                    implicitSize: 22
                }
                MaterialSymbol {
                    visible: !page.busy(devRow.modelData)
                    text: page.deviceIcon(devRow.modelData)
                    iconSize: 20
                    color: Appearance.colors.colSubtext
                }
                SettingsButton {
                    label: devRow.modelData.connected ? Translation.tr("Disconnect") : Translation.tr("Connect")
                    enabled: !page.busy(devRow.modelData)
                    onClicked: {
                        page.errorText = "";
                        devRow.modelData.connected ? devRow.modelData.disconnect() : devRow.modelData.connect();
                    }
                }
                SettingsButton {
                    label: Translation.tr("Remove")
                    destructive: true
                    onClicked: confirmRemove.ask(devRow.modelData)
                }
            }
        }
    }

    SettingsGroup {
        title: Translation.tr("Nearby devices")
        visible: page.on
        headerSuffix: StyledText {
            visible: page.adapter?.discovering ?? false
            text: Translation.tr("Searching…")
            font.pixelSize: Appearance.font.pixelSize.smallie
            color: Appearance.colors.colSubtext
        }
        SettingsRow { // loading state: never "No devices found" while still looking
            id: lookingRow
            visible: page.nearby.length === 0 && page.discovering && !page.searchedLong
            title: Translation.tr("Looking for devices…")
            subtitle: Translation.tr("Put the device in pairing mode.")
            MaterialLoadingIndicator {
                loading: lookingRow.visible
                implicitSize: 22
            }
        }
        SettingsRow {
            visible: page.nearby.length === 0 && (!page.discovering || page.searchedLong)
            title: Translation.tr("No devices found")
            subtitle: Translation.tr("Make sure the device is on and ready to pair.")
        }
        Repeater {
            model: ScriptModel { values: page.nearby }
            delegate: SettingsRow {
                id: nearRow
                required property var modelData
                property bool wasPairing: false
                title: modelData.name
                subtitle: page.stateText(modelData)
                clickable: !modelData.pairing
                onClicked: {
                    page.errorText = "";
                    nearRow.modelData.trusted = true;
                    nearRow.modelData.pair();
                }
                Connections {
                    target: nearRow.modelData
                    function onPairingChanged() {
                        if (nearRow.modelData.pairing) nearRow.wasPairing = true;
                        else if (nearRow.wasPairing) {
                            nearRow.wasPairing = false;
                            if (!nearRow.modelData.paired)
                                page.errorText = Translation.tr("Couldn't pair with %1").arg(nearRow.modelData.name);
                        }
                    }
                }
                MaterialLoadingIndicator {
                    visible: nearRow.modelData.pairing
                    loading: visible
                    implicitSize: 22
                }
                MaterialSymbol {
                    visible: !nearRow.modelData.pairing
                    text: page.deviceIcon(nearRow.modelData)
                    iconSize: 20
                    color: Appearance.colors.colSubtext
                }
                SettingsButton { // an action is a button (was plain primary text)
                    visible: !nearRow.modelData.pairing
                    label: Translation.tr("Pair")
                    onClicked: nearRow.clicked()
                }
            }
        }
    }

    SettingsDialog { // Remove asks first
        id: confirmRemove
        property var device: null
        function ask(d) { confirmRemove.device = d; confirmRemove.open(); }
        title: Translation.tr("Remove %1?").arg(confirmRemove.device?.name ?? "")
        description: Translation.tr("The device will be forgotten. To use it again you will have to pair it again.")
        buttons: [
            Item { Layout.fillWidth: true },
            SettingsButton { label: Translation.tr("Cancel"); onClicked: confirmRemove.close() },
            SettingsButton {
                label: Translation.tr("Remove")
                destructive: true
                onClicked: {
                    confirmRemove.device?.forget();
                    confirmRemove.close();
                }
            }
        ]
    }
}
