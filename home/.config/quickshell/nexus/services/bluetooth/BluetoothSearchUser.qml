import QtQuick

// Put one into a view that shows Bluetooth devices: the search runs while `active` (see BluetoothSearch.qml)
QtObject {
    id: root
    property bool active: false
    property bool makeVisible: false // other devices may see this computer meanwhile
    function tell() { if (root.active) BluetoothSearch.join(root, root.makeVisible); else BluetoothSearch.leave(root); }
    onActiveChanged: root.tell()
    onMakeVisibleChanged: root.tell()
    Component.onCompleted: root.tell()
    Component.onDestruction: BluetoothSearch.leave(root)
}
