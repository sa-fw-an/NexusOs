import QtQuick
import qs.modules.ii.background.widgets.kit

// Hosts one widget instance on a screen's desktop canvas. The widget (kit/DeskWidget) reads
// instanceUid / bgScreen / desktopShown / inView / preview from this parent.
Loader {
    id: loader
    required property string instanceUid
    required property string instanceType
    required property var bgScreen
    property bool desktopShown: true
    property bool inView: desktopShown // the windows leave enough of it free
    // window offset of the host surface (layer/WidgetLayer.qml): screen = window-local + offset
    property real hostOffsetX: 0
    property real hostOffsetY: 0
    readonly property bool preview: false
    readonly property var previewConfig: null

    sourceComponent: WidgetRegistry.entry(instanceType)?.component ?? null
    opacity: status === Loader.Ready ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Kit.med; easing.type: Easing.OutCubic } }
}
