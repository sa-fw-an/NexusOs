import qs
import qs.services.dashboard
import qs.services.media
import qs.services.island
import qs.services
import qs.modules.ii.background.widgets
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.panelmotion
import QtQuick
import qs.services.perfcount
import Quickshell
import Quickshell.Wayland

LazyLoader {
    id: root

    property Item hoverTarget
    default property Item contentItem
    property real popupBackgroundMargin: 0

    // (DMS PopoutHoverDismiss: grace timer + hover-body tracking; HIG: help tags appear after a
    // short delay): opens after 400 ms of hover (at once with click-to-show), closes 150 ms after the
    // pointer leaves, and not while the pointer is on the popup itself. It fades in and out (PanelMotion).
    property bool hoverOpens: true
    property bool pinnedOpen: false // opened by a click, stays until that is undone
    readonly property bool wanted: pinnedOpen || (hoverOpens && !!hoverTarget && hoverTarget.containsMouse)
    property bool popupHovered: false
    property bool shown: false
    // macOS / Win11: a tooltip closes when anything opens over it: any overlay hides the popup at
    // once, and it comes back only after the pointer leaves and enters again
    readonly property bool overlayUp: Dashboard.open || GlobalStates.sessionOpen || GlobalStates.cheatsheetOpen
        || MediaIsland.open || DynamicIsland.current !== null || GlobalStates.screenLocked
        || HyprlandData.spotlightOpen || WidgetRegistry.storeOpen // Spotlight (own process, seen by its layer) + Widget Store
    property bool needsReenter: false
    onOverlayUpChanged: if (overlayUp) { openDelay.stop(); closeGrace.stop(); shown = false; needsReenter = wanted; }
        else if (wanted && !shown && !needsReenter) openDelay.restart(); // what covered it was already gone
    onWantedChanged: {
        if (wanted) { closeGrace.stop(); if (!shown && !needsReenter) { HyprlandData.lookLayers(); openDelay.restart(); } } // overlayUp may be old: the timer looks
        else { needsReenter = false; openDelay.stop(); closeGrace.restart(); }
    }
    onPopupHoveredChanged: if (!popupHovered && !wanted) closeGrace.restart()
    property Timer openDelay: Timer {
        interval: root.pinnedOpen || Config.options.bar.tooltips.clickToShow ? 0 : 400
        onTriggered: root.shown = root.wanted && !root.overlayUp && !root.needsReenter
    }
    property Timer closeGrace: Timer {
        interval: 150
        onTriggered: if (!root.wanted && !root.popupHovered) root.shown = false
    }
    onShownChanged: { if (shown) loaded = true; else popupHovered = false; }
    property bool loaded: false // set when it shows, cleared when its fade out has ended
    active: loaded

    component: PanelWindow {
        id: popupWindow
        screen: root.hoverTarget?.QsWindow.window?.screen ?? null // the screen of the bar, not the one with the focus
        FrameTap { name: "popup" } // perfProbe frame counter
        color: "transparent"

        // Caelestia / DMS: one fixed surface, input-masked to the panel. It covers the whole screen and never changes
        // size: resizing or moving a layer surface shows a frame of the old buffer in the new geometry and a second
        // pop-in on top of our own fade.
        anchors { top: true; bottom: true; left: true; right: true }

        mask: root.shown ? openMask : passThrough
        Region { id: openMask; item: popupBackground }
        Region { id: passThrough } // while it fades out
        PanelMotion {
            id: motion
            wanted: root.shown
            enterMs: 150
            exitMs: 110
            onClosed: if (!root.shown) root.loaded = false
        }

        exclusionMode: ExclusionMode.Ignore
        exclusiveZone: 0
        // the hover target in screen coordinates (the bar window spans its screen from 0, 0)
        readonly property point targetPos: {
            const w = popupBackground.width + popupBackground.height; // re-evaluate when the card size changes
            for (let i = root.hoverTarget; i; i = i.parent) i.x + i.y; // and when the target moves
            return root.QsWindow?.mapFromItem(root.hoverTarget, 0, 0) ?? Qt.point(0, 0);
        }
        readonly property real em: Appearance.sizes.elevationMargin
        WlrLayershell.namespace: "quickshell:popup"
        WlrLayershell.layer: WlrLayer.Overlay

        StyledRectangularShadow {
            target: popupBackground
            opacity: motion.fade
        }

        Rectangle {
            id: popupBackground
            // a small Settings card (RULES-consistency): card surface, card radius + border, 12 px inset
            readonly property real margin: Appearance.spacing.m
            // placement: under a top bar (over a bottom bar) centred on the
            // hover target, or beside a vertical bar; clamped to the screen
            readonly property bool vbar: Config.options.bar.vertical
            readonly property bool atEnd: Config.options.bar.bottom
            width: implicitWidth
            height: implicitHeight
            x: {
                if (vbar) return atEnd ? popupWindow.width - Appearance.sizes.verticalBarWidth - popupWindow.em - width
                                       : Appearance.sizes.verticalBarWidth + popupWindow.em;
                const cx = popupWindow.targetPos.x + (root.hoverTarget?.width ?? 0) / 2 - width / 2;
                return Math.round(Math.max(popupWindow.em, Math.min(popupWindow.width - width - popupWindow.em, cx)));
            }
            y: {
                if (!vbar) return atEnd ? popupWindow.height - Appearance.sizes.barHeight - popupWindow.em - height
                                        : Appearance.sizes.barHeight + popupWindow.em;
                const cy = popupWindow.targetPos.y + (root.hoverTarget?.height ?? 0) / 2 - height / 2;
                return Math.round(Math.max(popupWindow.em, Math.min(popupWindow.height - height - popupWindow.em, cy)));
            }
            implicitWidth: root.contentItem.implicitWidth + margin * 2
            implicitHeight: root.contentItem.implicitHeight + margin * 2
            color: Appearance.colors.colCard
            radius: Appearance.rounding.card
            children: [root.contentItem]

            border.width: 1
            border.color: Appearance.colors.colCardBorder
            opacity: motion.fade
            HoverHandler { enabled: root.shown; onHoveredChanged: root.popupHovered = hovered && root.shown }
        }
    }
}
