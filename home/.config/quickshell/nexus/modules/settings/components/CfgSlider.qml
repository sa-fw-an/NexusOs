import QtQuick
import qs.modules.common
import qs.modules.common.widgets
import "cfg.js" as Cfg

// Slider row bound to a Config.options path. `factor` converts stored values (e.g. 0.18) to shown ones (18%).
SettingsSliderRow {
    id: root
    property string path
    property real factor: 1
    property string unit: ""
    readonly property real stored: Cfg.get(Config.options, path) ?? 0
    value: stored * factor
    formatValue: v => `${Math.round(v)}${unit}`
    onMoved: v => Cfg.set(Config.options, path, stepSize >= 1 && factor === 1 ? Math.round(v) : Math.round(v / factor * 1000) / 1000)
    control: StyledText {
        text: root.formatValue(root.stored * root.factor)
        font.pixelSize: Appearance.font.pixelSize.smallie
        color: Appearance.colors.colSubtext
    }
}
