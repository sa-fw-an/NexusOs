pragma ComponentBehavior: Bound
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.widgets.surface
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth

// Your devices and the ones nearby, as Settings rows: connect, disconnect (second press) and pair, the way
// Settings > Bluetooth does it. It searches only while it is on screen.
ColumnLayout {
    id: root
    property var adapter: Bluetooth.defaultAdapter       // replaced by made-up ones in tests
    property var devices: Bluetooth.devices.values
    readonly property bool on: root.adapter?.enabled ?? false
    readonly property var mine: root.devices.filter(d => d.paired || d.connected).sort((a, b) => (b.connected ? 1 : 0) - (a.connected ? 1 : 0) || BluetoothStatus.sortFunction(a, b))
    readonly property var nearby: root.devices.filter(d => !d.paired && !d.connected && !/^([0-9A-Fa-f]{2}[-:]){5}[0-9A-Fa-f]{2}$/.test(d.name)).sort(BluetoothStatus.sortFunction)
    property string armed: ""
    property var errors: ({}) // address -> what went wrong
    property bool started: false
    spacing: 0
    Timer { id: disarm; interval: 5000; onTriggered: root.armed = "" }
    function fail(d, text) { root.errors = Object.assign({}, root.errors, { [d.address]: text }); }
    function search() { if (root.on && !root.adapter.discovering) { root.adapter.discovering = true; root.started = true; } }
    onOnChanged: root.search()
    Component.onCompleted: root.search()
    Component.onDestruction: if (root.started && root.adapter?.discovering) root.adapter.discovering = false

    Repeater {
        model: [{ title: Translation.tr("Your devices"), mine: true }, { title: Translation.tr("Nearby"), mine: false }]
        delegate: ColumnLayout {
            id: part
            required property var modelData
            readonly property var list: part.modelData.mine ? root.mine : root.nearby
            Layout.fillWidth: true
            visible: root.on && (part.list.length > 0 || !part.modelData.mine)
            spacing: 0
            StyledText {
                Layout.fillWidth: true
                Layout.preferredHeight: 36
                Layout.leftMargin: Appearance.spacing.xs
                verticalAlignment: Text.AlignVCenter
                text: part.modelData.title
                font.pixelSize: Appearance.font.pixelSize.smallie
                font.weight: Font.Medium
                color: Appearance.colors.colOnLayer1
            }
            Card {
                Layout.fillWidth: true
                implicitHeight: rows.implicitHeight
                ColumnLayout {
                    id: rows
                    width: parent.width
                    spacing: 0
                    SettingsRow {
                        visible: part.list.length === 0
                        minHeight: 52
                        subtitle: (root.adapter?.discovering ?? false) ? Translation.tr("Searching… Put the device in pairing mode.") : Translation.tr("No devices found")
                    }
                    Repeater {
                        model: ScriptModel { values: part.list }
                        delegate: SettingsRow {
                            id: row
                            required property var modelData
                            readonly property var d: row.modelData
                            readonly property string error: root.errors[row.d.address] ?? ""
                            readonly property bool armedHere: root.armed === row.d.address
                            readonly property bool busy: row.d.pairing || row.d.state === BluetoothDeviceState.Connecting || row.d.state === BluetoothDeviceState.Disconnecting
                            property bool wasPairing: false
                            property bool wasConnecting: false
                            minHeight: 52
                            wrapTitle: true
                            clickable: true
                            icon: Icons.getBluetoothDeviceMaterialSymbol(row.d.icon || "")
                            iconColor: row.d.connected ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer1
                            subtitleColor: row.armedHere || row.error !== "" ? Appearance.colors.colError : row.d.connected ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
                            title: row.d.name || row.d.deviceName || row.d.address
                            subtitle: row.d.pairing ? Translation.tr("Pairing…")
                                : row.d.state === BluetoothDeviceState.Connecting ? Translation.tr("Connecting…")
                                : row.d.state === BluetoothDeviceState.Disconnecting ? Translation.tr("Disconnecting…")
                                : row.armedHere ? Translation.tr("Press again to disconnect")
                                : row.error !== "" ? row.error
                                : row.d.connected ? (BluetoothStatus.batteryOf(row.d) > 0 ? Translation.tr("Connected · Battery %1%").arg(BluetoothStatus.batteryOf(row.d)) : Translation.tr("Connected")) : ""
                            onClicked: {
                                if (row.busy) return;
                                if (row.d.connected && !row.armedHere) { root.armed = row.d.address; disarm.restart(); return; }
                                root.armed = "";
                                root.fail(row.d, "");
                                if (row.d.connected) row.d.disconnect();
                                else if (row.d.paired) row.d.connect();
                                else { row.d.trusted = true; row.d.pair(); }
                            }
                            Connections {
                                target: row.d
                                function onPairingChanged() {
                                    if (row.d.pairing) row.wasPairing = true;
                                    else if (row.wasPairing) {
                                        row.wasPairing = false;
                                        if (!row.d.paired) root.fail(row.d, Translation.tr("Couldn't pair. Press to try again."));
                                    }
                                }
                                function onStateChanged() {
                                    if (row.d.state === BluetoothDeviceState.Connecting) row.wasConnecting = true;
                                    else if (row.d.state === BluetoothDeviceState.Connected) row.wasConnecting = false;
                                    else if (row.d.state === BluetoothDeviceState.Disconnected && row.wasConnecting) {
                                        row.wasConnecting = false;
                                        root.fail(row.d, Translation.tr("Couldn't connect. Is it on and in range?"));
                                    }
                                }
                            }
                            MaterialLoadingIndicator { visible: row.busy; loading: visible; implicitSize: 22 }
                            MaterialSymbol { visible: !row.busy && row.d.connected; text: "check"; iconSize: 18; color: Appearance.colors.colPrimary }
                            StyledText {
                                visible: !row.busy && !row.d.paired && !row.d.connected
                                text: Translation.tr("Pair")
                                font.pixelSize: Appearance.font.pixelSize.smallie
                                color: Appearance.colors.colPrimary
                            }
                        }
                    }
                }
            }
        }
    }
}
