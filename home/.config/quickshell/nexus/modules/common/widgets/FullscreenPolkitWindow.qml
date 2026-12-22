pragma ComponentBehavior: Bound
import qs
import qs.services
import qs.services.core
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import Quickshell
import Quickshell.Wayland

Scope {
    id: root
    required property Component contentComponent
    
    // (caelestia modules/session/Wrapper.qml): kept loaded while the dialog plays its exit; input
    // passes through meanwhile (the content reads `PolkitService.active` to play enter / exit)
    property bool closing: false
    Connections {
        target: PolkitService
        function onActiveChanged() {
            if (!PolkitService.active && !Appearance.reduceMotion) { root.closing = true; closeTimer.restart(); }
            else { closeTimer.stop(); root.closing = false; }
        }
    }
    Timer { id: closeTimer; interval: Appearance.animation.motion.scaled(Appearance.animation.motion.exit) + 30; onTriggered: root.closing = false }
    Loader {
        active: PolkitService.active || root.closing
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

                Loader {
                    anchors.fill: parent
                    sourceComponent: root.contentComponent
                }
            }
        }
    }
}
