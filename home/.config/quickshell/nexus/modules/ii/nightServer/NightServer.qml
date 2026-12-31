pragma ComponentBehavior: Bound
import qs.modules.common.motion
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs
import qs.services
import qs.services.core
import qs.services.island
import qs.services.server
import qs.services.pulse
import qs.services.dashboard
import Quickshell.Hyprland
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.common.panels.lock

/**
 * NexusOS Night server mode: a calm "server scene" on the desktop when nobody is working.
 *   Triggers: the lid is closed and nobody has touched anything for 5 min (scene on Remote Desktop
 *             outputs, for whoever connects; Config nightServer.lidIdleSeconds), or
 *             01:00 to sunrise with no input for 10 minutes (every screen).
 *             Only on a computer that offers SSH, a tunnel or Remote Desktop.
 *   Exits:    any input (Wayland idle notification), sunrise, the lid opening, the screen locking.
 *   Off switch: Config nightServer.enable.
 *   Scene:    blurred wallpaper, a big cookie clock, host / uptime / temperature, SSH / tunnel /
 *             Remote Desktop health cookies with session counts, the last 3 logins.
 *   Cost:     drawn on the desktop (bottom) layer under every window, takes no input. Server facts
 *             from the shared ServerState only while a scene is drawn, nothing at all otherwise. The only
 *             motion is a slow breathing heartbeat cookie, stepped at 8 fps.
 *   API:      GlobalStates.nightServer (desktop widgets fold/pause, the island stays quiet),
 *             `qs -c nexus ipc call nightServer state|preview <on|off>`.
 */
Scope {
    id: root

    // ---- triggers ----------------------------------------------------------------------
    IdleMonitor { // 10 quiet minutes
        id: idleLong
        timeout: 600
        respectInhibitors: false
        enabled: true
    }
    IdleMonitor { // lid closed: a few quiet minutes (someone connecting to an idle server sees it)
        id: idleLid
        timeout: Config.options.nightServer?.lidIdleSeconds ?? 300
        respectInhibitors: false
        enabled: true
    }
    IdleMonitor { // any input at all ends a forced (preview) scene
        id: idleShort
        timeout: 3
        respectInhibitors: false
        enabled: root.forced // else it wakes the shell at every short pause, all day
    }
    // sunrise from the Weather service's shared parser (07:00 without data), kept within 04-09
    readonly property int sunriseHour: Math.max(4, Math.min(9, Math.floor(Weather.minutesOf(Weather.data?.sunrise, 420) / 60)))
    readonly property int hour: DateTime.clock.hours
    readonly property bool nightHours: root.hour >= 1 && root.hour < root.sunriseHour
    // lid state: the status file displays.lua rewrites on every lid switch (inotify, no polling)
    property bool lidClosed: false
    FileView {
        path: `${Quickshell.env("XDG_RUNTIME_DIR")}/nexus-displays-status.json`
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try { root.lidClosed = JSON.parse(text()).lid_closed === true; } catch (e) {}
        }
    }
    property bool forced: false // `ipc call nightServer preview on` (preview)
    readonly property bool enabled: Config.options.nightServer?.enable ?? true
    // input ends either trigger by itself: the idle monitors stop being idle
    readonly property bool byLid: root.lidClosed && idleLid.isIdle
    readonly property bool byNight: root.nightHours && idleLong.isIdle
    // Opening any user surface is a user action: the scene leaves, and comes back only after the
    // usual quiet time once everything is closed again. (Mission Control is opened by a gesture or
    // key, which the idle monitors already count as input.)
    property bool spotlightOpen: false
    property bool cheatsheetOpen: false
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name !== "openlayer" && event.name !== "closelayer") return;
            const ns = (event.data ?? "").trim();
            if (ns === "spotlight") root.spotlightOpen = event.name === "openlayer";
            else if (ns === "quickshell:cheatsheet") root.cheatsheetOpen = event.name === "openlayer";
        }
    }
    readonly property bool userSurfaceOpen: Dashboard.open || GlobalStates.sessionOpen
        || GlobalStates.sidebarLeftOpen || GlobalStates.sidebarRightOpen
        || GlobalStates.wallpaperSelectorOpen || GlobalStates.setupSwitcherOpen || root.spotlightOpen || root.cheatsheetOpen
    onUserSurfaceOpenChanged: {
        root.forced = false;
        quietAfterSurface.restart(); // on open and on close
    }
    Timer {
        id: quietAfterSurface
        interval: (Config.options.nightServer?.lidIdleSeconds ?? 300) * 1000
    }
    readonly property bool active: !GlobalStates.screenLocked && !root.userSurfaceOpen
        && (root.forced || (root.enabled && DynamicIsland.serves && !quietAfterSurface.running && (root.byNight || root.byLid)))
    onActiveChanged: GlobalStates.nightServer = root.active
    Component.onCompleted: GlobalStates.nightServer = root.active
    Connections {
        target: idleShort
        function onIsIdleChanged() { if (!idleShort.isIdle) root.forced = false; } // input ends a preview too
    }

    // ---- server facts: read only while a scene is actually drawn somewhere (Remote Desktop
    // screens with the lid closed, every screen at night, the preview). Lid closed with no viewer = no
    // work at all. Facts and recent logins come from the shared ServerState (in-process /proc reads,
    // events from the island's journal followers) instead of a 15-fork poll.sh every 10 s.
    readonly property bool shown: root.active && HyprlandData.screensOn && (root.forced || root.byNight || Screens.screens.some(sc => ActiveScreen.isRemote(sc?.name ?? "")))
    ServiceRef { service: ServerState; active: root.shown }
    readonly property var server: ({
        uptime: ServerState.uptime, temp: ServerState.cpuTemp * 1000, sshd: ServerState.sshd, cloudflared: ServerState.cloudflared,
        rdp: ServerState.rdp, sshClients: ServerState.sshClients, rdpClients: ServerState.rdpClients
    })
    readonly property string host: ServerState.host
    readonly property var events: ServerState.events

    function uptimeText(s) {
        if (!s) return "";
        const d = Math.floor(s / 86400), h = Math.floor(s % 86400 / 3600), m = Math.floor(s % 3600 / 60);
        return d > 0 ? Translation.tr("up %1 d %2 h").arg(d).arg(h) : h > 0 ? Translation.tr("up %1 h %2 min").arg(h).arg(m) : Translation.tr("up %1 min").arg(m);
    }
    function timeText(t) {
        const d = new Date(t * 1000), time = Qt.locale().toString(d, Config.options.time?.format ?? "hh:mm");
        return d.toDateString() === DateTime.now.toDateString() ? time : `${Qt.locale().toString(d, "ddd d MMM")}  ${time}`; // last week is not today
    }

    // ---- the scene, per output -------------------------------------------------------------
    Variants {
        model: Screens.screens // no FALLBACK/zero-size screens (quickshell#919)
        PanelWindow {
            id: win
            required property var modelData
            screen: modelData
            // lid closed: only the Remote Desktop screens (the panel is dark); night: every screen
            readonly property bool wanted: root.active && (root.forced || root.byNight || ActiveScreen.isRemote(modelData?.name ?? ""))
            visible: win.wanted || scene.opacity > 0
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            // the desktop: under every window, never over one (the preview shows it on top, still input-free)
            WlrLayershell.layer: root.forced ? WlrLayer.Overlay : WlrLayer.Bottom
            WlrLayershell.namespace: "nexus-night-server"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            mask: Region {} // takes no input: clicks reach the desktop as always
            color: "transparent"

            Item {
                id: scene
                anchors.fill: parent
                // a Cookie Pulse consumer while shown
                property bool pulsing: false
                readonly property bool seen: visible && HyprlandData.screensOn
                onSeenChanged: {
                    if (seen === pulsing) return;
                    pulsing = seen;
                    if (seen) CookiePulse.acquire(); else CookiePulse.release();
                }
                Component.onDestruction: if (pulsing) CookiePulse.release()
                opacity: win.wanted ? 1 : 0
                visible: opacity > 0
                Behavior on opacity {
                    id: fade // its target decides the direction: win.wanted may still read as before when the fade starts
                    NumberAnimation {
                        duration: fade.targetValue > 0 ? 320 : 220
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: fade.targetValue > 0 ? Appearance.animationCurves.emphasizedDecel : Appearance.animationCurves.emphasizedAccel
                    }
                }

                LockBackdrop {
                    anchors.fill: parent
                    targetSize: Qt.size(win.modelData?.width ?? 0, win.modelData?.height ?? 0)
                    dim: 0.55
                }

                ColumnLayout {
                    id: column
                    anchors.centerIn: parent
                    spacing: Appearance.spacing.xl
                    transform: Translate {
                        y: (1 - scene.opacity) * (win.wanted ? 20 : -12)
                    }

                    Loader { // the cookie clock, loaded by path: the desktop module can't break this
                        Layout.alignment: Qt.AlignHCenter
                        // Cookie Pulse: breathes with the music's bass (<= 1.5 %) while something plays
                        scale: 1 + 0.015 * CookiePulse.bass
                        Behavior on scale { Anim { type: Anim.StandardSmall; baseDuration: 66 } }
                        source: Quickshell.shellPath("modules/ii/background/widgets/clock/CookieClock.qml")
                        onLoaded: if (item.hasOwnProperty("implicitSize")) item.implicitSize = 300
                    }

                    Rectangle { // status card: opaque backing so every label reads >= 4.5:1 in light and dark
                        Layout.alignment: Qt.AlignHCenter
                        implicitWidth: Math.max(456, statusColumn.implicitWidth + 48)
                        implicitHeight: statusColumn.implicitHeight + 40
                        radius: Appearance.style.radius(16)
                        color: Appearance.m3colors.m3surfaceContainer
                        border.width: 1
                        border.color: ColorUtils.transparentize(Appearance.colors.colOnSurface, 0.9)
                        ColumnLayout {
                            id: statusColumn
                            anchors.centerIn: parent
                            spacing: Appearance.spacing.l
                            RowLayout { // heartbeat · host · uptime · temperature
                                Layout.alignment: Qt.AlignHCenter
                                spacing: Appearance.spacing.m
                                Item {
                                    implicitWidth: 28
                                    implicitHeight: 28
                                    MaterialShape {
                                        id: heart
                                        anchors.centerIn: parent
                                        implicitSize: 24
                                        shape: MaterialShape.Shape.Cookie9Sided
                                        color: Appearance.colors.colPrimary
                                        // a slow breath (4 s), stepped at 8 fps: the scene's only motion
                                        property int step: 0
                                        scale: 1 + 0.08 * (0.5 - 0.5 * Math.cos(step / 32 * 2 * Math.PI)) + 0.12 * CookiePulse.bass
                                        Timer {
                                            running: scene.seen
                                            interval: 125
                                            repeat: true
                                            onTriggered: heart.step = (heart.step + 1) % 32
                                        }
                                    }
                                }
                                StyledText {
                                    text: [root.host, root.uptimeText(root.server.uptime),
                                           root.server.temp ? `${Math.round(root.server.temp / 1000)} °C` : ""].filter(s => s).join("  ·  ")
                                    font.pixelSize: Appearance.font.pixelSize.larger
                                    color: Appearance.colors.colOnSurface
                                }
                            }

                            RowLayout { // health cookies
                                Layout.alignment: Qt.AlignHCenter
                                spacing: Appearance.spacing.m
                                Health {
                                    icon: "terminal"; label: "SSH"; svc: root.server.sshd ?? ""
                                    detail: (root.server.sshClients ?? 0) > 0 ? Translation.tr("%1 connected").arg(root.server.sshClients) : Translation.tr("ready")
                                    shape: MaterialShape.Shape.Cookie6Sided
                                }
                                Health {
                                    icon: "cloud"; label: Translation.tr("Tunnel"); svc: root.server.cloudflared ?? ""
                                    detail: (root.server.cloudflared ?? "") === "active" ? Translation.tr("online") : (root.server.cloudflared ?? "…")
                                    shape: MaterialShape.Shape.Cookie7Sided
                                }
                                Health {
                                    icon: "desktop_windows"; label: Translation.tr("Remote desktop"); svc: root.server.rdp ?? ""
                                    detail: (root.server.rdpClients ?? 0) > 0 ? Translation.tr("%1 connected").arg(root.server.rdpClients) : Translation.tr("ready")
                                    shape: MaterialShape.Shape.Cookie9Sided
                                }
                            }
                        }
                    }

                    Rectangle { // the last 3 logins / connections
                        Layout.alignment: Qt.AlignHCenter
                        visible: root.events.length > 0
                        implicitWidth: 456
                        implicitHeight: eventsColumn.implicitHeight + 24
                        radius: Appearance.style.radius(16)
                        color: Appearance.m3colors.m3surfaceContainer
                        border.width: 1
                        border.color: ColorUtils.transparentize(Appearance.colors.colOnSurface, 0.9)
                        ColumnLayout {
                            id: eventsColumn
                            anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: Appearance.spacing.l; rightMargin: 16 }
                            spacing: Appearance.spacing.s
                            Repeater {
                                model: root.events
                                delegate: RowLayout {
                                    required property var modelData
                                    Layout.fillWidth: true
                                    spacing: Appearance.spacing.m
                                    MaterialSymbol {
                                        text: modelData.kind === "rdp" ? "desktop_windows" : "terminal"
                                        iconSize: 20
                                        color: Appearance.colors.colOnSurfaceVariant
                                    }
                                    StyledText {
                                        Layout.fillWidth: true
                                        elide: Text.ElideRight
                                        text: (modelData.kind === "rdp" ? Translation.tr("Remote desktop") : Translation.tr("SSH login")) + " · " + modelData.text
                                            + (modelData.count > 1 ? `  ×${modelData.count}` : "")
                                        font.pixelSize: Appearance.font.pixelSize.small
                                        color: Appearance.colors.colOnSurface
                                    }
                                    StyledText {
                                        text: root.timeText(modelData.t)
                                        font.pixelSize: Appearance.font.pixelSize.small
                                        color: Appearance.colors.colOnSurfaceVariant
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // a health cookie: tonal cookie with the service icon, label, and state underneath
    component Health: ColumnLayout {
        id: h
        property string icon
        property string label
        property string svc
        property string detail
        property var shape: MaterialShape.Shape.Cookie6Sided
        readonly property bool ok: h.svc === "active"
        readonly property bool unknown: h.svc === "" || h.svc === "unknown"
        visible: h.svc !== "off"
        spacing: Appearance.spacing.s
        Layout.preferredWidth: 136
        Item {
            Layout.alignment: Qt.AlignHCenter
            implicitWidth: 68
            implicitHeight: 68
            MaterialShape {
                anchors.fill: parent
                implicitSize: 68
                shape: h.shape
                color: h.ok || h.unknown ? Appearance.colors.colSecondaryContainer : Appearance.colors.colErrorContainer
            }
            MaterialSymbol {
                anchors.centerIn: parent
                text: h.icon
                iconSize: 29
                fill: 1
                color: h.ok || h.unknown ? Appearance.colors.colOnSurface : Appearance.colors.colOnErrorContainer
            }
        }
        StyledText {
            Layout.alignment: Qt.AlignHCenter
            text: h.label
            font.pixelSize: Appearance.font.pixelSize.normal
            font.weight: Font.Medium
            color: Appearance.colors.colOnSurface
        }
        StyledText {
            Layout.alignment: Qt.AlignHCenter
            text: h.ok || h.unknown ? h.detail : h.svc
            font.pixelSize: Appearance.font.pixelSize.smallie
            color: h.ok || h.unknown ? Appearance.colors.colOnSurfaceVariant : Appearance.colors.colError
        }
    }

    IpcHandler {
        target: "nightServer"
        function state(): string {
            return JSON.stringify({ active: root.active, byLid: root.byLid, byNight: root.byNight, forced: root.forced,
                enabled: root.enabled, userSurfaceOpen: root.userSurfaceOpen, quietAfterSurface: quietAfterSurface.running, lidClosed: root.lidClosed, nightHours: root.nightHours, sunriseHour: root.sunriseHour,
                idle10: idleLong.isIdle, idleLid: idleLid.isIdle, idle3: idleShort.isIdle, events: root.events.length,
                pulse: { active: CookiePulse.active, bass: Math.round(CookiePulse.bass * 100) / 100, consumers: CookiePulse.consumers, low: CookiePulse.debugLow } });
        }
        // preview: show the scene now (any input still ends it)
        function preview(on: string): string {
            root.forced = (on === "on" || on === "true" || on === "1");
            return root.forced ? "on" : "off";
        }
    }
}
