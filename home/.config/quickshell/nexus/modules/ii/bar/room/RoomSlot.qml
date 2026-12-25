import QtQuick
import qs.modules.common.motion

// The room something in the bar takes: gone at once when others need it, back with a small movement
QtObject {
    id: root
    required property bool wanted
    property real amount: wanted ? 1 : 0 // of its width, and its opacity
    property bool ready: false
    Component.onCompleted: { root.amount = root.wanted ? 1 : 0; root.ready = true; }
    onWantedChanged: {
        come.stop();
        if (root.wanted && root.ready) { root.amount = 0; come.start(); }
        else root.amount = root.wanted ? 1 : 0;
    }
    readonly property Anim come: Anim { target: root; property: "amount"; to: 1; type: Anim.DefaultEffects }
}
