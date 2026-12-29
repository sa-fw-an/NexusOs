import QtQuick
import QtQuick.Particles
import Quickshell
import Quickshell.Wayland
import qs.modules.common.effects
import Quickshell.Services.UPower
import qs
import qs.services
import qs.services.media
import qs.services.perfcount
import qs.modules.common
import qs.modules.ii.background.widgets.kit

/**
 * NexusOS living desktop, one per screen, drawn between the wallpaper and the widgets.
 *  - particles: rain / snow from the Weather service (QtQuick.Particles, GPU sprites).
 *  - bloom:     a soft light at the bottom of the screen breathing with AudioLevels.
 * Particles and bloom pause whenever nobody can enjoy them: a window on this screen's workspace,
 * fullscreen (desktop hidden), output DPMS-off, screen locked, or on battery below 20 %.
 * Particles draw the whole screen 60 times a second, so they also rest under Reduce motion, in the Power Saver profile and
 * after a minute without input.
 * Config: background.living.{particles, bloom} (default on). The time-of-day tint is a module of its own.
 *
 * Drawn in its OWN click-through layer-shell surface above the wallpaper window: the wallpaper
 * window repaints whenever the clock's second hand or a widget moves, and a full-screen overlay in
 * that scene made every one of those frames expensive. Here particles and
 * bloom repaint only this small scene.
 * The surface exists only while some part is visible.
 */
Scope {
    id: living
    required property var screen            // ShellScreen
    readonly property string screenName: screen?.name ?? ""
    required property var monitor           // HyprlandMonitor
    property bool desktopShown: true

    readonly property var cfg: Config.options.background.living
    readonly property bool lowBattery: Battery.available && UPower.onBattery && Battery.percentage < 0.2
    readonly property int activeWs: monitor?.activeWorkspace?.id ?? -1
    readonly property bool covered: HyprlandData.windowList.some(w => w.workspace?.id === living.activeWs && !w.hidden)
    property bool awake: true
    Connections { // HomeServerData.awakeGen bumps on any DPMS / enable change (native monitors)
        target: HomeServerData
        function onAwakeGenChanged() { living.awake = HomeServerData.outputAwake(living.screenName); }
    }
    Connections {
        target: HyprlandData
        function onMonitorsChanged() { living.awake = HomeServerData.outputAwake(living.screenName); }
    }
    readonly property bool canAnimate: desktopShown && !covered && awake && !GlobalStates.screenLocked && !lowBattery

    IdleMonitor { id: nobody; enabled: living.cfg.particles && living.canAnimate; timeout: 60; respectInhibitors: false }
    readonly property bool resting: Appearance.reduceMotion || PowerProfiles.profile === PowerProfile.PowerSaver || nobody.isIdle

    // ---------------------------------------------------------------- weather particles
    // the shared Weather.condition kind (no local icon-name mapping)
    readonly property string wKind: Weather.hasData ? Weather.condition.kind : ""
    readonly property bool raining: wKind === "rain" || wKind === "thunder"
    readonly property bool snowing: wKind === "snow"
    readonly property bool particlesOn: cfg.particles && canAnimate && !resting && (raining || snowing)
    property bool weatherUser: false
    function syncWeather() {
        const want = !!cfg.particles && living.awake; // no weather/GPS polling for a dark screen
        if (want === weatherUser) return;
        Weather.users += want ? 1 : -1;
        weatherUser = want;
    }
    onAwakeChanged: syncWeather()
    Component.onCompleted: { awake = HomeServerData.outputAwake(screenName); syncWeather(); }
    Component.onDestruction: if (weatherUser) Weather.users -= 1
    Connections { target: living.cfg; function onParticlesChanged() { living.syncWeather(); } }


    // ---------------------------------------------------------------- music bloom
    readonly property bool bloomOn: cfg.bloom && canAnimate && AudioLevels.active
    property real glow: 0
    Connections {
        target: living.bloomOn ? AudioLevels : null
        function onFrame() { living.glow = living.glow * 0.7 + Math.min(1, AudioLevels.level * 1.8) * 0.3; }
    }
    onBloomOnChanged: if (!bloomOn) glow = 0

    readonly property bool anyVisible: particlesOn || bloomOn
    LazyLoader {
        active: living.anyVisible && !GlobalStates.screenLocked
        component: PanelWindow {
            screen: living.screen
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Bottom
            WlrLayershell.namespace: "nexus-living"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            anchors { top: true; bottom: true; left: true; right: true }
            mask: Region {} // click-through
            FrameTap { name: "living" } // per-window frame counter (no connection unless perfProbe runs)
            Item {
                anchors.fill: parent
            Loader {
                anchors.fill: parent
                active: living.particlesOn
                sourceComponent: Item {
                    ParticleSystem { id: sys; running: living.particlesOn }
                    ImageParticle {
                        system: sys
                        groups: ["rain"]
                        source: "qrc:///particleresources/glowdot.png"
                        color: Qt.alpha(Appearance.m3colors.m3onSurface, 0.35)
                        colorVariation: 0
                        rotation: 10
                        entryEffect: ImageParticle.None
                    }
                    ImageParticle {
                        system: sys
                        groups: ["snow"]
                        source: "qrc:///particleresources/fuzzydot.png"
                        color: Qt.alpha("white", 0.7)
                        alphaVariation: 0.3
                    }
                    Emitter {
                        system: sys
                        group: "rain"
                        enabled: living.raining
                        width: parent.width; height: 1
                        emitRate: 110
                        lifeSpan: 1300
                        size: 3; sizeVariation: 1
                        velocity: AngleDirection { angle: 100; magnitude: 900; magnitudeVariation: 200 }
                    }
                    Emitter {
                        system: sys
                        group: "snow"
                        enabled: living.snowing
                        width: parent.width; height: 1
                        emitRate: 28
                        lifeSpan: 16000
                        size: 7; sizeVariation: 4
                        velocity: AngleDirection { angle: 90; angleVariation: 20; magnitude: 60; magnitudeVariation: 25 }
                    }
                    Wander { system: sys; groups: ["snow"]; xVariance: 40; pace: 40 }
                }
            }
            RadialGradient {
                visible: living.bloomOn && opacity > 0.002
                width: parent.width * 1.2
                height: parent.height * 0.9
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: -height * 0.45
                opacity: living.glow * 0.32
                cached: true
                gradient: Gradient {
                    GradientStop { position: 0.0; color: Qt.alpha(Appearance.colors.colPrimary, 0.9) }
                    GradientStop { position: 0.5; color: "transparent" }
                }
            }

            }
        }
    }
}
