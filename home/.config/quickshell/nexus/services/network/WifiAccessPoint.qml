import QtQuick

QtObject {
    required property var lastIpcObject
    readonly property string ssid: lastIpcObject.ssid
    readonly property string bssid: lastIpcObject.bssid
    property int strength // set by services/Network.qml: live for the connected network
    readonly property int frequency: lastIpcObject.frequency
    property bool active: false
    readonly property string security: lastIpcObject.security
    readonly property bool isSecure: security.length > 0

    property bool askingPassword: false
}
