import QtQuick
import qs
import qs.modules.common

// A bar that hides comes out while Super is held (bar.autoHide.showWhenPressingSuper)
Item {
    id: root
    readonly property var how: Config.options.bar.autoHide.showWhenPressingSuper
    property bool superHeld: false
    Timer { id: wait; interval: root.how.delay ?? 100; onTriggered: root.superHeld = true }
    Connections {
        target: GlobalStates
        function onSuperDownChanged() {
            if (!root.how.enable) return;
            if (GlobalStates.superDown) return wait.restart();
            wait.stop();
            root.superHeld = false;
        }
    }
}
