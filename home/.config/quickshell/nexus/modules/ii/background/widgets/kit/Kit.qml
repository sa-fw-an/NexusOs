pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.modules.common
import qs.modules.common.functions
import qs.services.media
import qs.services.pulse

/**
 * Design tokens for NexusOS desktop widgets (see ~/.config/nexusos/DESIGN.md).
 * Colours only from Appearance / m3 roles. Honors appearance.widgetStyle:
 *   "base"      neutral surfaces, accent only on icons/values
 *   "colourful" tinted containers
 */
Singleton {
    id: root
    // Colour objects every widget reads (Kit.c = Appearance.colors, Kit.m = Appearance.m3colors).
    // previewPalette "light" swaps in a light M3 scheme for render checks without touching the
    // shell theme (IPC: desktopWidgets previewPalette light|off).
    property string previewPalette: "off"
    readonly property var c: previewPalette === "light" ? lightColors : Appearance.colors
    readonly property var m: previewPalette === "light" ? lightM3 : Appearance.m3colors
    property QtObject lightM3: QtObject {
        property bool darkmode: false
        property color m3onSurface: "#191c20"
        property color m3surface: "#f9f9ff"
        property color m3surfaceContainer: "#ededf4"
        property color m3surfaceContainerHigh: "#e7e8ee"
        property color m3surfaceContainerHighest: "#e2e2e9"
        property color m3secondary: "#565f71"
        property color m3tertiary: "#705575"
        property color m3error: "#ba1a1a"
        property color m3inverseSurface: "#2e3036"
        property color m3inverseOnSurface: "#eff0f7"
    }
    property QtObject lightColors: QtObject {
        property color colPrimary: "#415f91"
        property color colOnPrimary: "#ffffff"
        property color colPrimaryHover: "#4d6a9b"
        property color colPrimaryContainer: "#d6e3ff"
        property color colOnPrimaryContainer: "#284777"
        property color colSecondary: "#565f71"
        property color colSecondaryContainer: "#dae2f9"
        property color colOnSecondaryContainer: "#3e4759"
        property color colTertiary: "#705575"
        property color colTertiaryContainer: "#fad8fd"
        property color colOnTertiaryContainer: "#573e5c"
        property color colError: "#ba1a1a"
        property color colOnError: "#ffffff"
        property color colErrorContainer: "#ffdad6"
        property color colOnErrorContainer: "#93000a"
        property color colSuccess: Qt.hsla(0.36, 0.35, 0.36, 1)
        property color colShadow: Qt.rgba(0, 0, 0, 0.3)
        property color colTooltip: "#2e3036"
        property color colOnTooltip: "#eff0f7"
        property color colOnSurfaceVariant: "#44474e"
        property color colCard: "#ededf4"
        property color colCardBorder: "#d3d4dc"
        property color colLayer2: "#e7e8ee"
        property color colLayer2Hover: "#dfe0e6"
    }
    readonly property bool colourful: (Config.options.appearance?.widgetStyle ?? "base") === "colourful"
    readonly property bool dark: root.m.darkmode

    // type
    readonly property string fontUi: Appearance.font.family.main // Settings > Typography (was "Inter")
    readonly property string fontNum: Appearance.font.family.numbers   // lock-screen numerals
    readonly property string fontMono: Appearance.font.family.monospace

    // shape
    readonly property int radius: 16
    readonly property color hairline: Qt.alpha(root.m.m3onSurface, 0.10)

    // motion (120-260 ms, OutCubic; shapes morph with their own spring)
    // scaled by the shared motion system (Appearance.animation.motion; reduce motion = instant)
    readonly property int fast: Appearance.animation.motion.scaled(140)
    readonly property int med: Appearance.animation.motion.scaled(200)
    readonly property int slow: Appearance.animation.motion.scaled(260)

    // surfaces
    readonly property color card: colourful ? ColorUtils.mix(root.c.colPrimaryContainer, root.m.m3surfaceContainer, 0.28) : root.m.m3surfaceContainer
    readonly property color well: colourful ? ColorUtils.mix(root.c.colPrimaryContainer, root.m.m3surfaceContainerHigh, 0.45) : root.m.m3surfaceContainerHigh
    readonly property color text: root.m.m3onSurface
    readonly property color subtext: root.c.colOnSurfaceVariant

    // ink skin duotone
    readonly property color paper: root.m.m3surface
    readonly property color ink: root.m.m3onSurface

    // role: "primary" | "secondary" | "tertiary" | "error"
    function container(role) {
        if (role === "error") return root.c.colErrorContainer;
        if (!colourful) return root.m.m3surfaceContainerHighest;
        return role === "secondary" ? root.c.colSecondaryContainer
             : role === "tertiary" ? root.c.colTertiaryContainer
             : root.c.colPrimaryContainer;
    }
    function onContainer(role) {
        if (role === "error") return root.c.colOnErrorContainer;
        if (!colourful) return accent(role);
        return role === "secondary" ? root.c.colOnSecondaryContainer
             : role === "tertiary" ? root.c.colOnTertiaryContainer
             : root.c.colOnPrimaryContainer;
    }
    function accent(role) {
        return role === "error" ? root.c.colError
             : role === "secondary" ? root.c.colSecondary
             : role === "tertiary" ? root.c.colTertiary
             : root.c.colPrimary;
    }
    // state dots: good = primary, warn = tertiary, bad = error, off = muted
    // success / error roles (until shared named roles land): success = tertiary, error = error
    function stateColor(level) {
        return level === "good" ? root.c.colSuccess
             : level === "warn" ? root.m.m3secondary
             : level === "bad" ? root.m.m3error
             : Qt.alpha(root.c.colOnSurfaceVariant, 0.4);
    }
    function mix(a, b, t) { return ColorUtils.mix(a, b, t); }

    // Cookie Pulse (shared service services/pulse/CookiePulse.qml; widgets acquire() while live)
    readonly property bool pulseOn: Config.options.background.widgets.cookiePulse ?? true
    readonly property real bass: pulseOn ? CookiePulse.bass : 0
    // perf switches for profiling (IPC desktopWidgets perf <swell|spin> <true|false>)
    property bool perfSwell: true
    property bool perfSpin: true
}
