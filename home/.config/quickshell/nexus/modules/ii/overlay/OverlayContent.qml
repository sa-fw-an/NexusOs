import QtQuick
import Quickshell
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets.widgetCanvas

Item {
    id: root
    focus: true
    readonly property bool usePasswordChars: !PolkitService.flow?.responseVisible ?? true

    Keys.onPressed: (event) => { // Esc to close
        if (event.key === Qt.Key_Escape) {
            GlobalStates.overlayOpen = false;
        }
    }

    // the dimming, the bar and the widgets come and go as one (panelmotion/PanelMotion.qml); a pinned widget stays as it is
    property real fade: 1
    property real shift: 0
    scale: Config.options.overlay.openingZoomAnimation ? 1 + 0.04 * root.shift : 1

    Rectangle {
        id: bg
        anchors.fill: parent
        color: Appearance.colors.colScrim
        visible: Config.options.overlay.darkenScreen && opacity > 0
        opacity: root.fade
    }

    WidgetCanvas {
        anchors.fill: parent
        onClicked: GlobalStates.overlayOpen = false

        OverlayTaskbar {
            opacity: root.fade
            anchors {
                horizontalCenter: parent.horizontalCenter
                top: parent.top
                topMargin: 50
            }
        }

        Repeater {
            model: ScriptModel {
                values: Persistent.states.overlay.open.map(identifier => {
                    return OverlayContext.availableWidgets.find(w => w.identifier === identifier);
                }).filter(w => w) // one saved by another version may be gone
                objectProp: "identifier"
            }
            delegate: OverlayWidgetDelegateChooser {}
        }
    }
}
