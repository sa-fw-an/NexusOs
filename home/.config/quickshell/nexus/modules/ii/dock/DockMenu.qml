pragma ComponentBehavior: Bound
import qs.modules.common.menu
import qs.modules.common.motion
import qs.modules.common.widgets
import QtQuick
import QtQuick.Controls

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
        flick.contentY = 0;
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

    // grows out of the icon it belongs to: a hint of scale from the point above it
    property real grow: open ? 1 : 0.94
    Behavior on grow { id: growMove; Anim { type: Anim.EmphasizedDecel; baseDuration: growMove.targetValue === 1 ? 180 : 110 } }
    transform: Scale { origin.x: menu.anchorX - menu.x; origin.y: menu.height; xScale: menu.grow; yScale: menu.grow }

    opacity: open ? 1 : 0
    visible: opacity > 0
    Behavior on opacity {
        id: fade
        Anim { type: Anim.FastEffects; baseDuration: fade.targetValue === 1 ? 150 : 110 }
    }

    MenuSurface {
        id: surface
        width: list.width + padding * 2
        height: flick.height + padding * 2

        Flickable { // a long list (many windows and desktops) scrolls: the dock's surface ends above it
            id: flick
            x: surface.padding
            y: surface.padding
            width: list.width
            height: Math.min(list.height, Math.max(100, menu.bottomY - 8 - surface.padding * 2))
            contentHeight: list.height
            interactive: contentHeight > height
            clip: interactive
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: StyledScrollBar {}

            MenuList {
                id: list
                width: implicitWidth
                height: implicitHeight
                entries: menu.entries
                onCurrentChanged: {
                    if (!current) return;
                    const top = current.mapToItem(list, 0, 0).y;
                    flick.contentY = Math.max(top + current.height - flick.height, Math.min(top, flick.contentY));
                }
                onTriggered: index => {
                    const e = menu.entries[index];
                    menu.close();
                    e?.action?.();
                }
            }
        }
    }
}
