pragma Singleton
// NexusOS design tokens for configs that can't import the nexus singletons (spotlight, and mission with snap in it).
// Source of truth: ~/.local/state/quickshell/user/generated/tokens.json, written by nexus from Appearance.
// Until that file exists (or for any key it lacks) the values fall back to colors.json + the Settings
// defaults below (Appearance.qml: rounding.*, font.pixelSize.*, family from ~/.config/nexusos/config.json).
// All three files are watched, so a theme or font change restyles the surface live.
// One file for both: edit ~/.config/nexusos/shared-qml/Tokens.qml, then run shared-qml/sync.sh.
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: t

    readonly property string genDir: Quickshell.env("HOME") + "/.local/state/quickshell/user/generated"
    property var tj: ({})      // tokens.json
    property var cj: ({})      // colors.json (fallback)
    property var fj: ({})      // nexusos config appearance.fonts (fallback)
    property bool tokensLoaded: false

    FileView {
        id: tokensFile
        path: t.genDir + "/tokens.json"
        blockLoading: true
        printErrors: false     // not written yet = fallbacks
        watchChanges: true
        onFileChanged: { reload(); settled.restart() }
        onLoaded: { try { t.tj = JSON.parse(text()) ?? {}; t.tokensLoaded = true } catch (e) {} }
        onLoadFailed: { t.tj = ({}); t.tokensLoaded = false }
    }
    // a file that doesn't exist yet can't be watched: look for it once a minute until it appears
    Timer { interval: 60000; repeat: true; running: !t.tokensLoaded; onTriggered: tokensFile.reload() }
    // a second write during that read is not announced: read once more when it is quiet
    Timer { id: settled; interval: 300; onTriggered: { tokensFile.reload(); colorsFile.reload() } }
    FileView {
        id: colorsFile
        path: t.genDir + "/colors.json"
        blockLoading: true
        watchChanges: true
        onFileChanged: { reload(); settled.restart() }
        onLoaded: { try { t.cj = JSON.parse(text()) ?? {} } catch (e) {} }
    }
    FileView {
        path: Quickshell.env("HOME") + "/.config/nexusos/config.json"
        blockLoading: true
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: { try { t.fj = JSON.parse(text())?.appearance?.fonts ?? {} } catch (e) {} }
    }

    // ---- colour lookup: tokens.json colors (snake, camel or m3Camel key), then colors.json, then the dark default ----
    function camel(s) { return s.replace(/_([a-z])/g, (m, c) => c.toUpperCase()) }
    function c(key, fb) {
        const tc = t.tj?.colors ?? {}
        const cc = camel(key)
        const v = tc[key] ?? tc[cc] ?? tc["m3" + cc.charAt(0).toUpperCase() + cc.slice(1)] ?? t.cj[key]
        return v ? Qt.color(v) : Qt.color(fb)
    }
    // a derived role published by nexus (colLayer1 …) wins over the local derivation
    function d(name, fallback) { const v = t.tj?.colors?.[name]; return v ? Qt.color(v) : fallback }
    // Appearance ColorUtils.mix: p of a + (1 - p) of b
    function mix(a, b, p) { return Qt.rgba(a.r * p + b.r * (1 - p), a.g * p + b.g * (1 - p), a.b * p + b.b * (1 - p), a.a * p + b.a * (1 - p)) }

    // material roles
    readonly property color m3background: c("background", "#131315")
    readonly property color m3onBackground: c("on_background", "#e4e2e3")
    readonly property color m3surfaceContainerLow: c("surface_container_low", "#1b1b1d")
    readonly property color m3surfaceContainer: c("surface_container", "#1f1f21")
    readonly property color m3surfaceContainerHigh: c("surface_container_high", "#2a2a2b")
    readonly property color m3surfaceContainerHighest: c("surface_container_highest", "#353436")
    readonly property color m3onSurface: c("on_surface", "#e4e2e3")
    readonly property color m3onSurfaceVariant: c("on_surface_variant", "#c8c6c7")
    readonly property color m3outline: c("outline", "#929092")
    readonly property color m3outlineVariant: c("outline_variant", "#474648")
    readonly property color m3primary: c("primary", "#c2c6d6")
    readonly property color m3onPrimary: c("on_primary", "#2b303c")
    readonly property color m3secondaryContainer: c("secondary_container", "#44474f")
    readonly property color m3onSecondaryContainer: c("on_secondary_container", "#e1e2ec")
    readonly property color m3tertiary: c("tertiary", "#bfc6dc")
    readonly property color m3error: c("error", "#ffb4ab")
    readonly property color m3errorContainer: c("error_container", "#93000a")
    readonly property color m3onErrorContainer: c("on_error_container", "#ffdad6")
    readonly property color m3shadow: c("shadow", "#000000")

    // Settings roles (same derivation as Appearance.colors, opaque: contentTransparency 0)
    readonly property color colLayer0: d("colLayer0", m3background)       // may be translucent; windows use m3background
    readonly property color colOnLayer0: d("colOnLayer0", m3onBackground)
    readonly property color colLayer1: d("colLayer1", m3surfaceContainerLow)
    readonly property color colOnLayer1: d("colOnLayer1", m3onSurfaceVariant)
    readonly property color colLayer1Hover: d("colLayer1Hover", mix(colLayer1, colOnLayer1, 0.92))
    readonly property color colLayer1Active: d("colLayer1Active", mix(colLayer1, colOnLayer1, 0.85))
    readonly property color colLayer2: d("colLayer2", m3surfaceContainer)
    readonly property color colOnLayer2: d("colOnLayer2", m3onSurface)
    readonly property color colLayer2Hover: d("colLayer2Hover", mix(colLayer2, colOnLayer2, 0.90))
    readonly property color colSubtext: d("colSubtext", m3outline)
    readonly property color colPrimary: d("colPrimary", m3primary)
    readonly property color colOnPrimary: d("colOnPrimary", m3onPrimary)
    readonly property color colSecondaryContainer: d("colSecondaryContainer", m3secondaryContainer)
    readonly property color colOnSecondaryContainer: d("colOnSecondaryContainer", m3onSecondaryContainer)
    // chosen item (Appearance.colors: 3:1 against any surface); everything drawn on it uses colOnSelected
    readonly property color colSelected: d("colSelected", m3primary)
    readonly property color colOnSelected: d("colOnSelected", m3onPrimary)
    readonly property color colFocus: d("colFocus", m3primary)
    readonly property color colOutlineVariant: d("colOutlineVariant", m3outlineVariant)
    readonly property color colHairline: d("colHairline", Qt.alpha(m3outlineVariant, 0.5))
    readonly property color colError: d("colError", m3error)
    // success: the palette's tertiary tone/chroma on a fixed green hue (never reads as red in warm palettes)
    readonly property color colSuccess: d("colSuccess", Qt.hsla(0.36, Math.max(0.35, m3tertiary.hslSaturation), m3tertiary.hslLightness, 1))

    // card = SettingsGroup surface
    readonly property QtObject card: QtObject {
        readonly property color color: t.tj?.card?.color ? Qt.color(t.tj.card.color) : t.d("colCard", t.m3surfaceContainer)
        readonly property color border: t.tj?.card?.border ? Qt.color(t.tj.card.border) : t.d("colCardBorder", t.colHairline)
        readonly property int radius: t.tj?.card?.radius ?? t.radius.card
    }

    // ---- metrics (Appearance defaults, overridden key by key by tokens.json) ----
    readonly property var radius: {
        const r = Object.assign({ unsharpen: 2, unsharpenmore: 6, verysmall: 8, small: 12, normal: 17, large: 23, verylarge: 30,
                                  full: 9999, window: 18, card: 12, field: 8 }, t.tj?.radius ?? {})
        r.windowRounding = r.window
        return r
    }
    readonly property var pixelSize: Object.assign({ smallest: 12, smaller: 12, smallie: 13, small: 15, normal: 16, large: 17,
                                                     larger: 19, huge: 22, hugeass: 23, title: 22 }, t.tj?.pixelSize ?? {})
    readonly property var size: Object.assign({ header: 48, control: 34, field: 36, navRow: 40 }, t.tj?.size ?? {})
    // ---- motion: Appearance.motionScale from tokens.json (Settings > Typography & motion; 0 = Reduce
    // motion = instant). Same durations / curves as Appearance.animation.motion and animationCurves; use
    // Anim.qml / CAnim.qml, or ms(n) for a hand-tuned length (DMS Theme.motionMs, omarchy Style.duration).
    // tokens.json motion: { scale, reduce, reducedFade, durations, curves } (nexus Appearance, since 12:16);
    // older files only have the top-level motionScale. Reduce motion (nexus rule): movement is instant,
    // opacity / colour keep a short linear fade of reducedFade ms (Anim.qml / CAnim.qml apply it).
    readonly property var tm: t.tj?.motion ?? ({})
    readonly property real motionScale: Math.max(0, tm.scale ?? t.tj?.motionScale ?? 1)
    readonly property bool reduceMotion: tm.reduce ?? (motionScale <= 0)
    readonly property int reducedFade: tm.reducedFade ?? 150
    function ms(base) { return Math.max(0, Math.round(base * motionScale)) }
    readonly property var motion: Object.assign({ small: 160, normal: 240, large: 320, extraLarge: 480, fastSpatial: 260, defaultSpatial: 320,
                                                  slowSpatial: 420, fastEffects: 120, defaultEffects: 180, slowEffects: 240, enter: 250, exit: 200 },
                                                t.tm.durations ?? {})
    readonly property var curves: Object.assign({
        expressiveFastSpatial: [0.30, 1.16, 0.22, 1.00, 1, 1], expressiveDefaultSpatial: [0.30, 1.12, 0.22, 1.00, 1, 1],
        expressiveSlowSpatial: [0.32, 1.12, 0.30, 1.00, 1, 1], expressiveEffects: [0.34, 0.80, 0.34, 1.00, 1, 1],
        expressiveFastEffects: [0.31, 0.94, 0.34, 1.00, 1, 1], expressiveSlowEffects: [0.34, 0.88, 0.34, 1.00, 1, 1],
        emphasized: [0.05, 0, 2 / 15, 0.06, 1 / 6, 0.4, 5 / 24, 0.82, 0.25, 1, 1, 1],
        emphasizedAccel: [0.3, 0, 0.8, 0.15, 1, 1], emphasizedDecel: [0.05, 0.7, 0.1, 1, 1, 1],
        standard: [0.2, 0, 0, 1, 1, 1], standardAccel: [0.3, 0, 1, 1, 1, 1], standardDecel: [0, 0, 0, 1, 1, 1] }, t.tm.curves ?? {})

    // ---- NexusOS style (tokens.json `style`, written by nexus services/theme): surface kind, border, shadow, decor.
    // Defaults = the NexusOS style (opaque tonal panel, 1 px hairline, soft shadow).
    readonly property var style: Object.assign({ id: "nexusos", isDefault: true, shape: "cookie", surface: "tonal", glass: false,
                                                 panelOpacity: 1, cardOpacity: 1, blur: false, border: 1, borderRole: "hairline",
                                                 shadow: "soft", shadowOffset: 0, shadowColor: "", motion: "spring", density: "comfy",
                                                 titleCase: "none", decor: {} }, t.tj?.style ?? {})
    readonly property color panelColor: t.style.glass ? Qt.alpha(t.m3background, t.tj?.darkmode === false ? Math.max(0.72, t.style.panelOpacity) : t.style.panelOpacity) : t.m3background
    // Glass: the inner results pane is nearly clear so the blurred wallpaper shows (dark); light keeps contrast
    readonly property color paneColor: t.style.glass ? Qt.alpha(t.m3surfaceContainerLow, t.tj?.darkmode === false ? 0.6 : t.style.cardOpacity * 0.5)
        : (t.style.surface === "ink" || t.style.surface === "flat") ? t.m3background : t.m3surfaceContainerLow
    readonly property color panelBorder: t.style.borderRole === "ink" ? t.m3onSurface : t.style.borderRole === "outline" ? t.m3outline
        : t.style.borderRole === "glass" ? Qt.alpha(t.m3onSurface, 0.14) : t.colHairline
    readonly property real borderWidth: t.style.border ?? 1
    readonly property var iconSize: Object.assign({ small: 18, normal: 20, large: 22 }, t.tj?.iconSize ?? {})
    readonly property var font: Object.assign({ main: t.fj.main ?? "Google Sans Flex", title: t.fj.title ?? "Google Sans Flex",
                                                mono: t.fj.monospace ?? "JetBrains Mono NF", icon: "Material Symbols Rounded" },
                                              t.tj?.font ?? {})
}
