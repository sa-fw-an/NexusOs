pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common.store

// What the cards of this setup remember
Singleton {
    id: root
    property alias zones: data.zones
    property alias left: data.left
    property alias end: data.end
    SafeStore {
        label: "clock card"
        path: `${Quickshell.env("XDG_STATE_HOME") || Quickshell.env("HOME") + "/.local/state"}/nexusos/setup-cosy.json`
        JsonAdapter {
            id: data
            property list<string> zones: ["Asia/Tokyo", "Europe/London", "America/New_York", "Australia/Sydney"]
            property real left: 0 // s, of a paused countdown
            property real end: 0 // ms since 1970 while it runs, else 0
        }
    }
}
