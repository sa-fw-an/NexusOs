pragma Singleton
import QtQuick
import Quickshell

/**
 * The on-screen keyboard's buttons in the bars, one per screen. A click outside Spotlight closes Spotlight and goes no further;
 * the one on this button has to arrive, so Spotlight (another program) asks for the places when it opens.
 */
Singleton {
    id: root
    property list<var> buttons: []

    function add(button) { root.buttons.push(button); }
    function remove(button) {
        const i = root.buttons.indexOf(button);
        if (i !== -1) root.buttons.splice(i, 1);
    }
    // JSON: [{ screen, x, y, width, height }] in logical pixels of the screen; without those that are out of sight
    function places(): string {
        const out = [];
        for (const b of root.buttons) {
            const win = b?.QsWindow?.window, s = win?.screen;
            if (!s || !b.visible || !win.visible) continue;
            const p = b.QsWindow.mapFromItem(b, 0, 0), y = p.y + (win.anchors.top ? 0 : s.height - win.height); // the bar is as wide as the screen
            if (y < 0 || y + b.height > s.height) continue; // the bar is hidden
            out.push({ screen: s.name, x: Math.floor(p.x), y: Math.floor(y), width: Math.ceil(b.width) + 1, height: Math.ceil(b.height) + 1 });
        }
        return JSON.stringify(out);
    }
}
