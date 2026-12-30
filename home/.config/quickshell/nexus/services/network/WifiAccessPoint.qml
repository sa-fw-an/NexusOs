import QtQuick
import "NetworkState.js" as State

QtObject {
    required property var lastIpcObject
    readonly property string ssid: lastIpcObject.ssid
    readonly property string bssid: lastIpcObject.bssid
    property int strength // set by services/Network.qml: live for the connected network
    readonly property int frequency: lastIpcObject.frequency
    property bool active: false
    readonly property string security: lastIpcObject.security
    readonly property bool isSecure: security.length > 0 && !/^OWE(-TM)?$/.test(security.trim()) // needs a password; OWE (Enhanced Open) has none
    readonly property string icon: State.signalIcon(strength) // the same bars as the sign in the bar

    property bool askingPassword: false
    property double seenAt: Date.now() // the last scan that had it
}
