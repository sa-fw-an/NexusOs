import QtQuick
import qs.modules.common

// A MouseArea that the keyboard reaches too: Tab stops here, Space or Enter clicks, a ring shows where you are.
// In a list or grid set `stop: false`; the view takes the focus and calls press() on its current item.
MouseArea {
    id: root
    property string label: ""
    property bool stop: true
    property bool ring: root.activeFocus
    property real ringRadius: parent?.radius ?? 0
    Accessible.role: Accessible.Button
    Accessible.name: root.label
    Accessible.focusable: true
    Accessible.onPressAction: root.press()
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    activeFocusOnTab: root.stop
    function press() { if (root.enabled) root.clicked(null); }
    Keys.onPressed: event => {
        if (event.key !== Qt.Key_Space && event.key !== Qt.Key_Return && event.key !== Qt.Key_Enter) return;
        root.press();
        event.accepted = true;
    }
    Rectangle {
        anchors.fill: parent
        z: 10
        visible: root.ring
        color: "transparent"
        radius: root.ringRadius
        border.width: 2
        border.color: Appearance.colors.colFocus
    }
}
