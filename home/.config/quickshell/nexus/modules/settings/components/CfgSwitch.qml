import QtQuick
import qs.modules.common
import "cfg.js" as Cfg

// Switch row bound to a Config.options path
SettingsSwitchRow {
    property string path
    property bool invert: false
    checked: invert ? !Cfg.get(Config.options, path) : !!Cfg.get(Config.options, path)
    onToggled: v => Cfg.set(Config.options, path, invert ? !v : v)
}
