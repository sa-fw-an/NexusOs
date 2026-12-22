import QtQuick
import qs.services.perfcount

// Put one inside a window: counts that window's swapped frames into FrameCounter while it runs.
Item {
    id: tap
    required property string name
    visible: false
    width: 0
    height: 0
    Connections {
        target: tap.Window.window
        enabled: FrameCounter.running
        function onFrameSwapped() { FrameCounter.hit(tap.name + " " + (tap.Window.window?.screen?.name ?? "")); }
    }
}
