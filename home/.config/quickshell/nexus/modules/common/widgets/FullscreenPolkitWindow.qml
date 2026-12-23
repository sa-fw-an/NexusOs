pragma ComponentBehavior: Bound
import qs
import qs.services
import qs.services.core
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.common.panelmotion
import QtQuick
import Quickshell
import Quickshell.Wayland

Scope {
    id: root
    required property Component contentComponent
    
    // (caelestia modules/session/Wrapper.qml): kept loaded while the dialog plays its exit; input
    // passes through meanwhile. One flag, set by a request and cleared only when the exit has played
    property bool loaded: PolkitService.active
    Connections {
        target: PolkitService
        function onActiveChanged() { if (PolkitService.active) root.loaded = true; }
    }
    Loader {
        active: root.loaded
        sourceComponent: Variants {
            model: Screens.screens // NexusOS: no FALLBACK/zero-size screens (quickshell#919)
            delegate: PanelWindow {
                id: panelWindow
                required property var modelData
                screen: modelData
                
                anchors {
                    top: true
                    left: true
                    right: true
                    bottom: true
                }

                color: "transparent"
                WlrLayershell.namespace: "quickshell:polkit"
                WlrLayershell.keyboardFocus: PolkitService.active ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
                mask: PolkitService.active ? null : passThrough
                Region { id: passThrough }
                WlrLayershell.layer: WlrLayer.Overlay
                exclusionMode: ExclusionMode.Ignore

                PanelMotion {
                    id: motion
                    wanted: PolkitService.active
                    onClosed: if (!PolkitService.active) root.loaded = false
                }
                Loader {
                    anchors.fill: parent
                    sourceComponent: root.contentComponent
                }
            }
        }
    }
}
