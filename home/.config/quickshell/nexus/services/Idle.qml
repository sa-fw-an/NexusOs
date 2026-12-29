pragma Singleton
import qs.modules.common
import QtQuick
import Quickshell
import Quickshell.Wayland

/**
 * Keeps the computer awake on request.
 */
Singleton {
    id: root

    property alias inhibit: idleInhibitor.enabled
    inhibit: false

    Component.onCompleted: if (Persistent.ready) root.restore()
    Connections {
        target: Persistent
        function onReadyChanged() { root.restore(); }
    }
    function restore() {
        if (!Persistent.isNewHyprlandInstance)
            root.inhibit = Persistent.states.idle.inhibit;
        else
            Persistent.states.idle.inhibit = root.inhibit;
    }

    function toggleInhibit(active = null) {
        if (active !== null) {
            root.inhibit = active;
        } else {
            root.inhibit = !root.inhibit;
        }
        Persistent.states.idle.inhibit = root.inhibit;
    }

    IdleInhibitor {
        id: idleInhibitor
        window: PanelWindow {
            // Inhibitor requires a "visible" surface
            implicitWidth: 0
            implicitHeight: 0
            color: "transparent"
            anchors {
                right: true
                bottom: true
            }
            // Make it not interactable
            mask: Region {
                item: null
            }
        }
    }
}
