import QtQuick
import qs.modules.common
import qs.modules.common.motion

/**
 * Enter / exit motion of a panel that is laid out at its final size: only `fade` (opacity) and `shift`
 * (1 = start offset, 0 = in place) move, never width, height or scale.
 *
 *   PanelMotion { id: motion; wanted: Foo.open; onClosed: Foo.unload() }
 *   Rectangle   { opacity: motion.fade; transform: Translate { y: -16 * motion.shift } }
 *
 * - put it inside the panel's window. Its first frame already shows the panel, faint and a little off its place: a new window
 *   takes about 100 ms from the key to that frame, and the answer should not wait for a second one. The movement goes on from
 *   there after that frame, so building the content does not eat its start (a timer starts it anyway if no frame comes: screen off)
 * - `mapped` is true from the moment the panel is wanted until its exit has played; `closed()` fires then
 * - asking for the opposite at any point turns round from where the panel is
 * - Reduce motion: no shift, a short linear fade
 *
 * Pattern: caelestia-dots/shell modules/dashboard/Wrapper.qml (final size, offset + opacity) and
 * modules/session/Wrapper.qml (`active: shouldBeActive || visible`). Provenance: ~/.config/nexusos/CREDITS.md.
 */
Item {
    id: root
    property bool wanted: false
    property int enterMs: 220
    property int exitMs: 150
    readonly property real idle: 0.004 // drawn but not visible: uploads textures and glyphs before the entrance
    readonly property real firstFade: 0.3
    property real fade: root.idle
    property real shift: 1
    property bool mapped: false
    signal closed()

    visible: false
    width: 0
    height: 0

    property bool waiting: false
    function open() {
        closeTimer.stop();
        exitAnim.stop();
        const fresh = !root.mapped;
        root.mapped = true;
        if (fresh) {
            root.fade = root.firstFade;
            root.shift = Appearance.reduceMotion ? 0 : 0.8;
            root.waiting = true;
        } else if (!root.waiting) enterAnim.restart();
    }
    function close() {
        if (!root.mapped) return;
        root.waiting = false;
        enterAnim.stop();
        exitAnim.restart();
        closeTimer.restart();
    }
    // unload at once, no exit (screen locked)
    function drop() {
        root.waiting = false;
        enterAnim.stop();
        exitAnim.stop();
        closeTimer.stop();
        root.fade = root.idle;
        root.mapped = false;
    }
    function begin() {
        if (!root.waiting) return;
        root.waiting = false;
        enterAnim.restart();
    }
    onWantedChanged: root.wanted ? root.open() : root.close()

    Connections {
        target: root.Window.window
        enabled: root.waiting
        function onFrameSwapped() { root.begin(); }
    }
    Timer {
        running: root.waiting
        interval: 150
        onTriggered: root.begin()
    }
    Timer { // not the animation's end: that never comes while no window is drawn
        id: closeTimer
        interval: Appearance.animation.motion.effect(root.exitMs) + 34
        onTriggered: {
            exitAnim.stop();
            root.fade = root.idle;
            root.shift = 1;
            root.mapped = false;
            root.closed();
        }
    }
    ParallelAnimation {
        id: enterAnim
        Anim { target: root; property: "fade"; to: 1; type: Anim.DefaultEffects; baseDuration: Math.round(root.enterMs * 0.8) }
        Anim { target: root; property: "shift"; to: 0; type: Anim.StandardSmall; baseDuration: root.enterMs; curve: Appearance.animationCurves.expressiveEffects }
    }
    ParallelAnimation {
        id: exitAnim
        Anim { target: root; property: "fade"; to: 0; type: Anim.DefaultEffects; baseDuration: root.exitMs; curve: [0.3, 0.3, 0.7, 1, 1, 1] }
        Anim { target: root; property: "shift"; to: Appearance.reduceMotion ? 0 : 1; type: Anim.EmphasizedAccel; baseDuration: root.exitMs }
    }
}
