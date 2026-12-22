import QtQuick
import qs.modules.common
import "cfg.js" as Cfg

// Row with a dropdown bound to a Config.options path
SettingsRow {
    id: root
    property string path
    property var options: []
    property real comboWidth: Appearance.sizes.fieldWidth
    SettingsComboBox {
        implicitWidth: root.comboWidth
        options: root.options
        current: Cfg.get(Config.options, root.path)
        onSelected: v => Cfg.set(Config.options, root.path, v)
    }
}
