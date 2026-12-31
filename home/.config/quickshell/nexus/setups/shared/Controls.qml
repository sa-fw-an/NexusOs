import QtQuick
import Quickshell
import Quickshell.Bluetooth
import qs.services
import qs.services.dashboard

// What the quick controls of a setup switch.
QtObject {
    id: root
    property var screen: null
    readonly property var monitor: Brightness.getMonitorForScreen(root.screen)
    readonly property var sound: Audio.sink?.audio ?? null
    readonly property real volume: sound?.volume ?? 0 // over 1 with over-amplification
    readonly property bool muted: sound?.muted ?? true
    readonly property string volumeIcon: muted || volume <= 0 ? "volume_off" : volume < 0.34 ? "volume_mute" : volume < 0.67 ? "volume_down" : "volume_up"
    function pick(kind) { Dashboard.show(root.screen?.name ?? "", "overview"); Dashboard.pickerRequest = kind; } // the list of networks or devices
    function word(on) { return on ? Translation.tr("On") : Translation.tr("Off"); }
    readonly property var list: [
        { icon: Network.ethernet ? "lan" : Network.materialSymbol, name: Network.ethernet ? Translation.tr("Ethernet") : Translation.tr("Wi-Fi"),
          state: Network.offAsked ? Translation.tr("Press again to turn off") : Network.noInternet ? Translation.tr("No internet") : Network.ethernet ? Translation.tr("Connected") : Network.wifiName || (Network.wifiEnabled ? Translation.tr("Not connected") : root.word(false)),
          on: Network.ethernet || Network.wifiEnabled, go: () => Network.toggleWifi(), more: () => root.pick("wifi") },
        { icon: BluetoothStatus.connected ? "bluetooth_connected" : BluetoothStatus.enabled ? "bluetooth" : "bluetooth_disabled", name: Translation.tr("Bluetooth"),
          state: BluetoothStatus.firstActiveDevice?.name ?? root.word(BluetoothStatus.enabled), on: BluetoothStatus.enabled, ready: BluetoothStatus.available,
          go: () => { if (Bluetooth.defaultAdapter) Bluetooth.defaultAdapter.enabled = !Bluetooth.defaultAdapter.enabled; }, more: () => root.pick("bt") },
        { icon: Notifications.silent ? "do_not_disturb_on" : "do_not_disturb_off", name: Translation.tr("Do not disturb"), state: root.word(Notifications.silent), on: Notifications.silent,
          go: () => Notifications.silent = !Notifications.silent },
        { icon: "nightlight", name: Translation.tr("Night light"), state: root.word(Hyprsunset.temperatureActive), on: Hyprsunset.temperatureActive, go: () => Hyprsunset.toggleTemperature() },
        { icon: "coffee", name: Translation.tr("Keep awake"), state: root.word(Idle.inhibit), on: Idle.inhibit, go: () => Idle.toggleInhibit() },
        { icon: Audio.mic?.muted ?? true ? "mic_off" : "mic", name: Translation.tr("Microphone"), state: root.word(!(Audio.mic?.muted ?? true)),
          on: !(Audio.mic?.muted ?? true), ready: Audio.source !== null, go: () => Audio.toggleMicMute() }
    ]
}
