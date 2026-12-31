import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets

// Dropdown for rows: options [{ label, value }], shows current, emits selected(value).
StyledComboBox {
    id: root
    property var options: []
    property var current
    signal selected(var value)

    Layout.fillWidth: false
    implicitWidth: Appearance.sizes.fieldWidth
    implicitHeight: 36
    buttonRadius: Appearance.rounding.verysmall
    colBackground: Appearance.colors.colLayer1
    outlined: true
    model: root.options.map(o => ({ label: o.label, value: o.value, icon: o.icon ?? "" }))
    textRole: "label"
    valueRole: "value"
    function indexNow() { return root.options.findIndex(o => JSON.stringify(o.value) === JSON.stringify(root.current)); }
    currentIndex: root.indexNow()
    displayText: currentIndex >= 0 ? root.options[currentIndex].label : "Choose…"
    onActivated: index => { root.selected(root.options[index].value); settle.restart(); }
    Timer { id: settle; interval: 3000; onTriggered: root.currentIndex = Qt.binding(root.indexNow) } // a choice that was refused goes back to what is set
}
