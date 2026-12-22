pragma ComponentBehavior: Bound
import qs
import qs.services
import qs.services.media
import qs.modules.common
import qs.modules.common.motion
import qs.modules.common.models
import qs.modules.common.widgets
import qs.modules.common.functions
import Qt5Compat.GraphicalEffects
import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Mpris

/**
 * NexusOS media island card. Grows out of the bar pill (geometry, radius and colour morph from the
 * pill's rectangle into the card), in the family of the desktop cookie clock and the lock screen:
 * album art clipped to the clock's sine-cookie (turning slowly like a record while playing), a tonal
 * "halo" cookie behind it whose outline breathes with the real audio spectrum (AudioLevels), M3
 * expressive shape morphs on the play button and app bubbles, colours tinted by the album art.
 *
 * Closes on: click outside (focus grab), Esc, clicking the pill again, or the pointer leaving the
 * card for a moment. Keys: Space play/pause, Left/Right seek 5 s, Up/Down volume, Esc close.
 */
PanelWindow {
    id: win

    property rect pillRect: Qt.rect(0, 0, 120, 28)
    readonly property MprisPlayer player: MediaIsland.player

    // ---- geometry ------------------------------------------------------------------------------
    readonly property real cardW: 440
    readonly property real cardH: card.implicitHeight
    readonly property real screenW: win.screen?.width ?? 1920
    // the card opens on the bar's centre (with the island capsule), growing out of the pill
    readonly property real cardX: Math.max(8, Math.min(win.screenW - cardW - 8, win.screenW / 2 - cardW / 2))
    // glitch fix (Caelestia drawer pattern): a fixed full-screen surface, input-masked to the island. The old
    // surface followed the pill and the card height, so it was resized while the card grew and showed one frame
    // of a clipped card at the wrong place
    readonly property real winX: 0
    readonly property real cardY: Appearance.sizes.barHeight + 6

    // morph progress: pw drives x/width, ph drives y/height (they run on different curves -> liquid)
    property real pw: 0
    property real ph: 0
    function lerp(a, b, t) { return a + (b - a) * t; }

    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    exclusiveZone: 0
    anchors {
        top: true
        left: true
        right: true
        bottom: true
    }
    WlrLayershell.namespace: "noanim" // our own morph; no compositor pop-in on top of it
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: MediaIsland.open ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    mask: Region { item: island }

    Component.onCompleted: win.animateOpen()
    Timer { // join the focus grab once the surface is mapped (an early grab clears immediately)
        running: true
        interval: 120
        onTriggered: if (MediaIsland.open) GlobalFocusGrab.addDismissable(win)
    }
    Component.onDestruction: GlobalFocusGrab.removeDismissable(win)
    Connections {
        target: GlobalFocusGrab
        function onDismissed() { MediaIsland.hide(); }
    }
    Connections {
        target: MediaIsland
        function onOpenChanged() {
            if (MediaIsland.open) win.animateOpen();
            else win.animateClose();
        }
    }

    function animateOpen() {
        closeAnim.stop();
        openAnim.restart();
        keyCatcher.forceActiveFocus();
    }
    function animateClose() {
        openAnim.stop();
        closeAnim.restart();
    }
    // Motion: shared Anim (modules/common/motion/Anim.qml; M3 expressive tokens, obeys reduce motion)
    ParallelAnimation {
        id: openAnim
        Anim { target: win; property: "pw"; to: 1; type: Anim.DefaultSpatial; baseDuration: 260 } // springy width
        Anim { target: win; property: "ph"; to: 1; type: Anim.EmphasizedDecel; baseDuration: 240 } // height follows
    }
    ParallelAnimation {
        id: closeAnim
        Anim { target: win; property: "ph"; to: 0; type: Anim.EmphasizedAccel }
        Anim { target: win; property: "pw"; to: 0; type: Anim.EmphasizedAccel; baseDuration: 220 }
        onFinished: MediaIsland.closed()
    }

    // ---- the island ----------------------------------------------------------------------------
    Rectangle {
        id: island
        x: win.lerp(win.pillRect.x, win.cardX, win.pw) - win.winX
        y: win.lerp(win.pillRect.y, win.cardY, win.ph)
        width: Math.max(1, win.lerp(win.pillRect.width, win.cardW, win.pw))
        height: Math.max(1, win.lerp(win.pillRect.height, win.cardH, win.ph))
        radius: win.lerp(win.pillRect.height / 2, 16, Math.min(1, win.ph * 1.5))
        color: ColorUtils.mix(card.colCard, Appearance.colors.colSecondaryContainer, Math.min(1, win.ph * 1.6))
        border.width: 1
        border.color: ColorUtils.transparentize(Appearance.colors.colOnSurface, 1 - 0.1 * Math.min(1, win.ph * 2))
        clip: true

        HoverHandler {
            id: islandHover
            property bool entered: false
            onHoveredChanged: if (hovered) entered = true
        }
        Timer { // pointer moved away from the card -> collapse
            running: MediaIsland.open && islandHover.entered && !islandHover.hovered && !card.outputMenuShown && !card.appsMenuShown
            interval: 1100
            onTriggered: MediaIsland.hide()
        }

        Item {
            id: keyCatcher
            focus: true
            Keys.onPressed: event => {
                if (event.key === Qt.Key_Escape) {
                    if (card.outputMenuShown || card.appsMenuShown) { card.outputMenuShown = false; card.appsMenuShown = false; }
                    else MediaIsland.hide();
                } else if (event.key === Qt.Key_Space) {
                    win.player?.togglePlaying();
                } else if (event.key === Qt.Key_Left) {
                    MediaIsland.seekBy(-5);
                } else if (event.key === Qt.Key_Right) {
                    MediaIsland.seekBy(5);
                } else if (event.key === Qt.Key_Up) {
                    MediaIsland.setVolume(MediaIsland.volume + 0.05);
                } else if (event.key === Qt.Key_Down) {
                    MediaIsland.setVolume(MediaIsland.volume - 0.05);
                } else {
                    return;
                }
                event.accepted = true;
            }
        }

        MediaCardContent {
            id: card
            width: win.cardW
            x: (island.width - win.cardW) / 2
            y: (1 - win.ph) * -10
            live: MediaIsland.open
            opacity: Math.max(0, Math.min(1, (win.ph - 0.45) / 0.55))
            scale: 0.96 + 0.04 * win.ph
            transformOrigin: Item.Top
        }
    }
}
