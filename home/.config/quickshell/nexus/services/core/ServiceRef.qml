import QtQuick

/**
 * NexusOS: holds one reference on a reference-counted service (a singleton with `refCount`) while
 * `active` is true, so the service polls only while something visible needs its data.
 *   ServiceRef { service: ResourceUsage; active: root.visible }
 * Adapted from Caelestia components/misc/Ref.qml (GPL-3.0, Component.onCompleted/onDestruction
 * ref/unref) and DankMaterialShell's syncWeatherRef "held" guard (MIT), see ~/.config/nexusos/CREDITS.md.
 */
QtObject {
    id: ref
    required property var service
    property bool active: true
    property bool held: false

    function sync() {
        const want = ref.active && !!ref.service;
        if (want === ref.held) return;
        ref.held = want;
        if (want) ref.service.refCount++;
        else ref.service.refCount = Math.max(0, ref.service.refCount - 1);
    }
    onActiveChanged: ref.sync()
    Component.onCompleted: ref.sync()
    Component.onDestruction: if (ref.held && ref.service) ref.service.refCount = Math.max(0, ref.service.refCount - 1)
}
