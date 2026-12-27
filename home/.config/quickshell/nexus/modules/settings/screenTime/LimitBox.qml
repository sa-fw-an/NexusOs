import QtQuick
import qs.services
import qs.modules.settings.components

// The daily limit of one app
SettingsComboBox {
    id: root
    required property string app
    readonly property int minutes: ScreenTime.limitOf(root.app)
    readonly property var steps: [15, 30, 45, 60, 90, 120, 180, 240, 360]
    implicitWidth: 140
    options: [{ label: Translation.tr("No limit"), value: 0 }].concat([...new Set(root.steps.concat(root.minutes > 0 ? [root.minutes] : []))].sort((a, b) => a - b)
        .map(m => ({ label: ScreenTime.duration(m * 60), value: m })))
    current: root.minutes
    onSelected: v => ScreenTime.setLimit(root.app, v)
}
