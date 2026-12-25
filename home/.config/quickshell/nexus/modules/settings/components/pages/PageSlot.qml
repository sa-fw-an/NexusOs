import QtQuick

// One of the two places a Settings page is built in (SettingsApp): built hidden, shown when the old page is gone.
Loader {
    id: slot
    property bool current: false
    property bool now: false // finish building at once instead of in small steps
    asynchronous: !slot.now
    signal finished // loaded, or failed to
    anchors.fill: parent
    opacity: 0
    visible: opacity > 0 || status === Loader.Loading
    enabled: slot.current
    onStatusChanged: if (status === Loader.Ready || status === Loader.Error) slot.finished()
}
