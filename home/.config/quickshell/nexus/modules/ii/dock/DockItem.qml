pragma ComponentBehavior: Bound
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.widgets.states
import qs.modules.common.motion
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland

/**
 * One dock slot: app icon (+ running dot, launch bounce), minimized window, launcher, trash or separator.
 * Positioned in window coordinates by the dock's magnification mapping.
 */
Item {
    id: item
    required property var dock
    required property var dockRoot
    required property string key

    readonly property var info: dockRoot.itemByKey[key] ?? null
    readonly property string kind: info?.kind ?? "sep"
    readonly property bool isSep: kind === "sep"

    // Base centre animates when the layout changes; magnification is applied on top, unanimated.
    readonly property real targetCenter: dock.contentLeft + (dockRoot.layout.centers[key] ?? 0)
    property real baseCenter: targetCenter
    // motion tokens (caelestia Anim types; Motion speed + Reduce motion apply)
    Behavior on baseCenter {
        enabled: item.dock.settled
        Anim { type: Anim.DefaultSpatial }
    }

    property real appear: 0
    Component.onCompleted: appear = 1
    Behavior on appear {
        Anim { type: Anim.DefaultEffects }
    }

    readonly property real s: isSep ? 1 : dock.scaleAt(baseCenter)
    readonly property real size: dockRoot.iconSize * s
    readonly property real cx: dock.mapX(baseCenter)

    readonly property var toplevels: kind === "app" ? (dockRoot.running.map[info.appKey]?.toplevels ?? []) : []
    readonly property bool isRunning: toplevels.length > 0
    readonly property bool launching: kind === "app" && dockRoot.launching[info?.appKey] !== undefined
    readonly property bool pressed: dock.pressedKey === key
    readonly property bool dragged: dockRoot.dragKey === key
    readonly property bool hovered: dock.hoverKey === key && !isSep
    readonly property bool focusedApp: toplevels.some(t => t.activated)

    // the dock is one MouseArea over drawn icons, so Orca found no items; each icon is a named button now
    // (macOS Dock / GNOME dash expose a button per app with its running state)
    Accessible.role: isSep ? Accessible.Separator : Accessible.Button
    Accessible.name: isSep ? "" : dockRoot.labelFor(info)
    Accessible.description: item.focusedApp ? Translation.tr("Open, focused") : item.isRunning ? Translation.tr("Open") : ""
    Accessible.onPressAction: if (!item.isSep) dock.activate(item.key, Qt.LeftButton)

    // hover: a flat box (hoverBox); with magnification on also a gentle lift on a spring; press: a quick squeeze (both settle and stop: nothing loops)
    property real lift: dockRoot.maxScale > 1.001 && hovered && !pressed && !dragged ? Math.round(dockRoot.iconSize * 0.08) : 0
    Behavior on lift { Anim { type: Anim.FastSpatial } }
    property real squeeze: pressed ? 0.88 : 1
    Behavior on squeeze { Anim { type: item.pressed ? Anim.EmphasizedAccel : Anim.FastSpatial; baseDuration: item.pressed ? 90 : Appearance.animation.motion.fastSpatial } }

    // Launch: one springy hop at a time (up, then a soft bounce on landing) until the window appears
    property real bounceY: 0
    // (omarchy DockWindow: `running: launching && !Style.reduceMotion`): no looping hop under
    // Reduce motion; the running dot pulses instead (launchPulse below)
    SequentialAnimation on bounceY {
        running: item.launching && !Appearance.reduceMotion
        loops: Animation.Infinite
        alwaysRunToEnd: true
        NumberAnimation {
            to: dockRoot.iconSize * 0.4
            duration: Appearance.animation.motion.scaled(260)
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Appearance.animationCurves.emphasizedDecel
        }
        NumberAnimation {
            to: 0
            duration: Appearance.animation.motion.scaled(520)
            easing.type: Easing.OutBounce // motion-lint: ignore (launch landing bounce, scaled, off under Reduce motion)
        }
        PauseAnimation {
            duration: Appearance.animation.motion.scaled(220)
        }
    }
    property real launchPulse: 1
    SequentialAnimation on launchPulse {
        running: item.launching && Appearance.reduceMotion
        loops: Animation.Infinite
        NumberAnimation { to: 0.35; duration: 600 } // motion-lint: ignore (Reduce-motion launch pulse: replaces the hop, must not be 0 ms)
        NumberAnimation { to: 1; duration: 600 } // motion-lint: ignore (same)
    }

    // Settle from the drop point after a reorder
    property real dropDX: 0
    property real dropDY: 0
    Connections {
        target: item.dock
        function onDropped(k, px, py) {
            if (k !== item.key)
                return;
            item.dropDX = px - item.cx;
            item.dropDY = py - (item.dock.iconBottom - item.size / 2);
            settle.restart();
        }
    }
    ParallelAnimation {
        id: settle
        Anim { target: item; property: "dropDX"; to: 0; type: Anim.DefaultSpatial }
        Anim { target: item; property: "dropDY"; to: 0; type: Anim.DefaultSpatial }
    }

    x: cx - width / 2
    y: isSep ? dock.glassTop + (dockRoot.glassHeight - height) / 2 : dock.iconBottom - height
    width: isSep ? 1 : size
    height: isSep ? Math.round(dockRoot.glassHeight * 0.5) : size

    // ---------------------------------------------------------------- separator
    Rectangle { // a small dot (the slot keeps its 1 px layout width)
        visible: item.isSep
        width: 5
        height: 5
        radius: 2.5
        x: (parent.width - width) / 2
        y: (parent.height - height) / 2
        color: dockRoot.dotColor
        opacity: item.appear * 0.7
    }

    // hover: the bar's flat box, colour only (with magnification on, the growing icon is the feedback)
    HoverLayer {
        visible: !item.isSep
        anchors.fill: parent
        anchors.margins: -3
        radius: Appearance.rounding.small
        hovered: item.hovered && !item.dragged && item.dockRoot.maxScale <= 1.001
        pressed: item.pressed && item.dockRoot.maxScale <= 1.001
    }

    // ------------------------------------------------------------------ visual
    Item {
        id: visual
        visible: !item.isSep
        width: item.size
        height: item.size
        x: item.dropDX
        y: item.dropDY - item.bounceY - item.lift
        opacity: item.dragged ? 0 : 1
        scale: item.appear * item.squeeze
        transformOrigin: Item.Bottom

        layer.enabled: Config.options?.dock.monochromeIcons ?? false
        layer.effect: MultiEffect {
            saturation: -1
        }

        DockIcon {
            id: icon
            anchors.fill: parent
            visible: item.kind !== "min" || !thumb.hasContent
            restSize: dockRoot.iconSize
            maxSize: dockRoot.iconPixels
            dark: dockRoot.dark
            glyph: false
            symbol: item.kind === "trash" ? "delete" : "apps"
            symbolWanted: dockRoot.iconsReady
            source: {
                switch (item.kind) {
                case "app":
                case "min":
                    return dockRoot.iconFor(item.info?.appId ?? "");
                case "launcher":
                    return dockRoot.themedIcon("nexus-applications", "applications-all");
                case "trash":
                    return dockRoot.themedIcon(dockRoot.trashFull ? "user-trash-full" : "user-trash", "user-trash");
                }
                return "";
            }
        }

        // Minimized window: a still of the window with the app icon as a badge
        ScreencopyView {
            id: thumb
            visible: item.kind === "min" && hasContent
            // NexusOS crashfix: capture only toplevels still in ToplevelManager (a closed one keeps a null wlr handle;
            // capturing it sends a null arg to hyprland_toplevel_export and kills the Wayland connection)
            captureSource: {
                const t = item.kind === "min" ? (item.info?.toplevel ?? null) : null;
                return t && ToplevelManager.toplevels.values.includes(t) ? t : null;
            }
            live: false
            constraintSize: Qt.size(dockRoot.iconPixels, dockRoot.iconPixels)
            readonly property real aspect: implicitHeight > 0 ? implicitWidth / implicitHeight : 1
            width: aspect >= 1 ? parent.width * 0.94 : parent.height * 0.94 * aspect
            height: aspect >= 1 ? parent.width * 0.94 / aspect : parent.height * 0.94
            anchors.centerIn: parent
        }
        DockIcon {
            visible: thumb.visible
            width: parent.width * 0.42
            height: width
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            restSize: dockRoot.iconSize * 0.42
            maxSize: dockRoot.iconPixels * 0.42
            dark: dockRoot.dark
            source: dockRoot.iconFor(item.info?.appId ?? "")
        }
    }

    // ------------------------------------------------------- running indicators
    // one window: a tiny cookie; several: a dot per window (up to 3); the focused app: a short pill
    Item {
        id: marks
        visible: item.kind === "app"
        readonly property int n: Math.min(3, item.toplevels.length)
        width: item.width
        height: 6
        y: item.height + (item.dock.glassBottom - item.dock.iconBottom - height) / 2
        // under Reduce motion a launching app's dot pulses instead of the icon hopping
        readonly property bool launchDot: item.launching && Appearance.reduceMotion && !item.isRunning
        opacity: ((item.isRunning || launchDot) && !item.dragged ? 1 : 0) * (launchDot ? item.launchPulse : 1)
        Behavior on opacity { enabled: !marks.launchDot; Anim { type: Anim.DefaultEffects } }
        Rectangle { // focused: a short flat bar (not a pill)
            visible: item.focusedApp
            anchors.centerIn: parent
            width: 16; height: 4; radius: 1
            color: dockRoot.accent
        }
        MaterialShape { // one window: tiny cookie
            visible: !item.focusedApp && (marks.n === 1 || marks.launchDot)
            anchors.centerIn: parent
            implicitSize: 8
            width: 8; height: 8
            shape: MaterialShape.Shape.Cookie7Sided // reads as a cookie, not a square, at this size
            color: dockRoot.dotColor
        }
        Row { // several windows: a dot each
            visible: !item.focusedApp && marks.n > 1
            anchors.centerIn: parent
            spacing: Appearance.spacing.xxs
            Repeater {
                model: marks.n > 1 ? marks.n : 0
                Rectangle { width: 4; height: 4; radius: 2; color: dockRoot.dotColor }
            }
        }
    }
}
