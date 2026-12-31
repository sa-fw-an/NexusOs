pragma ComponentBehavior: Bound

import qs
import qs.services
import qs.services.core
import qs.modules.common
import qs.modules.common.motion
import qs.modules.common.widgets
import qs.modules.common.widgets.widgetCanvas
import qs.modules.common.functions as CF
import QtQuick
import qs.modules.common.effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

import qs.modules.ii.background.widgets
import qs.modules.ii.background.widgets.clock
import qs.modules.ii.background.widgets.weather
import qs.modules.ii.background.widgets.living
import qs.modules.ii.background.widgets.layer
import qs.modules.ii.background.wall
import qs.services.perfcount

Variants {
    id: root
    model: Screens.screens // no FALLBACK/zero-size screens (quickshell#919)

    PanelWindow {
        id: bgRoot

        required property var modelData

        // Remote Desktop outputs (RDP-N) get the static wallpaper only: no desktop widgets,
        // living layers, grade tint or parallax. Every animated pixel there is captured, H.264-encoded
        // and streamed, and the widgets are built when the output appears (the
        // per-output burst of work on `hyprctl output create headless`). Opt back in with
        // Config.options.background.remoteWidgets = true.
        readonly property bool remoteLite: ActiveScreen.isRemote(modelData?.name ?? "") && !(Config.options?.background?.remoteWidgets ?? false)

        // The wallpaper stays under a full-screen window: taken away, the screen was empty and grey while the window grew
        // or shrank. Only what moves on the desktop pauses (LivingDesktop here, widgets by themselves: WidgetLayer.covered).
        property list<HyprlandWorkspace> workspacesForMonitor: Hyprland.workspaces.values.filter(workspace => workspace.monitor && workspace.monitor.name == monitor?.name)
        property var activeWorkspaceWithFullscreen: workspacesForMonitor.filter(workspace => ((workspace.toplevels.values.filter(window => window.wayland?.fullscreen)[0] != undefined) && workspace.active))[0]
        readonly property bool fullscreenOver: activeWorkspaceWithFullscreen != undefined

        // Workspaces
        property HyprlandMonitor monitor: Hyprland.monitorFor(modelData)
        property list<var> relevantWindows: HyprlandData.windowList.filter(win => win.monitor == monitor?.id && win.workspace.id >= 0).sort((a, b) => a.workspace.id - b.workspace.id)
        property int lastWorkspaceId: relevantWindows[relevantWindows.length - 1]?.workspace.id || 10
        property int workspaceChunkSize: Config?.options.bar.workspaces.shown ?? 10
        property int totalWorkspaces: Math.ceil(lastWorkspaceId / workspaceChunkSize) * workspaceChunkSize
        // Wallpaper
        property bool wallpaperIsVideo: /\.(mp4|webm|mkv|avi|mov)$/i.test(Config.options.background.wallpaperPath)
        property string wallpaperPath: wallpaperIsVideo ? Config.options.background.thumbnailPath : Config.options.background.wallpaperPath
        property bool wallpaperSafetyTriggered: {
            const enabled = Config.options.workSafety.enable.wallpaper;
            const words = list => list.map(w => w.trim().toLowerCase()).filter(w => w !== "");
            const sensitiveWallpaper = (CF.StringUtils.stringListContainsSubstring(wallpaperPath.toLowerCase(), words(Config.options.workSafety.triggerCondition.fileKeywords)));
            const sensitiveNetwork = (CF.StringUtils.stringListContainsSubstring((Network.networkName ?? "").toLowerCase(), words(Config.options.workSafety.triggerCondition.networkNameKeywords)));
            return enabled && sensitiveWallpaper && sensitiveNetwork;
        }
        readonly property real parallaxRatio: bgRoot.remoteLite ? 1 : Config.options.background.parallax.workspaceZoom
        // The picture always covers the screen: the larger of both ratios. Follows the screen, whose size changes while the picture
        // stays (a remote desktop window moved to another monitor, another scale or resolution).
        readonly property real minSuitableScale: Math.max(screen.width / wallpaperWidth, screen.height / wallpaperHeight) || 1
        property real effectiveWallpaperScale: minSuitableScale * parallaxRatio
        property int wallpaperWidth: modelData.width // initial value, updated below
        property int wallpaperHeight: modelData.height // initial value, updated below
        property real scaledWallpaperWidth: wallpaperWidth * effectiveWallpaperScale
        property real scaledWallpaperHeight: wallpaperHeight * effectiveWallpaperScale
        property real parallaxTotalPixelsX: Math.max(0, scaledWallpaperWidth - screen.width)
        property real parallaxTotalPixelsY: Math.max(0, scaledWallpaperHeight - screen.height)
        readonly property bool verticalParallax: (Config.options.background.parallax.autoVertical && wallpaperHeight > wallpaperWidth) || Config.options.background.parallax.vertical
        // Colors
        property bool shouldBlur: (GlobalStates.screenLocked && Config.options.lock.blur.enable)
        property color dominantColor: Appearance.colors.colPrimary // Default, to be changed
        property bool dominantColorIsDark: dominantColor.hslLightness < 0.5
        property color colText: {
            if (wallpaperSafetyTriggered)
                return CF.ColorUtils.mix(Appearance.colors.colOnLayer0, Appearance.colors.colPrimary, 0.75);
            return (GlobalStates.screenLocked && shouldBlur) ? Appearance.colors.colOnLayer0 : CF.ColorUtils.colorWithLightness(Appearance.colors.colPrimary, (dominantColorIsDark ? 0.8 : 0.12));
        }
        Behavior on colText {
            animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
        }

        // Layer props
        screen: modelData
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: (GlobalStates.screenLocked && !scaleAnim.running) ? WlrLayer.Overlay : WlrLayer.Bottom
        WlrLayershell.namespace: "quickshell:background"
        WlrLayershell.keyboardFocus: WidgetRegistry.clockHeld ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None // Esc while the clock is carried
        FrameTap { name: "background" } // per-window frame counter (no connection unless perfProbe runs)
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        color: {
            if (!bgRoot.wallpaperSafetyTriggered || bgRoot.wallpaperIsVideo)
                return "transparent";
            return CF.ColorUtils.mix(Appearance.colors.colLayer0, Appearance.colors.colPrimary, 0.75);
        }
        Behavior on color {
            animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
        }

        // the picture on screen; follows wallpaperPath once the new one has faded in over it (nextWallpaper)
        property string shownWallpaper: ""
        property size shownSize: Qt.size(0, 0) // keeps its size meanwhile: the new picture may have another shape
        readonly property bool changing: shownWallpaper !== "" && shownWallpaper !== wallpaperPath
        function settleWallpaper() { shownWallpaper = wallpaperPath; }
        // read already, not shown yet (Wallpapers.expect)
        readonly property string early: shownWallpaper === "" || Wallpapers.coming === shownWallpaper || wallpaperSafetyTriggered || wallpaperIsVideo || GlobalStates.screenLocked ? "" : Wallpapers.coming
        onEarlyChanged: if (early === "" && !changing && shownSize.width <= 0) nextWallpaper.source = "" // not chosen after all
        Component.onCompleted: settleWallpaper()

        onWallpaperPathChanged: {
            if (shownWallpaper !== "" && !bgRoot.wallpaperSafetyTriggered && !bgRoot.wallpaperIsVideo && !GlobalStates.screenLocked) {
                if (shownSize.width <= 0) shownSize = Qt.size(wallpaper.width, wallpaper.height);
            } else settleWallpaper();
            if (nextWallpaper && shownSize.width > 0 && shownWallpaper === wallpaperPath) { // (changing is not up to date yet in here)
                shownSize = Qt.size(0, 0); nextIn.stop(); nextWallpaper.source = ""; nextWallpaper.opacity = 0; } // back to the one on screen
            bgRoot.updateZoomScale();
            // Clock position gets updated after zoom scale is updated
        }

        // in the screen's own pixels; a texture wider than 8192 does not fit every graphics card (a panorama)
        function decodeSize(w: real, h: real): size {
            const k = Math.min(bgRoot.devicePixelRatio, 8192 / Math.max(1, w, h));
            return Qt.size(Math.ceil(w * k), Math.ceil(h * k));
        }

        // Wallpaper zoom scale
        function updateZoomScale() {
            // not without a name (magick then waits for a picture on its input, for ever); one at a time, the last one counts
            if (bgRoot.wallpaperPath === "" || getWallpaperSizeProc.running) return;
            getWallpaperSizeProc.path = bgRoot.wallpaperPath;
            getWallpaperSizeProc.running = true;
        }
        Process {
            id: getWallpaperSizeProc
            property string path: bgRoot.wallpaperPath
            onRunningChanged: if (!running && path !== bgRoot.wallpaperPath) Qt.callLater(bgRoot.updateZoomScale)
            command: ["magick", "identify", "-ping", "-format", "%w %h %[orientation]\\n", path] // -ping reads the header only (12 ms instead of 170 ms CPU for a 12 MB PNG, per screen and start)
            stdout: StdioCollector {
                id: wallpaperSizeOutputCollector
                onStreamFinished: {
                    const output = wallpaperSizeOutputCollector.text;
                    // a line per frame of an animated picture; a photo held upright says how it is turned
                    const [w, h, turned] = output.split("\n")[0].trim().split(" ");
                    const [width, height] = (/^(Left|Right)(Top|Bottom)$/.test(turned) ? [h, w] : [w, h]).map(Number);
                    const [screenWidth, screenHeight] = [bgRoot.screen.width, bgRoot.screen.height];
                    // a missing or unreadable file gives no size: 0/NaN here gave an Infinity scale and a NaN-sized
                    // wallpaper item (and NaN parallax). Use the screen size until a readable wallpaper is set.
                    if (!(width > 0 && height > 0)) {
                        console.warn(`[Background] could not read the size of ${getWallpaperSizeProc.path || "(no wallpaper)"}; using the screen size`);
                        bgRoot.wallpaperWidth = screenWidth;
                        bgRoot.wallpaperHeight = screenHeight;
                        return;
                    }
                    bgRoot.wallpaperWidth = width;
                    bgRoot.wallpaperHeight = height;
                }
            }
        }

        Item {
            anchors.fill: parent

            // Wallpaper
            WallPicture {
                id: wallpaper
                visible: opacity > 0 && (!blurLoader.active || !GlobalStates.screenLocked)
                // the new picture is on screen here: the one that faded in over it can go
                function handOver() { if (!bgRoot.changing && held && opacity === 1) { bgRoot.shownSize = Qt.size(0, 0); nextWallpaper.source = ""; } }
                onHeldChanged: handOver()
                onOpacityChanged: handOver()
                shown: !bgRoot.wallpaperIsVideo
                mapped: bgRoot.backingWindowVisible

                property int workspaceIndex: Math.max(1, bgRoot.monitor?.activeWorkspace?.id ?? 1) - 1
                property real middleFraction: 0.5
                property real fraction: {
                    // 0 - start of the picture
                    // 1 - end of the picture
                    if (bgRoot.totalWorkspaces <= 1) {
                        return middleFraction;
                    }
                    return Math.max(0, Math.min(1, workspaceIndex / (bgRoot.totalWorkspaces - 1)));
                }

                property real usedFractionX: {
                    let usedFraction = middleFraction;
                    if (Config.options.background.parallax.enableWorkspace && !Appearance.reduceMotion && !bgRoot.verticalParallax) {
                        usedFraction = fraction;
                    }
                    if (Config.options.background.parallax.enableSidebar && !Appearance.reduceMotion) {
                        let sidebarFraction = bgRoot.parallaxRatio / bgRoot.workspaceChunkSize / 2;
                        usedFraction += (sidebarFraction * GlobalStates.sidebarRightOpen - sidebarFraction * GlobalStates.sidebarLeftOpen);
                    }
                    return Math.max(0, Math.min(1, usedFraction));
                }
                property real usedFractionY: {
                    let usedFraction = middleFraction;
                    if (Config.options.background.parallax.enableWorkspace && !Appearance.reduceMotion && bgRoot.verticalParallax) {
                        usedFraction = fraction;
                    }
                    return Math.max(0, Math.min(1, usedFraction));
                }

                x: {
                    if (bgRoot.screen.width > width) {
                        // Center the picture
                        return (bgRoot.screen.width - width) / 2;
                    }
                    return - bgRoot.parallaxTotalPixelsX * usedFractionX;
                }
                y: {
                    if (bgRoot.screen.height > height) {
                        // Center the picture
                        return (bgRoot.screen.height - height) / 2;
                    }
                    return - bgRoot.parallaxTotalPixelsY * usedFractionY;
                }

                source: bgRoot.wallpaperSafetyTriggered ? "" : CF.FileUtils.fileUrl(bgRoot.shownWallpaper)
                // parallax on the motion tokens (off entirely under Reduce motion, above)
                Behavior on x { Anim { type: Anim.SlowSpatial; baseDuration: 600 } }
                Behavior on y { Anim { type: Anim.SlowSpatial; baseDuration: 600 } }
                width: bgRoot.shownSize.width > 0 ? bgRoot.shownSize.width : bgRoot.scaledWallpaperWidth
                height: bgRoot.shownSize.width > 0 ? bgRoot.shownSize.height : bgRoot.scaledWallpaperHeight
                // Decode at the displayed size, not the file size (a 2912x1632 PNG is ~19 MB decoded)
                // and not in the next picture's shape while that one comes: the old file would be read again for nothing
                pixels: bgRoot.changing && bgRoot.shownSize.width > 0 ? bgRoot.decodeSize(bgRoot.shownSize.width, bgRoot.shownSize.height)
                    : bgRoot.decodeSize(bgRoot.scaledWallpaperWidth, bgRoot.scaledWallpaperHeight)
            }

            // the next picture fades in over the one on screen; then `wallpaper` takes it over and this one is dropped
            Image {
                id: nextWallpaper
                readonly property bool on: bgRoot.changing && status === Image.Ready
                visible: opacity > 0 && !GlobalStates.screenLocked
                asynchronous: true
                cache: false
                smooth: false
                autoTransform: true
                fillMode: Image.PreserveAspectCrop
                // Its shape comes from the picture itself and it is asked for by the size it has to cover: with the size from
                // getWallpaperSizeProc, which comes later, it was read a second time from the start
                readonly property size cover: Qt.size(bgRoot.screen.width * bgRoot.parallaxRatio, bgRoot.screen.height * bgRoot.parallaxRatio)
                readonly property real fit: implicitWidth > 0 && implicitHeight > 0 ? Math.max(cover.width / implicitWidth, cover.height / implicitHeight) : 0
                width: fit > 0 ? implicitWidth * fit : cover.width
                height: fit > 0 ? implicitHeight * fit : cover.height
                x: bgRoot.screen.width > width ? (bgRoot.screen.width - width) / 2 : -(width - bgRoot.screen.width) * wallpaper.usedFractionX
                y: bgRoot.screen.height > height ? (bgRoot.screen.height - height) / 2 : -(height - bgRoot.screen.height) * wallpaper.usedFractionY
                sourceSize: bgRoot.decodeSize(cover.width, cover.height)
                Binding on source { when: bgRoot.changing || bgRoot.early !== ""; value: CF.FileUtils.fileUrl(bgRoot.changing ? bgRoot.wallpaperPath : bgRoot.early); restoreMode: Binding.RestoreNone }
                opacity: 0
                retainWhileLoading: true
                onOnChanged: if (on && opacity === 0) nextIn.restart()
                onSourceChanged: { nextIn.stop(); opacity = 0; }
                onStatusChanged: if (status === Image.Error) bgRoot.settleWallpaper()
                Anim { id: nextIn; target: nextWallpaper; property: "opacity"; from: 0; to: 1; type: Anim.SlowEffects; baseDuration: 480; onFinished: bgRoot.settleWallpaper() }
            }

            Loader {
                id: blurLoader
                // at once when locking (the curtain covers it); fades off the sharp picture on unlock, then unloads
                property bool held: false
                Component.onCompleted: held = GlobalStates.screenLocked
                active: Config.options.lock.blur.enable && held
                Connections {
                    target: GlobalStates
                    function onScreenLockedChanged() {
                        lockFade.stop();
                        blurLoader.opacity = 1;
                        if (GlobalStates.screenLocked) blurLoader.held = true;
                        else if (blurLoader.held) lockFade.restart();
                    }
                }
                Anim { id: lockFade; target: blurLoader; property: "opacity"; to: 0; type: Anim.SlowEffects; baseDuration: 320; onFinished: blurLoader.held = false }
                anchors.fill: wallpaper
                scale: GlobalStates.screenLocked ? Config.options.lock.blur.extraZoom : 1
                Behavior on scale {
                    Anim {
                        id: scaleAnim
                        type: Anim.DefaultSpatial
                        baseDuration: 400
                    }
                }
                sourceComponent: GaussianBlur {
                    source: wallpaper
                    radius: Config.options.lock.blur.radius // the same while it fades out on unlock
                    samples: radius * 2 + 1
                    // this is the lock scene (the lock surface is transparent; session_lock_xray
                    // shows it). The wallpaper under it is static, so the 201-tap full-size blur is drawn
                    // once and cached, instead of re-running on every repaint of the layer (the pulsing
                    // clock above it repaints at audio rate for hours on a locked server).
                    cached: true

                    Rectangle {
                        anchors.fill: parent
                        color: CF.ColorUtils.transparentize(Appearance.colors.colLayer0, 0.7)
                    }
                }
            }

            // NexusOS Living desktop grade (modules/ii/livingGrade): one tint between wallpaper and widgets
            Loader {
                anchors.fill: parent
                active: !bgRoot.remoteLite
                source: Quickshell.shellPath("modules/ii/livingGrade/GradeLayer.qml")
            }

            // What the current setup draws on the wallpaper
            Loader {
                id: setupScene
                anchors.fill: parent
                active: Setups.scene !== "" && !bgRoot.remoteLite && !GlobalStates.screenLocked
                source: Setups.scene
            }

            // NexusOS desktop input: right-click menu, left-click dismiss + feedback, drag selection.
            // Sits under the widget canvas so the clock/weather widgets keep their own drag.
            MouseArea {
                id: desktopInput
                anchors.fill: parent
                enabled: !GlobalStates.screenLocked
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                property real startX: 0
                property real startY: 0
                property bool selecting: false
                onPressed: mouse => {
                    if (mouse.button === Qt.RightButton) {
                        desktopMenu.popup(mouse.x, mouse.y);
                        return;
                    }
                    desktopMenu.close();
                    startX = mouse.x;
                    startY = mouse.y;
                    selecting = false;
                }
                onPositionChanged: mouse => {
                    if (!(mouse.buttons & Qt.LeftButton)) return;
                    if (!selecting && Math.abs(mouse.x - startX) + Math.abs(mouse.y - startY) < 5) return;
                    selecting = true;
                    selectionRect.x = Math.min(startX, mouse.x);
                    selectionRect.y = Math.min(startY, mouse.y);
                    selectionRect.width = Math.abs(mouse.x - startX);
                    selectionRect.height = Math.abs(mouse.y - startY);
                }
                onReleased: mouse => {
                    if (mouse.button !== Qt.LeftButton) return;
                    if (selecting) {
                        selecting = false;
                        return;
                    }
                    // plain click: close the shell's open panels, tiny ripple where clicked
                    GlobalStates.sidebarLeftOpen = false;
                    GlobalStates.sidebarRightOpen = false;
                    GlobalStates.mediaControlsOpen = false;
                    GlobalFocusGrab.dismiss();
                    setupScene.item?.clicked?.(mouse.x, mouse.y);
                    clickRipple.x = mouse.x;
                    clickRipple.y = mouse.y;
                    if (!Appearance.reduceMotion) clickRippleAnim.restart();
                }
                onCanceled: selecting = false
            }

            WidgetCanvas {
                id: widgetCanvas
                focus: WidgetRegistry.clockHeld !== null
                Keys.onEscapePressed: WidgetRegistry.clockHeld?.stopMove()
                width: parent.width
                height: parent.height
                acceptedButtons: Qt.NoButton // clicks on empty canvas fall through to desktopInput
                readonly property real parallaxFactor: {
                    var f = Config.options.background.parallax.widgetsFactor;
                    return f / bgRoot.parallaxRatio;
                }
                readonly property real baseWallpaperOffsetX: (bgRoot.screen.width - wallpaper.width) / 2
                readonly property real baseWallpaperOffsetY: (bgRoot.screen.height - wallpaper.height) / 2
                readonly property real wallpaperTotalOffsetX: wallpaper.x - baseWallpaperOffsetX
                readonly property real wallpaperTotalOffsetY: wallpaper.y - baseWallpaperOffsetY
                readonly property bool locked: GlobalStates.screenLocked
                x: wallpaperTotalOffsetX * parallaxFactor * !locked
                y: wallpaperTotalOffsetY * parallaxFactor * !locked

                transitions: Transition {
                    PropertyAnimation {
                        properties: "width,height"
                        duration: Appearance.animation.elementMove.duration
                        easing.type: Appearance.animation.elementMove.type
                        easing.bezierCurve: Appearance.animation.elementMove.bezierCurve
                    }
                    AnchorAnimation {
                        duration: Appearance.animation.elementMove.duration
                        easing.type: Appearance.animation.elementMove.type
                        easing.bezierCurve: Appearance.animation.elementMove.bezierCurve
                    }
                }

                FadeLoader {
                    shown: Config.options.background.widgets.weather.enable && !bgRoot.remoteLite
                    sourceComponent: WeatherWidget {
                        screenWidth: bgRoot.screen.width
                        screenHeight: bgRoot.screen.height
                        scaledScreenWidth: bgRoot.screen.width
                        scaledScreenHeight: bgRoot.screen.height
                        wallpaperScale: 1
                    }
                }

                FadeLoader {
                    shown: Config.options.background.widgets.clock.enable && !bgRoot.remoteLite
                    sourceComponent: ClockWidget {
                        screenWidth: bgRoot.screen.width
                        screenHeight: bgRoot.screen.height
                        scaledScreenWidth: bgRoot.screen.width
                        scaledScreenHeight: bgRoot.screen.height
                        wallpaperScale: 1
                        wallpaperSafetyTriggered: bgRoot.wallpaperSafetyTriggered
                    }
                }
            }

            Rectangle {
                id: selectionRect
                visible: desktopInput.selecting
                color: CF.ColorUtils.transparentize(Appearance.colors.colPrimary, 0.82)
                border.width: 1
                border.color: CF.ColorUtils.transparentize(Appearance.colors.colPrimary, 0.25)
            }

            Rectangle {
                id: clickRipple
                property real size: 0
                visible: clickRippleAnim.running
                width: size
                height: size
                radius: size / 2
                transform: Translate { x: -clickRipple.size / 2; y: -clickRipple.size / 2 }
                color: "transparent"
                border.width: 1.5
                border.color: Appearance.colors.colPrimary
                ParallelAnimation {
                    id: clickRippleAnim
                    NumberAnimation { target: clickRipple; property: "size"; from: 6; to: 34; duration: 260; easing.type: Easing.OutCubic }
                    NumberAnimation { target: clickRipple; property: "opacity"; from: 0.55; to: 0; duration: 260; easing.type: Easing.OutQuad }
                }
            }
        }

        DesktopMenu {
            id: desktopMenu
            screen: bgRoot.modelData
            widgetsHere: !bgRoot.remoteLite
        }

        // Widget right-click menu reuses the desktop menu; the Widget Store sheet lives per screen
        Connections {
            target: WidgetRegistry
            function onMenuRequested(uid, screenName, x, y) {
                if (screenName !== bgRoot.modelData.name) return;
                if (uid === "desktop") desktopMenu.popup(x, y); // `desktopWidgets menuOn desktop <screen> x y`: the wallpaper's own menu
                else desktopMenu.popupWith(x, y, WidgetRegistry.menuEntriesFor(uid));
            }
            function onMenuCloseRequested() { desktopMenu.close(); }
        }
        WidgetStore {
            screen: bgRoot.modelData
        }
        // Widget instances, all on one layer surface (widgets/layer/WidgetLayer.qml) so a
        // widget tick never repaints this full-screen wallpaper window
        LazyLoader {
            active: !bgRoot.remoteLite
            component: WidgetLayer {
                bgScreen: bgRoot.modelData
                monitor: bgRoot.monitor
            }
        }
        // Living desktop: its own click-through layer above the wallpaper (see LivingDesktop.qml)
        LazyLoader {
            active: !bgRoot.remoteLite
            component: LivingDesktop {
                screen: bgRoot.modelData
                monitor: bgRoot.monitor
                desktopShown: !bgRoot.fullscreenOver
            }
        }
    }
}
