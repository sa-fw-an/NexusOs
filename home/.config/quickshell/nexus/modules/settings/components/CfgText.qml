import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets
import "cfg.js" as Cfg

// Row with a text field bound to a Config.options path (saved when editing finishes)
SettingsRow {
    id: root
    property string path
    property string placeholder: ""
    property bool wide: false
    property real fieldWidth: 260
    property bool multiline: false
    showBelow: wide
    SettingsTextField {
        visible: !root.wide
        implicitWidth: root.fieldWidth
        placeholderText: root.placeholder
        text: Cfg.get(Config.options, root.path) ?? ""
        onEditingFinished: Cfg.set(Config.options, root.path, text)
    }
    belowContent: SettingsTextField {
        visible: root.wide
        Layout.fillWidth: true
        placeholderText: root.placeholder
        text: Cfg.get(Config.options, root.path) ?? ""
        onEditingFinished: Cfg.set(Config.options, root.path, text)
    }
}
