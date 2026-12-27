pragma Singleton
import QtQuick
import qs.services as Nexus

QtObject {
    id: root
    readonly property var dimmable: Nexus.Brightness.monitors.filter(m => m?.available)
    readonly property var monitor: root.dimmable.find(m => m.internal) ?? root.dimmable[0] ?? null
    readonly property bool available: root.monitor !== null
    readonly property int percent: root.available ? Math.round(root.monitor.brightness * 100) : 0
    readonly property string icon: root.iconFor(root.percent)
    function iconFor(percent: int): string { return percent < 34 ? "󰃞" : percent < 67 ? "󰃟" : "󰃠" }
    function setPercent(percent: real): void { root.monitor?.setBrightness(Math.max(1, Math.min(100, percent)) / 100) }
}
