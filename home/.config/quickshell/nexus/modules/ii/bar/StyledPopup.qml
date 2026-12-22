import qs
import qs.services.dashboard
import qs.services.media
import qs.services.island
import qs.services
import qs.modules.ii.background.widgets
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.common.motion
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland

LazyLoader {
    id: root

    property Item hoverTarget
    default property Item contentItem
    property real popupBackgroundMargin: 0

    // (DMS PopoutHoverDismiss: grace timer + hover-body tracking; HIG: help tags appear after a
    // short delay): opens after 400 ms of hover (at once with click-to-show), closes 150 ms after the
    // pointer leaves, and not while the pointer is on the popup itself. It fades in on FastEffects.
    readonly property bool wanted: !!hoverTarget && hoverTarget.containsMouse
    property bool popupHovered: false
    property bool shown: false
    // (macOS / Win11: a tooltip closes when anything opens over it): any overlay hides the popup at
    // once, and it comes back only after the pointer leaves and enters again
    readonly property bool overlayUp: Dashboard.open || GlobalStates.sessionOpen || GlobalStates.cheatsheetOpen
        || MediaIsland.open || DynamicIsland.current !== null || GlobalStates.overviewOpen || GlobalStates.screenLocked
        || HyprlandData.spotlightOpen || WidgetRegistry.storeOpen // Spotlight (own process, seen by its layer) + Widget Store
    property bool needsReenter: false
    onOverlayUpChanged: if (overlayUp) { openDelay.stop(); closeGrace.stop(); shown = false; needsReenter = true; }
    onWantedChanged: {
        if (wanted) { closeGrace.stop(); if (!shown && !needsReenter && !overlayUp) openDelay.restart(); }
        else { needsReenter = false; openDelay.stop(); closeGrace.restart(); }
    }
    onPopupHoveredChanged: if (!popupHovered && !wanted) closeGrace.restart()
    property Timer openDelay: Timer {
        interval: Config.options.bar.tooltips.clickToShow ? 0 : 400
        onTriggered: root.shown = root.wanted && !root.overlayUp && !root.needsReenter
    }
    property Timer closeGrace: Timer {
        interval: 150
        onTriggered: if (!root.wanted && !root.popupHovered) root.shown = false
    }
    onShownChanged: if (!shown) popupHovered = false
    active: shown

    component: PanelWindow {
        id: popupWindow
        color: "transparent"

        // glitch fix (Caelestia / DMS: one fixed surface, input-masked to the panel): the surface covers the whole
        // screen and never changes size. It used to be sized to the card and placed with margins, so every content
        // change (live values, a longer line) resized and moved the layer surface, which the compositor showed as
        // a frame of the old buffer in the new geometry plus a second pop-in on top of our own fade.
        anchors { top: true; bottom: true; left: true; right: true }

        mask: Region {
            item: popupBackground
        }

        exclusionMode: ExclusionMode.Ignore
        exclusiveZone: 0
        // the hover target in screen coordinates (the bar window spans its screen from 0, 0)
        readonly property point targetPos: {
            const w = popupBackground.width + popupBackground.height; // re-evaluate when the card size changes
            return root.QsWindow?.mapFromItem(root.hoverTarget, 0, 0) ?? Qt.point(0, 0);
        }
        readonly property real em: Appearance.sizes.elevationMargin
        WlrLayershell.namespace: "quickshell:popup"
        WlrLayershell.layer: WlrLayer.Overlay

        StyledRectangularShadow {
            target: popupBackground
        }

        Rectangle {
            id: popupBackground
            // a small Settings card (RULES-consistency): card surface, card radius + border, 12 px inset
            readonly property real margin: Appearance.spacing.m
            // same placement as the old margin-placed window: under a top bar (over a bottom bar) centred on the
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
            opacity: 0
            Component.onCompleted: opacity = 1
            Behavior on opacity { Anim { type: Anim.FastEffects } }
            HoverHandler { onHoveredChanged: root.popupHovered = hovered }
        }
    }
}
