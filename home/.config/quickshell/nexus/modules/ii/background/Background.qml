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
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

import qs.modules.ii.background.widgets
import qs.modules.ii.background.widgets.clock
import qs.modules.ii.background.widgets.weather
import qs.modules.ii.background.widgets.living
import qs.modules.ii.background.widgets.layer
import qs.services.perfcount

Variants {
    id: root
    model: Screens.screens // NexusOS: no FALLBACK/zero-size screens (quickshell#919)

    PanelWindow {
        id: bgRoot

        required property var modelData

        // NexusOS: Remote Desktop outputs (RDP-N) get the static wallpaper only: no desktop widgets,
        // living layers, grade tint or parallax. Every animated pixel there is captured, H.264-encoded
        // and streamed, and each widget is its own layer surface built when the output appears (the
        // per-output burst that hit the laptop on `hyprctl output create headless`). Opt back in with
        // Config.options.background.remoteWidgets = true.
        readonly property bool remoteLite: ActiveScreen.isRemote(modelData?.name ?? "") && !(Config.options?.background?.remoteWidgets ?? false)

        // Hide when fullscreen
        property list<HyprlandWorkspace> workspacesForMonitor: Hyprland.workspaces.values.filter(workspace => workspace.monitor && workspace.monitor.name == monitor?.name)
        property var activeWorkspaceWithFullscreen: workspacesForMonitor.filter(workspace => ((workspace.toplevels.values.filter(window => window.wayland?.fullscreen)[0] != undefined) && workspace.active))[0]
        visible: GlobalStates.screenLocked || (!(activeWorkspaceWithFullscreen != undefined)) || !Config?.options.background.hideWhenFullscreen

        // Workspaces
        property HyprlandMonitor monitor: Hyprland.monitorFor(modelData)
        property list<var> relevantWindows: HyprlandData.windowList.filter(win => win.monitor == monitor?.id && win.workspace.id >= 0).sort((a, b) => a.workspace.id - b.workspace.id)
        property int firstWorkspaceId: relevantWindows[0]?.workspace.id || 1
        property int lastWorkspaceId: relevantWindows[relevantWindows.length - 1]?.workspace.id || 10
        property int workspaceChunkSize: Config?.options.bar.workspaces.shown ?? 10
        property int totalWorkspaces: Math.ceil(lastWorkspaceId / workspaceChunkSize) * workspaceChunkSize
        // Wallpaper
        property bool wallpaperIsVideo: Config.options.background.wallpaperPath.endsWith(".mp4") || Config.options.background.wallpaperPath.endsWith(".webm") || Config.options.background.wallpaperPath.endsWith(".mkv") || Config.options.background.wallpaperPath.endsWith(".avi") || Config.options.background.wallpaperPath.endsWith(".mov")
        property string wallpaperPath: wallpaperIsVideo ? Config.options.background.thumbnailPath : Config.options.background.wallpaperPath
        property bool wallpaperSafetyTriggered: {
            const enabled = Config.options.workSafety.enable.wallpaper;
            const sensitiveWallpaper = (CF.StringUtils.stringListContainsSubstring(wallpaperPath.toLowerCase(), Config.options.workSafety.triggerCondition.fileKeywords));
            const sensitiveNetwork = (CF.StringUtils.stringListContainsSubstring(Network.networkName.toLowerCase(), Config.options.workSafety.triggerCondition.networkNameKeywords));
            return enabled && sensitiveWallpaper && sensitiveNetwork;
        }
        readonly property real parallaxRation: bgRoot.remoteLite ? 1 : Config.options.background.parallax.workspaceZoom
        property real minSuitableScale: 1 // Some reasonable init, to be updated
        property real effectiveWallpaperScale: minSuitableScale * parallaxRation
        property int wallpaperWidth: modelData.width // Some reasonable init value, to be updated
        property int wallpaperHeight: modelData.height // Some reasonable init value, to be updated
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
        // WlrLayershell.layer: WlrLayer.Bottom
        WlrLayershell.namespace: "quickshell:background"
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

        onWallpaperPathChanged: {
            bgRoot.updateZoomScale();
            // Clock position gets updated after zoom scale is updated
        }

        // Wallpaper zoom scale
        function updateZoomScale() {
            getWallpaperSizeProc.path = bgRoot.wallpaperPath;
            getWallpaperSizeProc.running = true;
        }
        Process {
            id: getWallpaperSizeProc
            property string path: bgRoot.wallpaperPath
            command: ["magick", "identify", "-ping", "-format", "%w %h", path] // -ping reads the header only (12 ms instead of 170 ms CPU for a 12 MB PNG, per screen and start)
            stdout: StdioCollector {
                id: wallpaperSizeOutputCollector
                onStreamFinished: {
                    const output = wallpaperSizeOutputCollector.text;
                    const [width, height] = output.split(" ").map(Number);
                    const [screenWidth, screenHeight] = [bgRoot.screen.width, bgRoot.screen.height];
                    // a missing or unreadable file gives no size: 0/NaN here gave an Infinity scale and a NaN-sized
                    // wallpaper item (and NaN parallax). Use the screen size until a readable wallpaper is set.
                    if (!(width > 0 && height > 0)) {
                        console.warn(`[Background] could not read the size of ${getWallpaperSizeProc.path || "(no wallpaper)"}; using the screen size`);
                        bgRoot.wallpaperWidth = screenWidth;
                        bgRoot.wallpaperHeight = screenHeight;
                        bgRoot.minSuitableScale = 1;
                        return;
                    }
                    bgRoot.wallpaperWidth = width;
                    bgRoot.wallpaperHeight = height;

                    // Perfect image; scale = 1
                    // Small picture; scale > 1; will zoom in the picture
                    // Big picture; scale < 1; will zoom out the picture
                    // Choose max number so every side will fit
                    bgRoot.minSuitableScale = Math.max(screenWidth / width, screenHeight / height);
                }
            }
        }

        Item {
            anchors.fill: parent

            // Wallpaper
            StyledImage {
                id: wallpaper
                visible: opacity > 0 && !blurLoader.active
                opacity: (status === Image.Ready && !bgRoot.wallpaperIsVideo) ? 1 : 0
                cache: false
                smooth: false

                property int workspaceIndex: (bgRoot.monitor?.activeWorkspace?.id ?? 1) - 1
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
                        let sidebarFraction = bgRoot.parallaxRation / bgRoot.workspaceChunkSize / 2;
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

                source: bgRoot.wallpaperSafetyTriggered ? "" : bgRoot.wallpaperPath
                fillMode: Image.PreserveAspectCrop
                // parallax on the motion tokens (off entirely under Reduce motion, above)
                Behavior on x { Anim { type: Anim.SlowSpatial; baseDuration: 600 } }
                Behavior on y { Anim { type: Anim.SlowSpatial; baseDuration: 600 } }
                width: bgRoot.scaledWallpaperWidth
                height: bgRoot.scaledWallpaperHeight
                // Decode at the displayed size, not the file size (a 2912x1632 PNG is ~19 MB decoded)
                sourceSize: Qt.size(Math.ceil(bgRoot.scaledWallpaperWidth), Math.ceil(bgRoot.scaledWallpaperHeight))
            }

            Loader {
                id: blurLoader
                active: Config.options.lock.blur.enable && (GlobalStates.screenLocked || scaleAnim.running)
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
                    radius: GlobalStates.screenLocked ? Config.options.lock.blur.radius : 0
                    samples: radius * 2 + 1
                    // this is the lock scene (the lock surface is transparent; session_lock_xray
                    // shows it). The wallpaper under it is static, so the 201-tap full-size blur is drawn
                    // once and cached, instead of re-running on every repaint of the layer (the pulsing
                    // clock above it repaints at audio rate for hours on a locked server).
                    cached: true

                    Rectangle {
                        opacity: GlobalStates.screenLocked ? 1 : 0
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
                    clickRipple.x = mouse.x;
                    clickRipple.y = mouse.y;
                    clickRippleAnim.restart();
                }
                onCanceled: selecting = false
            }

            WidgetCanvas {
                id: widgetCanvas
                width: parent.width
                height: parent.height
                acceptedButtons: Qt.NoButton // clicks on empty canvas fall through to desktopInput
                readonly property real parallaxFactor: {
                    var f = Config.options.background.parallax.widgetsFactor;
                    return f / bgRoot.parallaxRation;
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
        // Widget instances, each in its own small layer surface (widgets/layer/WidgetWindow.qml) so a
        // widget tick never repaints this full-screen wallpaper window
        Instantiator {
            active: !bgRoot.remoteLite
            model: WidgetRegistry.instanceModel
            delegate: WidgetWindow {
                bgScreen: bgRoot.modelData
                monitor: bgRoot.monitor
                desktopShown: bgRoot.visible
            }
        }
        // Living desktop: its own click-through layer above the wallpaper (see LivingDesktop.qml)
        LazyLoader {
            active: !bgRoot.remoteLite
            component: LivingDesktop {
                screen: bgRoot.modelData
                monitor: bgRoot.monitor
                desktopShown: bgRoot.visible
            }
        }
    }
}
