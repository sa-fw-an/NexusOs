import QtQuick
import qs
import qs.modules.common
import qs.modules.common.motion

// "Automatically hide" for a bar that a setup draws itself. The bar gives `hovered` (the pointer is on it or on its strip at
// the screen edge) and `busy` (something of it is open), and moves out of the screen by `away`.
Item {
    id: root
    visible: false
    property bool hovered: false
    property bool busy: false
    readonly property bool on: Config.options.bar.autoHide.enable
    readonly property bool out: !root.on || root.hovered || root.busy || root.superShow
    readonly property bool takesRoom: !root.on || root.out && Config.options.bar.autoHide.pushWindows
    readonly property int strip: Math.max(2, Config.options.bar.autoHide.hoverRegionWidth)
    property real away: root.out ? 0 : 1 // 1 = out of sight
    Behavior on away {
        id: move
        Anim { type: move.targetValue > 0 ? Anim.EmphasizedAccel : Anim.EmphasizedDecel }
    }

    property bool superShow: false
    Timer { id: superLater; interval: Config.options.bar.autoHide.showWhenPressingSuper.delay; onTriggered: root.superShow = true }
    Connections {
        target: GlobalStates
        enabled: root.on && Config.options.bar.autoHide.showWhenPressingSuper.enable
        function onSuperDownChanged() {
            if (GlobalStates.superDown) superLater.restart();
            else { superLater.stop(); root.superShow = false; }
        }
    }
    onOnChanged: { superLater.stop(); root.superShow = false; }
}
