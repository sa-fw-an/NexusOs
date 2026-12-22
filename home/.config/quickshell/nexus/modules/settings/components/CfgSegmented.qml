import QtQuick
import qs.modules.common
import "cfg.js" as Cfg

// Row with a segmented control bound to a Config.options path
SettingsRow {
    id: root
    property string path
    property var options: []
    SettingsSegmented {
        options: root.options
        currentValue: Cfg.get(Config.options, root.path)
        onSelected: v => Cfg.set(Config.options, root.path, v)
    }
}
