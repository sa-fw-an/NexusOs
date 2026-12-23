pragma Singleton
import QtQuick
QtObject {
    property bool dpms: true
    property int refreshes: 0
    property var monitors: ({ values: [{ name: "eDP-1", lastIpcObject: { disabled: false, dpmsStatus: dpms } }] })
    function refreshMonitors() { refreshes++; }
}
