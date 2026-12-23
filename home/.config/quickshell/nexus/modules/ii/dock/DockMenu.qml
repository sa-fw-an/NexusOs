pragma ComponentBehavior: Bound
import qs.modules.common
import qs.modules.common.menu
import qs.modules.common.motion
import QtQuick

/**
 * Dock context menu: the shared shell menu (modules/common/menu), drawn inside the dock surface.
 * entries: [{ text, action, icon?, enabled?, checked? } | { separator: true }]
 */
Item {
    id: menu
    property bool open: false
    property var entries: []
    property real anchorX: 0
    property real bottomY: 0

    function show(items, ax, by) {
        // no separator first, last or twice in a row (an app without a .desktop entry has no middle group)
        const kept = items.filter((e, i) => !e.separator || (i > 0 && !items[i - 1].separator && i < items.length - 1));
        if (kept.length === 0) return;
        entries = kept;
        list.current = null;
        anchorX = ax;
        bottomY = by;
        open = true;
        list.forceActiveFocus();
    }
    function close() {
        open = false;
    }

    width: surface.width
    height: surface.height
    x: Math.round(Math.max(8, Math.min((parent?.width ?? 0) - width - 8, anchorX - width / 2)))
    y: Math.round(bottomY - height)
    Keys.onEscapePressed: close()

    opacity: open ? 1 : 0
    visible: opacity > 0
    Behavior on opacity {
        Anim { type: Anim.FastEffects; baseDuration: menu.open ? 150 : 110 }
    }

    MenuSurface {
        id: surface
        width: list.width + padding * 2
        height: list.implicitHeight + padding * 2

        MenuList {
            id: list
            x: surface.padding
            y: surface.padding
            width: implicitWidth
            height: implicitHeight
            entries: menu.entries
            onTriggered: index => {
                const e = menu.entries[index];
                menu.close();
                e?.action?.();
            }
        }
    }
}
