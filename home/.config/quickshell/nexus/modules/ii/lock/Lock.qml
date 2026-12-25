import qs.modules.common.panels.lock

// The windows stay where they are: Hyprland draws none of them behind the lock (misc:session_lock_xray is off).
LockScreen {
    id: root

    lockSurface: LockSurface {
        context: root.context
    }
}
