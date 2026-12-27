import QtQuick

// Counts itself in `service[key]` while it is active: the service works only while something on screen needs it.
QtObject {
    id: root
    required property var service
    property string key: "users"
    property bool active: true
    property bool held: false
    function sync(): void {
        if (root.active === root.held || !root.service) return;
        root.held = root.active;
        root.service[root.key] += root.held ? 1 : -1;
    }
    onActiveChanged: root.sync()
    Component.onCompleted: root.sync()
    Component.onDestruction: if (root.held) root.service[root.key] -= 1
}
