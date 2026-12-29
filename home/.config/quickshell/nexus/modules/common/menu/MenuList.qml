import QtQuick

// A shell menu from a plain list. Entry kinds:
//   { text, icon?, image?, checked?, enabled? , ... }  |  { separator: true }  |  { header: "Text", small? }
// The parent runs the entry in onTriggered(index).
MenuColumn {
    id: root
    property var entries: []
    signal triggered(index: int)
    onEntriesChanged: root.current = null

    Repeater {
        model: root.entries
        delegate: MenuRow {
            required property var modelData
            required property int index
            separator: modelData.separator === true
            header: modelData.header !== undefined
            smallHeader: header && modelData.small === true
            text: modelData.header ?? modelData.text ?? ""
            icon: modelData.icon ?? ""
            image: modelData.image ?? ""
            checked: modelData.checked === true
            enabled: modelData.enabled ?? true
            onActivated: root.triggered(index)
        }
    }
}
