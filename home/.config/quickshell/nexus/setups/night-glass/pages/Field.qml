import QtQuick
import ".."

// A line to search with.
Rectangle {
    id: root
    property alias text: input.text
    property string hint: ""
    signal accepted()
    signal down()
    height: 40
    radius: 20
    color: input.activeFocus ? Look.fillHover : Look.fill
    function take() { input.forceActiveFocus(); }
    // a key the results below had no use for: typing goes on here
    function type(event) {
        const back = event.key === Qt.Key_Backspace;
        if (!back && (event.text < " " || event.text === "\x7f" || event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) return;
        root.take();
        if (back) input.remove(input.length - 1, input.length); else input.insert(input.length, event.text);
        event.accepted = true;
    }
    Icon { x: 14; anchors.verticalCenter: parent.verticalCenter; text: "search"; size: 16; color: Look.second }
    Words { x: 40; anchors.verticalCenter: parent.verticalCenter; visible: input.text === ""; text: root.hint; color: Look.third }
    TextInput {
        id: input
        anchors { fill: parent; leftMargin: 40; rightMargin: 16 }
        verticalAlignment: TextInput.AlignVCenter
        clip: true
        color: Look.ink
        selectionColor: Look.fillDown
        selectedTextColor: Look.ink
        font.family: Look.font
        font.pixelSize: Look.px(14)
        onAccepted: root.accepted()
        Keys.onDownPressed: root.down()
        Accessible.role: Accessible.EditableText
        Accessible.name: root.hint
    }
    TapHandler { onTapped: input.forceActiveFocus() }
}
