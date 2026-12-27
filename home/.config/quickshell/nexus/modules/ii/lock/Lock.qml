import QtQuick
import qs.services
import qs.modules.common
import qs.modules.common.panels.lock

// The windows stay where they are: Hyprland draws none of them behind the lock (misc:session_lock_xray is off).
LockScreen {
    id: root

    lockSurface: LockSurface {
        context: root.context
    }

    // The setup's lock face is read and compiled ahead: the lock screen comes as fast with it as without.
    readonly property string face: Config.ready && Config.options.lock.face !== "standard" && !Setups.switching ? Setups.lockFace : ""
    property Component ready: null
    onFaceChanged: root.ready = root.face !== "" ? Qt.createComponent(root.face, Component.Asynchronous, root) : null
}
