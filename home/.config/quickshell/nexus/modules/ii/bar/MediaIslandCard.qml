pragma ComponentBehavior: Bound
import qs
import qs.services
import qs.services.media
import qs.modules.common
import qs.modules.common.motion
import qs.modules.common.panelmotion
import qs.modules.common.models
import qs.modules.common.widgets
import qs.modules.common.functions
import Qt5Compat.GraphicalEffects
import QtQuick
import qs.services.perfcount
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Mpris

/**
 * NexusOS media island card. Drops from under the bar pill, laid out at its final size; only its offset and
 * opacity move (panelmotion/PanelMotion.qml). In the family of the desktop cookie clock and the lock screen:
 * album art clipped to the clock's sine-cookie (turning slowly like a record while playing), a tonal
 * "halo" cookie behind it whose outline breathes with the real audio spectrum (AudioLevels), M3
 * expressive shape morphs on the play button and app bubbles, colours tinted by the album art.
 *
 * Closes on: click outside (focus grab), Esc, clicking the pill again, or the pointer leaving the
 * card for a moment. Keys: Space play/pause, Left/Right seek 5 s, Up/Down volume, Esc close.
 */
PanelWindow {
    id: win
    FrameTap { name: "mediaCard" } // perfProbe frame counter

    property rect pillRect: Qt.rect(0, 0, 120, 28)
    readonly property MprisPlayer player: MediaIsland.player

    // ---- geometry ------------------------------------------------------------------------------
    readonly property real cardW: 440
    readonly property real cardH: card.implicitHeight
    readonly property real screenW: win.screen?.width ?? 1920
    // the card opens on the bar's centre (with the island capsule), just under the pill
    readonly property real cardX: Math.max(8, Math.min(win.screenW - cardW - 8, win.screenW / 2 - cardW / 2))
    // glitch fix (Caelestia drawer pattern): a fixed full-screen surface, input-masked to the island. The old
    // surface followed the pill and the card height, so it was resized while the card grew and showed one frame
    // of a clipped card at the wrong place
    readonly property real winX: 0
    readonly property real cardY: Appearance.sizes.barHeight + 6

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
    mask: MediaIsland.open ? openMask : passThrough
    Region { id: openMask; item: island }
    Region { id: passThrough } // while it leaves

    PanelMotion {
        id: motion
        wanted: MediaIsland.open
        enterMs: 200
        exitMs: 140
        onClosed: MediaIsland.closed()
    }
    Timer { // join the focus grab once the surface is mapped (an early grab clears immediately)
        id: grabTimer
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
            if (!MediaIsland.open) return;
            keyCatcher.forceActiveFocus();
            grabTimer.restart(); // closed before it had joined, then opened again
        }
    }

    // ---- the island ----------------------------------------------------------------------------
    Rectangle {
        id: island
        x: win.cardX - win.winX
        y: win.cardY
        width: win.cardW
        height: win.cardH
        radius: 16
        color: card.colCard
        border.width: 1
        border.color: Qt.alpha(Appearance.colors.colOnSurface, 0.1)
        opacity: motion.fade
        transform: Translate { y: -12 * motion.shift }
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
            Component.onCompleted: forceActiveFocus()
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
            live: MediaIsland.open
        }
    }
}
