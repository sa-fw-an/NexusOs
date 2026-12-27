// From iNiR by snowarch (https://github.com/snowarch/inir), GPL-3.0-only
// (families/iris/widgets/IrisVitalsFace.qml).
import QtQuick
import qs.services
import qs.services.core
import ".."

Face {
    id: root
    ServiceRef { service: ResourceUsage; active: root.live }
    function trend(list) { // its own recent range, at least a tenth of the scale: a steady load is a calm line
        const v = Array.from(list ?? []).slice(-40);
        if (v.length < 2) return [];
        const lo = Math.min(...v), hi = Math.max(...v), span = Math.max(0.1, hi - lo), base = (lo + hi - span) / 2;
        return v.map(x => 0.06 + 0.88 * (x - base) / span);
    }
    readonly property var rest: [
        { name: Translation.tr("Memory"), text: Math.round(ResourceUsage.memoryUsedPercentage * 100), known: ResourceUsage.ready, history: ResourceUsage.memoryUsageHistory, high: ResourceUsage.memoryUsedPercentage > 0.85 },
        { name: Translation.tr("Swap"), text: Math.round(ResourceUsage.swapUsedPercentage * 100), known: ResourceUsage.ready, history: ResourceUsage.swapUsageHistory, high: ResourceUsage.swapUsedPercentage > 0.85 }
    ]
    readonly property color tone: ResourceUsage.cpuUsage > 0.85 ? look.danger : look.accent
    Row {
        id: head
        spacing: 6
        Symbol { look: root.look; text: "memory"; size: 16; fill: 1; color: root.look.accent; anchors.verticalCenter: parent.verticalCenter }
        Label { look: root.look; text: Translation.tr("Processor"); font.weight: Font.DemiBold }
    }
    Row {
        id: figure
        y: head.height - 1
        spacing: 3
        Label { id: big; look: root.look; text: ResourceUsage.cpuReady ? Math.round(ResourceUsage.cpuUsage * 100) : "--"; size: 38; font.letterSpacing: -1 }
        Label { look: root.look; anchors.baseline: big.baseline; text: "%"; size: 15; color: root.look.second; font.weight: Font.DemiBold }
    }
    Rectangle { x: area.x; y: area.y + area.height - 1; width: area.width; height: 1; color: root.look.hairline }
    Area {
        id: area
        look: root.look
        tint: root.tone
        y: figure.y + figure.height + 2
        width: root.medium ? parent.width * 0.47 : parent.width
        height: root.large ? 96 : parent.height - y - (root.small ? 24 : 0)
        levels: root.trend(ResourceUsage.cpuUsageHistory)
    }
    Column {
        visible: !root.small
        x: root.large ? 0 : parent.width * 0.53
        width: parent.width - x
        y: root.large ? area.y + area.height + 14 : 36
        spacing: root.large ? 10 : 4
        Repeater {
            model: root.rest
            Column {
                id: row
                required property var modelData
                required property int index
                width: parent.width
                spacing: root.large ? 10 : 4
                Rectangle { visible: row.index > 0 || root.large; width: parent.width; height: 1; color: root.look.hairline }
                Item {
                    width: parent.width
                    height: root.large ? 36 : 22
                    Label { look: root.look; anchors.verticalCenter: parent.verticalCenter; text: row.modelData.name; size: 13; color: root.look.second }
                    Area { visible: root.large; look: root.look; x: 90; width: parent.width - 160; height: parent.height; levels: root.large ? root.trend(row.modelData.history) : [] }
                    Label { id: unit; look: root.look; anchors { right: parent.right; baseline: value.baseline } text: "%"; size: 11.5; color: root.look.second }
                    Label { id: value; look: root.look; anchors { right: unit.left; rightMargin: 2; verticalCenter: parent.verticalCenter } text: row.modelData.known ? row.modelData.text : "--"; size: 16; color: row.modelData.high ? root.look.danger : root.look.ink }
                }
            }
        }
    }
    Label {
        visible: root.small
        look: root.look
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        text: Translation.tr("Memory %1").arg(ResourceUsage.memoryText)
        size: 12
        color: root.look.second
    }
}
