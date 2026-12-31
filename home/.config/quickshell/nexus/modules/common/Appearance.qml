import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common.functions
import qs.modules.common.store
pragma Singleton
pragma ComponentBehavior: Bound

Singleton {
    id: root
    property QtObject m3colors
    property QtObject animation
    property QtObject animationCurves
    property QtObject colors
    property QtObject rounding
    property QtObject font
    property QtObject sizes
    // NexusOS spacing scale (DMS root.style.qml spacingXXS..XL): use these for spacing / margins / padding
    readonly property QtObject spacing: QtObject {
        readonly property int xxs: root.style.space(2)
        readonly property int xs: root.style.space(4)
        readonly property int s: root.style.space(8)
        readonly property int m: root.style.space(12)
        readonly property int l: root.style.space(16)  // row / card insets (RULES)
        readonly property int xl: root.style.space(24)
    }
    property string syntaxHighlightingTheme
    // motion scale for every shared animation preset below (Settings > Typography & motion).
    // appearance.motion.scale multiplies durations (0.5 = faster, 2 = slower). Components with their own
    // durations can multiply by it too.
    // DMS root.style.qml motionOff vs reduceMotion; Apple HIG "replace with a dissolve": Reduce motion
    // removes MOVEMENT only. motionScale is 0 then (spatial, emphasized and standard motion are instant), but
    // effects (opacity / colour: Anim *Effects types, CAnim, elementMoveFast) keep a short linear fade
    // through animation.motion.effect(ms), so changes stay perceivable.
    readonly property bool reduceMotion: (Config.options?.appearance?.motion?.reduce ?? false) || root.style.motionProfile === "none"
    readonly property real motionScale: reduceMotion ? 0
        : Math.max(0.25, Math.min(3, Config.options?.appearance?.motion?.scale ?? 1)) * (root.style.isDefault ? 1 : root.style.motionSpeed)
    // shell text size (Settings > Accessibility > Large text, Typography > Text size). 1 = default.
    readonly property real fontScale: Math.max(0.8, Math.min(1.6, Config.options?.appearance?.fontScale ?? 1)) // port: Anim/CAnim and spring Behaviors read this
    // a fixed size that holds text: grows with Large text, never shrinks
    readonly property real textRoom: Math.max(1, root.fontScale)
    function room(px: real): int { return Math.round(px * root.textRoom); }
    function px(size: real): int { return Math.round(size * root.fontScale); } // a text size outside the ramp
    function cardPx(size: real): int { return Math.round(size * Math.min(1.25, root.fontScale)); } // the same on a card whose size is fixed

    // Transparency. The quadratic functions were derived from analysis of hand-picked transparency values.
    ColorQuantizer {
        id: wallColorQuant
        property string wallpaperPath: Config.options.background.wallpaperPath
        property bool wallpaperIsVideo: /\.(mp4|webm|mkv|avi|mov)$/i.test(wallpaperPath)
        source: FileUtils.fileUrl(wallpaperIsVideo ? Config.options.background.thumbnailPath : Config.options.background.wallpaperPath) // "#" and "?" can be in a name
        depth: 0 // 2^0 = 1 color
        rescaleSize: 10
    }
    property real wallpaperVibrancy: { // no colour while the picture loads or when it is gone: not NaN, every layer is drawn with it
        const c = wallColorQuant.colors[0];
        return c ? (c.hslSaturation + c.hslLightness) / 2 : 0.5;
    }
    property real autoBackgroundTransparency: { // y = 0.5768x^2 - 0.759x + 0.2896
        let x = wallpaperVibrancy
        let y = 0.5768 * (x * x) - 0.759 * (x) + 0.2896
        return Math.max(0, Math.min(0.22, y)) - 0.12 * (m3colors.darkmode ? 0 : 1)
    }
    property real autoContentTransparency: 0.9
    // an edge fade runs into the colour of the ground; on a see-through ground that colour is a visible band, so there is none
    readonly property bool edgeFades: !root.style.glass && root.backgroundTransparency === 0
    property real backgroundTransparency: root.style.glass ? 0 : Config?.options.appearance.transparency.enable ? Config?.options.appearance.transparency.automatic ? autoBackgroundTransparency : Config?.options.appearance.transparency.backgroundTransparency : 0
    property real contentTransparency: Config?.options.appearance.transparency.automatic ? autoContentTransparency : Config?.options.appearance.transparency.contentTransparency

    // Settings > Accessibility > High contrast (the GNOME key; MaterialThemeLoader reads it). Text 7:1, lines and edges in the
    // ink of the text; the other shells get it with tokens.json, GTK 4 apps from the same key (matugen/templates/gtk-4.0)
    property bool highContrast: false
    function strongLines(): void { // after a palette is applied
        const all = root.colors.itemSurfaces;
        for (const n of ["m3onSurface", "m3onBackground"]) root.m3colors[n] = root.readableInk(root.m3colors[n], all, 7.05);
        root.m3colors.m3onSurfaceVariant = root.readableInk(root.m3colors.m3onSurfaceVariant, all, 7.05);
        root.m3colors.m3outline = root.readableInk(root.m3colors.m3onSurfaceVariant, all, 4.55);
        root.m3colors.m3outlineVariant = root.readableInk(root.m3colors.m3onSurface, all, 21); // black or white: used at half strength in many places
        for (const n of ["primary", "secondary", "tertiary", "error"]) { // values, links and error messages are written in them
            const on = "m3on" + n[0].toUpperCase() + n.slice(1);
            root.m3colors["m3" + n] = root.readableInk(root.m3colors["m3" + n], all, 7.05);
            root.m3colors[on] = root.readableInk(root.m3colors[on], [root.m3colors["m3" + n]], 7.05);
        }
    }

    // WCAG 2 contrast. A translucent surface (Glass) counts as if it lay on mid grey.
    function luminance(c: color): real {
        const channel = v => v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4);
        const under = 0.5 * (1 - c.a);
        return 0.2126 * channel(c.r * c.a + under) + 0.7152 * channel(c.g * c.a + under) + 0.0722 * channel(c.b * c.a + under);
    }
    function contrast(a: color, b: color): real {
        const x = root.luminance(a), y = root.luminance(b);
        return (Math.max(x, y) + 0.05) / (Math.min(x, y) + 0.05);
    }
    // `ink` mixed towards black or white, whichever reads better there, in 5 % steps until it has `ratio` on all `surfaces`
    // (4.5:1 = WCAG AA for text, 3:1 for shapes that say which item is chosen or focused)
    function readableInk(ink: color, surfaces: var, ratio = 4.55): color { // a little over 4.5: colours are rounded to 8 bits
        const from = Qt.color(ink), list = surfaces.map(s => Qt.color(s));
        const worst = c => Math.min(...list.map(s => root.contrast(c, s)));
        const to = worst(Qt.rgba(0, 0, 0, 1)) >= worst(Qt.rgba(1, 1, 1, 1)) ? 0 : 1;
        for (let k = 1; k > 0; k -= 0.05) {
            const c = Qt.rgba(from.r * k + to * (1 - k), from.g * k + to * (1 - k), from.b * k + to * (1 - k), 1);
            if (worst(c) >= ratio) return c;
        }
        return Qt.rgba(to, to, to, 1);
    }

    // `ink` mixed into `base`: the first tint that stands out by `ratio` on all `surfaces` and still carries readable words,
    // or the best there is. A see-through surface (Glass) counts twice, over a dark and over a light picture
    function tint(base: color, ink: color, surfaces: var, ratio: real): color {
        const from = Qt.color(base), list = [];
        for (const s of surfaces.map(s => Qt.color(s)))
            for (const u of s.a > 0.99 ? [s] : root.style.glass ? (root.m3colors.darkmode ? [0.1, 0.85] : [0.3, 0.95]).map(v => Qt.rgba(v, v, v, 1)) : [Qt.color(root.m3colors.m3background)])
                list.push(Qt.rgba(s.r * s.a + u.r * (1 - s.a), s.g * s.a + u.g * (1 - s.a), s.b * s.a + u.b * (1 - s.a), 1));
        let best = from, most = 0;
        for (const to of [Qt.color(ink), Qt.darker(ink, 6), Qt.darker(ink, 20)]) { // darker: where the surface itself is too light for white words (Pastel)
            if (most >= ratio - 0.04) break;
            for (let k = 0.1; k < 0.9; k += 0.01) {
                const c = Qt.rgba(from.r * (1 - k) + to.r * k, from.g * (1 - k) + to.g * k, from.b * (1 - k) + to.b * k, 1);
                if (root.contrast(c, root.m3colors.darkmode ? "white" : "black") < 4.6) continue;
                const worst = Math.min(...list.map(s => root.contrast(c, s)));
                if (worst > most) { best = c; most = worst; }
                if (worst >= ratio) break;
            }
        }
        return best;
    }

    m3colors: QtObject {
        property bool darkmode: true
        property bool transparent: false
        property color m3background: "#141313"
        property color m3onBackground: "#e6e1e1"
        property color m3surface: "#141313"
        property color m3surfaceDim: "#141313"
        property color m3surfaceBright: "#3a3939"
        property color m3surfaceContainerLowest: "#0f0e0e"
        property color m3surfaceContainerLow: "#1c1b1c"
        property color m3surfaceContainer: "#201f20"
        property color m3surfaceContainerHigh: "#2b2a2a"
        property color m3surfaceContainerHighest: "#363435"
        property color m3onSurface: "#e6e1e1"
        property color m3surfaceVariant: "#49464a"
        property color m3onSurfaceVariant: "#cbc5ca"
        property color m3inverseSurface: "#e6e1e1"
        property color m3inverseOnSurface: "#313030"
        property color m3outline: "#948f94"
        property color m3outlineVariant: "#49464a"
        property color m3shadow: "#000000"
        property color m3scrim: "#000000"
        property color m3surfaceTint: "#cbc4cb"
        property color m3primary: "#cbc4cb"
        property color m3onPrimary: "#322f34"
        property color m3primaryContainer: "#2d2a2f"
        property color m3onPrimaryContainer: "#bcb6bc"
        property color m3inversePrimary: "#615d63"
        property color m3secondary: "#cac5c8"
        property color m3onSecondary: "#323032"
        property color m3secondaryContainer: "#4d4b4d"
        property color m3onSecondaryContainer: "#ece6e9"
        property color m3tertiary: "#d1c3c6"
        property color m3onTertiary: "#372e30"
        property color m3tertiaryContainer: "#31292b"
        property color m3onTertiaryContainer: "#c1b4b7"
        property color m3error: "#ffb4ab"
        property color m3onError: "#690005"
        property color m3errorContainer: "#93000a"
        property color m3onErrorContainer: "#ffdad6"
        property color m3primaryFixed: "#e7e0e7"
        property color m3primaryFixedDim: "#cbc4cb"
        property color m3onPrimaryFixed: "#1d1b1f"
        property color m3onPrimaryFixedVariant: "#49454b"
        property color m3secondaryFixed: "#e6e1e4"
        property color m3secondaryFixedDim: "#cac5c8"
        property color m3onSecondaryFixed: "#1d1b1d"
        property color m3onSecondaryFixedVariant: "#484648"
        property color m3tertiaryFixed: "#eddfe1"
        property color m3tertiaryFixedDim: "#d1c3c6"
        property color m3onTertiaryFixed: "#211a1c"
        property color m3onTertiaryFixedVariant: "#4e4447"
        property color m3success: "#B5CCBA"
        property color m3onSuccess: "#213528"
        property color m3successContainer: "#374B3E"
        property color m3onSuccessContainer: "#D1E9D6"
        property color term0: "#EDE4E4"
        property color term1: "#B52755"
        property color term2: "#A97363"
        property color term3: "#AF535D"
        property color term4: "#A67F7C"
        property color term5: "#B2416B"
        property color term6: "#8D76AD"
        property color term7: "#272022"
        property color term8: "#0E0D0D"
        property color term9: "#B52755"
        property color term10: "#A97363"
        property color term11: "#AF535D"
        property color term12: "#A67F7C"
        property color term13: "#B2416B"
        property color term14: "#8D76AD"
        property color term15: "#221A1A"
    }

    colors: QtObject {
        // every surface an item can lie on, hover included
        readonly property list<color> itemSurfaces: [
            m3colors.m3background, m3colors.m3surfaceContainerLow, m3colors.m3surfaceContainer, m3colors.m3surfaceContainerHigh, m3colors.m3surfaceContainerHighest,
            ColorUtils.mix(m3colors.m3surfaceContainerLow, m3colors.m3onSurfaceVariant, 0.92), ColorUtils.mix(m3colors.m3surfaceContainer, m3colors.m3onSurface, 0.90),
            ColorUtils.mix(m3colors.m3surfaceContainerHigh, m3colors.m3onSurface, 0.90)]
        // Small grey text: the palette's outline, moved just enough for 4.5:1 on every surface (same steps as preset_theme.py readable())
        property color colSubtext: root.readableInk(m3colors.m3outline, itemSurfaces, root.highContrast ? 7.05 : 4.55)
        // The one rule for item states, on any surface, in every palette and style:
        //   selected  colSelected fill, colOnSelected for all text and icons on it (3:1 against the surface, 4.5:1 for the text)
        //             = what Return acts on, one of a few small segments, marked text
        //   current   colCurrent tint, colOnCurrent label in medium weight, colCurrentIcon on a filled icon
        //             = where I am (page, tab, open chat, value in use) and tiles that are on: always quieter than a button to press (high contrast: as selected)
        //   focused   2 px ring: colFocus, or colOnSelected inside a selected item
        //   hover     colStateHover over whatever is there      disabled  content at 38 %, no state layer; the reason stays readable
        // secondaryContainer is a tint for passive things (tracks, badges): against a light surface it has only 1.1 to 1.2:1.
        property color colSelected: root.readableInk(root.style.ink ? m3colors.m3secondaryContainer : m3colors.m3primary, itemSurfaces, root.highContrast ? 7.05 : root.style.ink ? 4.55 : 3) // ink: a middle grey carries neither black nor white words
        property color colOnSelected: root.readableInk(root.style.ink ? m3colors.m3onSecondaryContainer : m3colors.m3onPrimary, [colSelected, colSelectedHover], root.highContrast ? 7.05 : 4.55)
        property color colSelectedHover: ColorUtils.mix(colSelected, root.highContrast ? m3colors.m3onSurface : m3colors.m3background, 0.9)
        property color colCurrent: root.highContrast ? colSelected : root.style.glass && m3colors.darkmode ? m3colors.m3primaryContainer : root.tint(root.style.glass ? m3colors.m3primaryContainer : m3colors.m3background, m3colors.m3primary, [m3colors.m3background, m3colors.m3surfaceContainerLow, m3colors.m3surfaceContainer].concat(root.style.glass ? [] : [colLayer1, colCard]), 1.5)
        property color colCurrentHover: root.highContrast ? colSelectedHover : ColorUtils.mix(colCurrent, colOnCurrent, 0.94)
        property color colOnCurrent: root.highContrast ? colOnSelected : root.readableInk(m3colors.m3onSurface, [colCurrent], 5.1) // 4.5 under the pointer
        property color colCurrentIcon: root.highContrast ? colOnSelected : root.readableInk(m3colors.m3primary, [colCurrent], 4.55)
        property color colFocus: root.readableInk(m3colors.m3primary, itemSurfaces, root.highContrast ? 4.55 : 3)
        // Layer 0
        property color colLayer0Base: ColorUtils.mix(m3colors.m3background, m3colors.m3primary, Config.options.appearance.extraBackgroundTint ? 0.99 : 1)
        property color colLayer0: ColorUtils.transparentize(colLayer0Base, root.backgroundTransparency)
        property color colOnLayer0: m3colors.m3onBackground
        // Hover / press on any layer: the content colour at 8 % / 12 % over whatever is underneath (M3 state layers, as
        // widgets/HoverLayer.qml), so they show on every surface, light or dark, whatever the transparency settings
        readonly property color colStateHover: Qt.alpha(m3colors.m3onSurface, 0.08)
        readonly property color colStateActive: Qt.alpha(m3colors.m3onSurface, 0.12)
        property color colLayer0Hover: colStateHover
        property color colLayer0Active: colStateActive
        property color colLayer0Border: root.highContrast ? m3colors.m3outline : ColorUtils.mix(root.m3colors.m3outlineVariant, colLayer0, 0.4)
        // Layer 1
        property color colLayer1Base: m3colors.m3surfaceContainerLow
        property color colLayer1: root.style.glass ? m3colors.m3surfaceContainerLow : ColorUtils.solveOverlayColor(colLayer0Base, colLayer1Base, 1 - root.contentTransparency);
        property color colOnLayer1: root.readableInk(m3colors.m3onSurfaceVariant, itemSurfaces, root.highContrast ? 7.05 : 4.55) // unchanged unless a style or palette makes it too faint
        property color colOnLayer1Inactive: ColorUtils.mix(colOnLayer1, colLayer1, 0.45);
        property color colLayer1Hover: colStateHover
        property color colLayer1Active: colStateActive
        readonly property color colLayer1MixHover: ColorUtils.transparentize(ColorUtils.mix(colLayer1, colOnLayer1, 0.92), root.contentTransparency) // only mixed into the filled roles below
        readonly property color colLayer1MixActive: ColorUtils.transparentize(ColorUtils.mix(colLayer1, colOnLayer1, 0.85), root.contentTransparency)
        // Layer 2
        property color colLayer2Base: m3colors.m3surfaceContainer
        property color colLayer2: root.style.glass ? m3colors.m3surfaceContainer : ColorUtils.solveOverlayColor(colLayer1Base, colLayer2Base, 1 - root.contentTransparency)
        property color colLayer2Hover: colStateHover
        property color colLayer2Active: colStateActive
        property color colLayer2Disabled: ColorUtils.solveOverlayColor(colLayer1Base, ColorUtils.mix(colLayer2Base, m3colors.m3background, 0.8), 1 - root.contentTransparency);
        property color colOnLayer2: m3colors.m3onSurface;
        property color colOnLayer2Disabled: ColorUtils.mix(colOnLayer2, m3colors.m3background, 0.4);
        // Layer 3
        property color colLayer3Base: m3colors.m3surfaceContainerHigh
        property color colLayer3: ColorUtils.solveOverlayColor(colLayer2Base, colLayer3Base, 1 - root.contentTransparency)
        property color colLayer3Hover: colStateHover
        property color colLayer3Active: colStateActive
        property color colOnLayer3: m3colors.m3onSurface;
        // Layer 4
        property color colLayer4Base: m3colors.m3surfaceContainerHighest
        property color colLayer4: ColorUtils.solveOverlayColor(colLayer3Base, colLayer4Base, 1 - root.contentTransparency)
        property color colLayer4Hover: colStateHover
        property color colLayer4Active: colStateActive
        property color colOnLayer4: m3colors.m3onSurface;
        // Primary
        property color colPrimary: m3colors.m3primary
        property color colOnPrimary: m3colors.m3onPrimary
        property color colPrimaryHover: ColorUtils.mix(colors.colPrimary, colLayer1MixHover, 0.87)
        property color colPrimaryActive: ColorUtils.mix(colors.colPrimary, colLayer1MixActive, 0.7)
        property color colPrimaryContainer: m3colors.m3primaryContainer
        property color colPrimaryContainerHover: ColorUtils.mix(colors.colPrimaryContainer, colors.colOnPrimaryContainer, 0.9)
        property color colPrimaryContainerActive: ColorUtils.mix(colors.colPrimaryContainer, colors.colOnPrimaryContainer, 0.8)
        property color colOnPrimaryContainer: m3colors.m3onPrimaryContainer
        // Secondary
        property color colSecondary: m3colors.m3secondary
        property color colSecondaryHover: ColorUtils.mix(m3colors.m3secondary, colLayer1MixHover, 0.85)
        property color colSecondaryActive: ColorUtils.mix(m3colors.m3secondary, colLayer1MixActive, 0.4)
        property color colOnSecondary: m3colors.m3onSecondary
        property color colSecondaryContainer: m3colors.m3secondaryContainer
        property color colSecondaryContainerHover: ColorUtils.mix(m3colors.m3secondaryContainer, m3colors.m3onSecondaryContainer, 0.90)
        property color colSecondaryContainerActive: ColorUtils.mix(m3colors.m3secondaryContainer, m3colors.m3onSecondaryContainer, 0.54)
        // the empty part of a gauge, slider or progress bar
        property color colTrack: root.style.ink ? ColorUtils.mix(m3colors.m3onSurface, m3colors.m3background, 0.25) : m3colors.m3secondaryContainer
        // words, icons and fills on a track or on the plain ground. In Ink onSecondaryContainer is the paper itself
        property color colOnTrack: root.style.ink ? root.readableInk(colOnLayer1, [colTrack, root.m3colors.m3background]) : colOnSecondaryContainer
        property color colOnSecondaryContainer: root.readableInk(m3colors.m3onSecondaryContainer, [m3colors.m3secondaryContainer])
        // Tertiary
        property color colTertiary: m3colors.m3tertiary
        property color colTertiaryHover: ColorUtils.mix(m3colors.m3tertiary, colLayer1MixHover, 0.85)
        property color colTertiaryActive: ColorUtils.mix(m3colors.m3tertiary, colLayer1MixActive, 0.4)
        property color colTertiaryContainer: m3colors.m3tertiaryContainer
        property color colTertiaryContainerHover: ColorUtils.mix(m3colors.m3tertiaryContainer, m3colors.m3onTertiaryContainer, 0.90)
        property color colTertiaryContainerActive: ColorUtils.mix(m3colors.m3tertiaryContainer, colLayer1MixActive, 0.54)
        property color colOnTertiary: m3colors.m3onTertiary
        property color colOnTertiaryContainer: m3colors.m3onTertiaryContainer
        // Surface
        property color colBackgroundSurfaceContainer: ColorUtils.transparentize(m3colors.m3surfaceContainer, root.backgroundTransparency)
        property color colSurfaceContainerLow: ColorUtils.solveOverlayColor(m3colors.m3background, m3colors.m3surfaceContainerLow, 1 - root.contentTransparency)
        property color colSurfaceContainer: ColorUtils.solveOverlayColor(m3colors.m3surfaceContainerLow, m3colors.m3surfaceContainer, 1 - root.contentTransparency)
        property color colSurfaceContainerHigh: ColorUtils.solveOverlayColor(m3colors.m3surfaceContainer, m3colors.m3surfaceContainerHigh, 1 - root.contentTransparency)
        property color colSurfaceContainerHighest: ColorUtils.solveOverlayColor(m3colors.m3surfaceContainerHigh, m3colors.m3surfaceContainerHighest, 1 - root.contentTransparency)
        property color colSurfaceContainerHighestHover: ColorUtils.mix(m3colors.m3surfaceContainerHighest, m3colors.m3onSurface, 0.95)
        property color colSurfaceContainerHighestActive: ColorUtils.mix(m3colors.m3surfaceContainerHighest, m3colors.m3onSurface, 0.85)
        property color colOnSurface: m3colors.m3onSurface
        property color colOnSurfaceVariant: colOnLayer1
        // Misc
        property color colTooltip: m3colors.m3inverseSurface
        property color colOnTooltip: m3colors.m3inverseOnSurface
        property color colScrim: ColorUtils.transparentize(m3colors.m3scrim, 0.5)
        property color colShadow: root.style.shadow === "hard" ? (m3colors.darkmode ? m3colors.m3outline : m3colors.m3onSurface)
            : root.style.shadow === "glow" ? Qt.alpha(m3colors.m3primary, 0.35) : ColorUtils.transparentize(m3colors.m3shadow, 0.7)
        property color colOutline: m3colors.m3outline
        property color colOutlineVariant: m3colors.m3outlineVariant
        // NexusOS shared status roles: success = tertiary hue moved to green, error = m3error
        property color colSuccess: root.readableInk(Qt.hsla(0.36, Math.max(0.35, m3colors.m3tertiary.hslSaturation), m3colors.m3tertiary.hslLightness, 1), itemSurfaces, root.highContrast ? 7.05 : 4.55)
        property color colError: m3colors.m3error
        property color colErrorHover: ColorUtils.mix(m3colors.m3error, colLayer1MixHover, 0.85)
        property color colErrorActive: ColorUtils.mix(m3colors.m3error, colLayer1MixActive, 0.7)
        property color colOnError: m3colors.m3onError
        property color colErrorContainer: m3colors.m3errorContainer
        property color colErrorContainerHover: ColorUtils.mix(m3colors.m3errorContainer, m3colors.m3onErrorContainer, 0.90)
        property color colErrorContainerActive: ColorUtils.mix(m3colors.m3errorContainer, m3colors.m3onErrorContainer, 0.70)
        property color colOnErrorContainer: m3colors.m3onErrorContainer
        // NexusOS design tokens (the Settings look): card surface + its 1 px border. Every panel uses these.
        // Style (root.style.surfaceKind): ink / flat = paper cards with a drawn border; glass = translucent cards, light edge
        property color colCard: (root.style.ink || root.style.flat) ? m3colors.m3background
            : root.style.glass ? Qt.alpha(m3colors.m3surfaceContainerHigh, m3colors.darkmode ? root.style.cardOpacity : Math.max(root.style.cardOpacity, 0.6)) : m3colors.m3surfaceContainer
        property color colCardBorder: root.highContrast ? m3colors.m3outline : root.style.borderRole === "ink" ? m3colors.m3onSurface
            : root.style.borderRole === "outline" ? m3colors.m3outline
            : root.style.borderRole === "glass" ? Qt.alpha(m3colors.m3onSurface, 0.14) : Qt.alpha(m3colors.m3outlineVariant, 0.5)
        property color colHairline: colCardBorder // separators / outlines anywhere
        property color colSeparator: root.highContrast ? m3colors.m3outline : Qt.alpha(m3colors.m3outlineVariant, 0.6) // between rows inside a card
    }

    rounding: QtObject {
        property int unsharpen: root.style.radius(2)
        property int unsharpenmore: root.style.radius(6)
        property int verysmall: root.style.radius(8)
        property int small: root.style.radius(12)
        property int normal: root.style.radius(17)
        property int large: root.style.radius(23)
        property int verylarge: root.style.radius(30)
        property int full: root.style.isDefault || root.style.pill ? 9999 : root.style.radius(23)
        property int screenRounding: large
        property int windowRounding: root.style.isDefault ? 18 : Number(root.style.get("radius.window"))
        // NexusOS tokens: cards = Settings groups (12), fields/segmented/buttons = 8
        property int card: small
        property int field: verysmall
    }

    font: QtObject {
        property QtObject family: QtObject {
            property string main: root.style.fontMain || Config.options.appearance.fonts.main
            property string numbers: root.style.fontNumbers || Config.options.appearance.fonts.numbers
            property string title: root.style.fontTitle || Config.options.appearance.fonts.title
            property string iconMaterial: "Material Symbols Rounded"
            property string iconNerd: Config.options.appearance.fonts.iconNerd
            property string monospace: root.style.fontMono || Config.options.appearance.fonts.monospace
            property string reading: Config.options.appearance.fonts.reading
            property string expressive: root.style.fontNumbers || Config.options.appearance.fonts.expressive
        }
        // Extra space between the digits of a big number. Some fonts (Space Grotesk) draw "4" and "7" as wide as their box, so "44"
        // and "46" touch: whatever is missing to 5 % of the size is added; fonts with enough room get nothing.
        property TextMetrics _four: TextMetrics { font.family: root.font.family.expressive; font.weight: Font.Bold; font.pixelSize: 100; text: "4" }
        property TextMetrics _seven: TextMetrics { font.family: root.font.family.expressive; font.weight: Font.Bold; font.pixelSize: 100; text: "7" }
        readonly property real digitGap: Math.max(0, 0.05 - Math.min(_four.advanceWidth - _four.tightBoundingRect.width, _seven.advanceWidth - _seven.tightBoundingRect.width) / 100)
        function digitSpacing(px: real): int { return Math.ceil(px * digitGap); }
        property QtObject variableAxes: QtObject {
            property var main: ({
                "wght": 450,
                "wdth": 100,
            })
            property var numbers: ({
                "wght": 450,
            })
            property var title: ({ // Slightly bold weight for title
                "wght": 550, // Weight (Lowered to compensate for increased grade)
            })
        }
        // NexusOS type ramp (after DMS root.style.qml fontSize*): caption 12, body-s 13, body 15, title-s 17,
        // title-m 20, title 22, display 28. Every size x fontScale (DMS `Math.round(fontScale * size)`,
        // Noctalia NText fontDefaultScale). The in-between names (normal, larger, gigantic) are aliases.
        property QtObject pixelSize: QtObject {
            readonly property real s: root.fontScale
            property int smaller: Math.round(12 * s)   // caption, and the smallest text there is (Windows 11: 12 px)
            property int smallest: smaller
            property int smallie: Math.round(13 * s)   // body small
            property int small: Math.round(15 * s)     // body (Settings rows)
            property int normal: small                 // alias
            property int large: Math.round(17 * s)     // title small (headers)
            property int larger: Math.round(20 * s)    // title medium
            property int huge: Math.round(22 * s)      // title (page titles)
            property int gigantic: huge                 // alias
            property int title: huge
            property int display: Math.round(28 * s)
            // semantic names (prefer these in new code)
            property int caption: smaller
            property int bodySmall: smallie
            property int body: small
            property int titleSmall: large
            property int titleMedium: larger
        }
    }

    animationCurves: QtObject {
        readonly property list<real> expressiveFastSpatial: root.style.motionProfile === "smooth" ? root.animationCurves.emphasizedDecel : root.style.motionProfile === "snappy" ? root.animationCurves.standard : [0.30, 1.16, 0.22, 1.00, 1, 1] // overshoot 0.8 %
        readonly property list<real> expressiveDefaultSpatial: root.style.motionProfile === "smooth" ? root.animationCurves.emphasizedDecel : root.style.motionProfile === "snappy" ? root.animationCurves.standard : [0.30, 1.12, 0.22, 1.00, 1, 1] // 0.4 %
        readonly property list<real> expressiveSlowSpatial: root.style.motionProfile === "smooth" ? root.animationCurves.emphasizedDecel : root.style.motionProfile === "snappy" ? root.animationCurves.standard : [0.32, 1.12, 0.30, 1.00, 1, 1] // 0.4 %
        readonly property list<real> expressiveEffects: root.style.isDefault || root.style.motionProfile === "spring" ? [0.34, 0.80, 0.34, 1.00, 1, 1] : root.animationCurves.standard // Default, 200ms
        readonly property list<real> expressiveFastEffects: root.style.isDefault || root.style.motionProfile === "spring" ? [0.31, 0.94, 0.34, 1.00, 1, 1] : root.animationCurves.standard // port: caelestia/DMS M3 token
        readonly property list<real> expressiveSlowEffects: root.style.isDefault || root.style.motionProfile === "spring" ? [0.34, 0.88, 0.34, 1.00, 1, 1] : root.animationCurves.standard // port: caelestia/DMS M3 token
        readonly property list<real> emphasized: [0.05, 0, 2 / 15, 0.06, 1 / 6, 0.4, 5 / 24, 0.82, 0.25, 1, 1, 1]
        readonly property list<real> emphasizedFirstHalf: [0.05, 0, 2 / 15, 0.06, 1 / 6, 0.4, 5 / 24, 0.82]
        readonly property list<real> emphasizedLastHalf: [5 / 24, 0.82, 0.25, 1, 1, 1]
        readonly property list<real> emphasizedAccel: [0.3, 0, 0.8, 0.15, 1, 1]
        readonly property list<real> emphasizedDecel: [0.05, 0.7, 0.1, 1, 1, 1]
        readonly property list<real> standard: [0.2, 0, 0, 1, 1, 1]
        readonly property list<real> standardAccel: [0.3, 0, 1, 1, 1, 1]
        readonly property list<real> standardDecel: [0, 0, 0, 1, 1, 1]
        // the *Duration constants are gone; lengths live in animation.motion only
    }

    animation: QtObject {
        // NexusOS motion system (port of caelestia-dots/shell Anim/CAnim tokens; ~/.config/nexusos/CREDITS.md).
        // Base durations, NexusOS-tuned (DESIGN.md: 120-260 ms, morphs a little longer); scaled(ms) applies
        // root.motionScale (0 = reduce motion = instant). Use modules/common/motion/Anim.qml / CAnim.qml, not raw numbers.
        property QtObject motion: QtObject {
            readonly property int small: 160
            readonly property int normal: 240
            readonly property int large: 320
            readonly property int extraLarge: 480
            readonly property int fastSpatial: 260
            readonly property int defaultSpatial: 320
            readonly property int slowSpatial: 420
            readonly property int fastEffects: 120
            readonly property int defaultEffects: 180
            readonly property int slowEffects: 240
            readonly property int enter: 250 // emphasized decelerate
            readonly property int exit: 200  // emphasized accelerate
            // Reduce motion keeps fades at 120-150 ms, linear
            readonly property int reducedFadeMin: 120
            readonly property int reducedFadeMax: 150
            function scaled(ms) { return Math.max(0, Math.round(ms * root.motionScale)); }
            // For opacity / colour changes: like scaled(), but Reduce motion keeps a short fade instead of 0
            function effect(ms) {
                return root.reduceMotion ? Math.max(reducedFadeMin, Math.min(reducedFadeMax, ms)) : scaled(ms);
            }
            // Easing for an effect: linear dissolve under Reduce motion
            function effectEasing(type) { return root.reduceMotion ? Easing.Linear : type; }
        }

        property QtObject elementMove: QtObject { // = motion.defaultSpatial
            property int duration: Math.max(1, root.animation.motion.scaled(root.animation.motion.defaultSpatial))
            property int type: Easing.BezierSpline
            property list<real> bezierCurve: animationCurves.expressiveDefaultSpatial
            property int velocity: 650
            property Component numberAnimation: Component {
                NumberAnimation {
                    duration: root.animation.elementMove.duration
                    easing.type: root.animation.elementMove.type
                    easing.bezierCurve: root.animation.elementMove.bezierCurve
                }
            }
        }

        property QtObject elementMoveSmall: QtObject { // = motion.fastSpatial
            property int duration: Math.max(1, root.animation.motion.scaled(root.animation.motion.fastSpatial))
            property int type: Easing.BezierSpline
            property list<real> bezierCurve: animationCurves.expressiveFastSpatial
            property int velocity: 650
            property Component numberAnimation: Component {
                NumberAnimation {
                    duration: root.animation.elementMoveSmall.duration
                    easing.type: root.animation.elementMoveSmall.type
                    easing.bezierCurve: root.animation.elementMoveSmall.bezierCurve
                }
            }
        }

        property QtObject elementMoveEnter: QtObject { // = motion.enter
            property int duration: Math.max(1, root.animation.motion.scaled(root.animation.motion.enter))
            property int type: Easing.BezierSpline
            property list<real> bezierCurve: animationCurves.emphasizedDecel
            property int velocity: 650
            property Component numberAnimation: Component {
                NumberAnimation {
                    alwaysRunToEnd: true
                    duration: root.animation.elementMoveEnter.duration
                    easing.type: root.animation.elementMoveEnter.type
                    easing.bezierCurve: root.animation.elementMoveEnter.bezierCurve
                }
            }
        }

        property QtObject elementMoveExit: QtObject { // = motion.exit
            property int duration: Math.max(1, root.animation.motion.scaled(root.animation.motion.exit))
            property int type: Easing.BezierSpline
            property list<real> bezierCurve: animationCurves.emphasizedAccel
            property int velocity: 650
            property Component numberAnimation: Component {
                NumberAnimation {
                    alwaysRunToEnd: true
                    duration: root.animation.elementMoveExit.duration
                    easing.type: root.animation.elementMoveExit.type
                    easing.bezierCurve: root.animation.elementMoveExit.bezierCurve
                }
            }
        }

        property QtObject elementMoveFast: QtObject { // = motion.defaultEffects; an effect, so Reduce motion keeps a short linear fade
            property int duration: Math.max(1, root.animation.motion.effect(root.animation.motion.defaultEffects))
            property int type: root.animation.motion.effectEasing(Easing.BezierSpline)
            property list<real> bezierCurve: animationCurves.expressiveEffects
            property int velocity: 850
            property Component colorAnimation: Component { ColorAnimation {
                duration: root.animation.elementMoveFast.duration
                easing.type: root.animation.elementMoveFast.type
                easing.bezierCurve: root.animation.elementMoveFast.bezierCurve
            }}
            property Component numberAnimation: Component { NumberAnimation {
                alwaysRunToEnd: true
                duration: root.animation.elementMoveFast.duration
                easing.type: root.animation.elementMoveFast.type
                easing.bezierCurve: root.animation.elementMoveFast.bezierCurve
            }}
        }

        property QtObject elementResize: QtObject { // = motion.large
            property int duration: Math.max(1, root.animation.motion.scaled(root.animation.motion.large))
            property int type: Easing.BezierSpline
            property list<real> bezierCurve: animationCurves.emphasized
            property int velocity: 650
            property Component numberAnimation: Component {
                NumberAnimation {
                    alwaysRunToEnd: true
                    duration: root.animation.elementResize.duration
                    easing.type: root.animation.elementResize.type
                    easing.bezierCurve: root.animation.elementResize.bezierCurve
                }
            }
        }

        property QtObject clickBounce: QtObject { // = motion.fastSpatial
            property int duration: Math.max(1, root.animation.motion.scaled(root.animation.motion.fastSpatial))
            property int type: Easing.BezierSpline
            property list<real> bezierCurve: animationCurves.expressiveDefaultSpatial
            property int velocity: 850
            property Component numberAnimation: Component { NumberAnimation {
                alwaysRunToEnd: true
                duration: root.animation.clickBounce.duration
                easing.type: root.animation.clickBounce.type
                easing.bezierCurve: root.animation.clickBounce.bezierCurve
            }}
        }
        
        property QtObject scroll: QtObject { // = motion.exit length on standard decelerate
            property int duration: Math.max(1, root.animation.motion.scaled(root.animation.motion.exit))
            property int type: Easing.BezierSpline
            property list<real> bezierCurve: root.animationCurves.standardDecel
        }

        property QtObject menuDecel: QtObject { // = motion.large
            property int duration: Math.max(1, root.animation.motion.scaled(root.animation.motion.large))
            property int type: Easing.OutExpo
        }
    }

    sizes: QtObject {
        property real baseBarHeight: 40
        property real barHeight: Config.options.bar.cornerStyle === 1 ? 
            (baseBarHeight + root.sizes.hyprlandGapsOut * 2) : baseBarHeight
        property real barCenterSideModuleWidth: Config.options?.bar.verbose ? 360 : 140
        property real barCenterSideModuleWidthShortened: 280
        property real barCenterSideModuleWidthShortest: 190
        property real barShortenScreenWidthThreshold: 1200 // Shorten if screen width is at most this value
        property real barShortestScreenWidthThreshold: 1000 // Shorten further at or below this width
        property real elevationMargin: 10
        property real fabShadowRadius: 5
        property real fabHoveredShadowRadius: 7
        property real hyprlandGapsOut: 5
        property real mediaControlsWidth: 440
        property real mediaControlsHeight: 160
        property real notificationPopupWidth: 410
        property real osdWidth: 180
        property real searchWidthCollapsed: 210
        property real searchWidth: 360
        property real sidebarWidth: 460
        property real sidebarWidthExtended: 750
        property real baseVerticalBarWidth: 46
        property real verticalBarWidth: Config.options.bar.cornerStyle === 1 ? 
            (baseVerticalBarWidth + root.sizes.hyprlandGapsOut * 2) : baseVerticalBarWidth
        property real wallpaperSelectorWidth: 1200
        property real wallpaperSelectorHeight: 690
        property real wallpaperSelectorItemMargins: 8
        property real wallpaperSelectorItemPadding: 6
        // NexusOS tokens (the Settings look)
        property real headerHeight: 48 + root.style.densityStep * 4  // SurfaceHeader row
        property real controlHeight: 34 + root.style.densityStep * 2 // SettingsButton / SettingsSegmented / HeaderIconButton
        property real fieldHeight: 36 + root.style.densityStep * 2   // SettingsTextField (search fields add 2)
        property real fieldWidth: root.room(240)   // SettingsTextField / SettingsComboBox in a Settings row
    }

    // One tooltip at a time in the whole shell (StyledToolTip and PopupToolTip ask here). Hover areas lie inside each other, so
    // several can want one at once: the innermost wins, between unrelated ones the newest. When it leaves, the other comes back.
    readonly property QtObject tooltips: QtObject {
        property var wanted: []
        readonly property int delay: 400 // as the bar's hover cards (StyledPopup)
        readonly property var next: {
            let best = wanted[wanted.length - 1] ?? null;
            for (const t of wanted)
                if (t !== best && inside(t.parent, best.parent)) best = t;
            return best;
        }
        property var current: null // the one on screen: `next`, once the pointer has rested on it
        onNextChanged: {
            tipDelay.stop();
            current = next?.immediate ? next : null;
            if (next && !current) tipDelay.restart();
        }
        property Timer tipDelay: Timer { interval: root.tooltips.delay; onTriggered: root.tooltips.current = root.tooltips.next }
        function inside(item: var, outer: var): bool {
            if (!item || !outer) return false;
            for (let p = item.parent; p; p = p.parent)
                if (p === outer) return true;
            return false;
        }
        function want(tip: var, on: bool): void {
            const rest = wanted.filter(t => t && t !== tip);
            if (on) rest.push(tip);
            if (on || rest.length !== wanted.length) wanted = rest;
        }
    }

    syntaxHighlightingTheme: root.m3colors.darkmode ? "Monokai" : "ayu Light"

    // ------------------------------------------------------------------ NexusOS style (design system)
    // Style × Palette: the STYLE (shape, radius, surface, type, motion, density, decor) on top of the palette
    // (m3colors: scripts/colors/presets.json + matugen). Read it as Appearance.style.<token>.
    //   scripts/colors/styles/<id>.json   bundled style presets (schema: nexusos.json)
    //   ~/.config/nexusos/theme.json      the user's choice: { "style": "<id>", "overrides": { "<token.path>": value } }
    // Every token falls back to the built-in NexusOS defaults, so a missing / broken style file = today's look.
    // Inline here (not a separate singleton): a new qs.* module is not picked up reliably by the live hot reload.
    // Provenance: ~/.config/nexusos/CREDITS.md.
    readonly property QtObject style: QtObject {
        id: theme

        readonly property string statePath: Quickshell.env("HOME") + "/.config/nexusos/theme.json"
        readonly property string stylesDir: Quickshell.shellPath("scripts/colors/styles")
        readonly property string defaultStyle: "nexusos"

        // ---- state
        property string styleId: theme.defaultStyle
        property var overrides: ({})
        property var styleData: ({})      // parsed <styleId>.json
        property var styles: []           // every bundled style (Settings cards); filled by loadStyles()
        // bumps on every change so bindings that read the merged object re-evaluate
        property int revision: 0

        // NexusOS defaults (== today's shell). Keep in sync with scripts/colors/styles/nexusos.json.
        readonly property var defaults: ({
            shape: "cookie",
            radius: { scale: 1, max: 9999, pill: true, window: 18 },
            surface: { kind: "tonal", panelOpacity: 1, cardOpacity: 1, blur: false, border: 1, borderRole: "hairline", shadow: "soft", shadowOffset: 0 },
            type: { main: "", title: "", numbers: "", mono: "", titleCase: "none" },
            motion: { profile: "spring", speed: 1 },
            density: "comfy",
            decor: { boxFrames: false, titleStrips: false, dottedGraphs: false, scanlines: false, glow: false },
            widgets: { skin: "" },
            hypr: { rounding: 18, rounding_power: 2.5, border_size: 2, gaps_in: 4, gaps_out: 5, blur_layers: false, shadow: "soft" },
            apps: { kitty: { font: "", padding: 16, opacity: 1, cursor: "beam" }, btop: { rounded: true, graph: "braille" }, gtkSharp: false }
        })

        // token lookup: override > style file > default ("surface.kind")
        function get(path: string): var {
            theme.revision; // dependency
            if (theme.overrides && theme.overrides[path] !== undefined) return theme.overrides[path];
            const keys = path.split(".");
            let s = theme.styleData, d = theme.defaults;
            for (const k of keys) {
                s = (s !== undefined && s !== null) ? s[k] : undefined;
                d = (d !== undefined && d !== null) ? d[k] : undefined;
            }
            return s !== undefined && s !== null ? s : d;
        }

        // ---- resolved tokens (typed; Appearance and components bind to these)
        readonly property bool isDefault: theme.styleId === theme.defaultStyle && Object.keys(theme.overrides ?? {}).length === 0
        readonly property string styleName: (theme.revision, theme.styleData?.name ?? "NexusOS")
        readonly property string shape: theme.get("shape")
        readonly property real radiusScale: Math.max(0, Number(theme.get("radius.scale")))
        readonly property int radiusMax: Number(theme.get("radius.max"))
        readonly property bool pill: theme.get("radius.pill") === true
        readonly property string surfaceKind: theme.get("surface.kind")
        readonly property bool glass: theme.surfaceKind === "glass"
        readonly property bool ink: theme.surfaceKind === "ink"
        readonly property bool flat: theme.surfaceKind === "flat"
        readonly property real panelOpacity: Math.max(0.2, Math.min(1, Number(theme.get("surface.panelOpacity"))))
        readonly property real cardOpacity: Math.max(0.2, Math.min(1, Number(theme.get("surface.cardOpacity"))))
        readonly property bool blur: theme.get("surface.blur") === true
        readonly property real border: Math.max(0, Number(theme.get("surface.border")))
        readonly property string borderRole: theme.get("surface.borderRole")
        readonly property string shadow: theme.get("surface.shadow")
        readonly property int shadowOffset: Number(theme.get("surface.shadowOffset"))
        readonly property string fontMain: theme.get("type.main") ?? ""
        readonly property string fontTitle: theme.get("type.title") ?? ""
        readonly property string fontNumbers: theme.get("type.numbers") ?? ""
        readonly property string fontMono: theme.get("type.mono") ?? ""
        readonly property string titleCase: theme.get("type.titleCase") ?? "none"
        readonly property string motionProfile: theme.get("motion.profile")
        readonly property real motionSpeed: Math.max(0.25, Math.min(3, Number(theme.get("motion.speed"))))
        readonly property string density: theme.get("density")
        readonly property real densityScale: theme.density === "compact" ? 0.75 : theme.density === "airy" ? 1.25 : 1
        readonly property int densityStep: theme.density === "compact" ? -1 : theme.density === "airy" ? 1 : 0
        readonly property bool boxFrames: theme.get("decor.boxFrames") === true
        readonly property bool titleStrips: theme.get("decor.titleStrips") === true
        readonly property bool dottedGraphs: theme.get("decor.dottedGraphs") === true
        readonly property bool scanlines: theme.get("decor.scanlines") === true
        readonly property bool glow: theme.get("decor.glow") === true
        readonly property string widgetSkin: theme.get("widgets.skin") ?? ""
        // signature decor (style JSON decor.* / type.heading); all off / "" in the NexusOS style
        readonly property string headingFont: theme.get("type.heading") ?? ""
        readonly property bool boldHeadings: theme.get("decor.boldHeadings") === true
        readonly property bool filledIcons: theme.get("decor.filledIcons") === true
        readonly property bool softShadow: theme.get("decor.softShadow") === true
        readonly property bool pixelCorners: theme.get("decor.pixelCorners") === true

        // radius token: today's px when default, else scaled and capped (DMS Shape.radius × scale, Noctalia radiusRatio)
        function radius(px: real): int {
            if (theme.isDefault) return px;
            return Math.max(0, Math.min(theme.radiusMax, Math.round(px * theme.radiusScale)));
        }
        // spacing token (density)
        function space(px: real): int {
            if (theme.isDefault) return px;
            return Math.max(1, Math.round(px * theme.densityScale));
        }


        // ---- palette transform: the style re-tones the SURFACE roles of the palette (accents stay the palette's).
        // Called by MaterialThemeLoader.applyColors on every palette load and again on every style change, so
        // every surface (including the ones that read m3colors directly, and Spotlight / Mission via tokens.json)
        // follows the style. NexusOS / Tiles / Pixel: unchanged. Glass: translucent surfaces (the compositor blurs
        // them, app hook). Ink: paper + ink, active fills in ink. Terminal: black, no fills, accent rules.
        // Pastel: surfaces pulled towards the primary container (soft tonal).
        function _hex(c) { const s = String(c).replace("#", ""); return s.length === 8 ? s.slice(2) : s; }
        function _rgb(c) { const h = theme._hex(c); return [parseInt(h.substr(0, 2), 16), parseInt(h.substr(2, 2), 16), parseInt(h.substr(4, 2), 16)]; }
        function _mix(a, b, t) { // t of a + (1 - t) of b
            const x = theme._rgb(a), y = theme._rgb(b);
            return "#" + [0, 1, 2].map(i => Math.round(x[i] * t + y[i] * (1 - t)).toString(16).padStart(2, "0")).join("");
        }
        function _alpha(c, a) { return "#" + Math.round(a * 255).toString(16).padStart(2, "0") + theme._hex(c); }
        readonly property var surfaceKeys: ["background", "surface", "surface_dim", "surface_bright", "surface_container_lowest",
            "surface_container_low", "surface_container", "surface_container_high", "surface_container_highest", "surface_variant"]
        function transformPalette(src: var): var {
            if (theme.isDefault || !src || !src.background) return src;
            const j = Object.assign({}, src);
            const rgb = theme._rgb(j.background);
            const dark = (Math.max(...rgb) + Math.min(...rgb)) / 2 / 255 < 0.5;
            const k = theme.surfaceKind;
            if (k === "ink") {
                const paper = dark ? theme._mix(j.background, "#141413", 0.35) : theme._mix(j.background, "#f3eee3", 0.25);
                const ink = dark ? "#ebe6da" : "#1b1a18";
                for (const key of theme.surfaceKeys) j[key] = paper;
                j.surface_container_highest = theme._mix(ink, paper, 0.1);
                j.on_background = j.on_surface = ink;
                j.on_surface_variant = theme._mix(ink, paper, 0.78);
                j.outline = ink;
                j.outline_variant = theme._mix(ink, paper, 0.55);
                j.secondary_container = ink; j.on_secondary_container = paper;
                j.primary_container = ink; j.on_primary_container = paper;
                j.tertiary_container = theme._mix(ink, paper, 0.15); j.on_tertiary_container = ink;
            } else if (k === "flat") {
                const bg = dark ? theme._mix(j.background, "#000000", 0.18) : theme._mix(j.background, "#ffffff", 0.2);
                for (const key of theme.surfaceKeys) j[key] = bg;
                j.surface_container_highest = theme._mix(j.on_surface, bg, 0.1);
                j.outline = j.primary;
                j.outline_variant = theme._mix(j.primary, bg, 0.55);
                j.secondary_container = theme._mix(j.primary, bg, 0.2); j.on_secondary_container = j.primary;
                j.primary_container = theme._mix(j.primary, bg, 0.16); j.on_primary_container = j.primary;
                j.tertiary_container = theme._mix(j.tertiary, bg, 0.16); j.on_tertiary_container = j.tertiary;
            } else if (k === "glass") {
                const a = dark ? theme.panelOpacity : Math.max(theme.panelOpacity, 0.72);
                j.background = theme._alpha(j.background, a);
                j.surface = theme._alpha(j.surface, a);
                for (const key of ["surface_container_lowest", "surface_container_low", "surface_container"]) j[key] = theme._alpha(j[key], a);
                for (const key of ["surface_container_high", "surface_container_highest"]) j[key] = theme._alpha(j[key], Math.min(1, a + 0.08));
            } else if (theme.styleId === "pastel" || theme.get("surface.tint") === "primary") {
                for (const key of ["surface_container_low", "surface_container", "surface_container_high", "surface_container_highest"])
                    j[key] = dark ? theme._mix("#ffffff", theme._mix(j.primary_container, j[key], 0.6), 0.1)
                        : theme._mix(j.primary_container, j[key], 0.32);
                j.secondary_container = theme._mix(j.primary_container, j.secondary_container, 0.6);
                // dark Pastel cards are lifted towards the primary, so outline (= colSubtext) fell to 2.6:1
                // on them; pull it halfway to onSurfaceVariant (3.8:1, WCAG 3:1 for secondary text)
                if (dark) j.outline = theme._mix(j.on_surface_variant, j.outline, 0.5);
            }
            return j;
        }

        // ---- persistence
        function readState(t: string) {
            let j = {};
            try { j = t ? JSON.parse(t) : {}; } catch (e) { console.warn("[Theme] theme.json:", e); }
            const id = (typeof j.style === "string" && /^[a-z0-9_-]+$/.test(j.style)) ? j.style : theme.defaultStyle;
            const ov = (j.overrides && typeof j.overrides === "object") ? j.overrides : {};
            if (id !== theme.styleId) theme.styleId = id;
            if (JSON.stringify(ov) !== JSON.stringify(theme.overrides)) { theme.overrides = ov; theme.revision++; }
        }
        function writeState() {
            stateFile.setText(JSON.stringify({ style: theme.styleId, overrides: theme.overrides }, null, 2) + "\n");
        }


        // ---- actions
        // MaterialThemeLoader sets this at start-up: fn => circle wipe around fn (freeze, apply underneath, reveal).
        // (Appearance cannot import qs.services: that would be an import cycle.)
        property var wipeHook: null
        function setStyleAnimated(id: string) {
            if (id === theme.styleId && Object.keys(theme.overrides ?? {}).length === 0) return;
            if (typeof theme.wipeHook === "function") theme.wipeHook(() => theme.setStyle(id));
            else theme.setStyle(id);
        }
        function setStyle(id: string) {
            if (!/^[a-z0-9_-]+$/.test(id)) return;
            theme.overrides = {};
            theme.styleId = id;
            theme.revision++;
            theme.applyWhenSaved = true;
            theme.writeState();
            theme.applyApps();
        }
        // the look before "Surprise me" (Settings > Theme & colours): { style, overrides, source, preset, accent }, null = nothing to undo
        property var lookBefore: null
        function restoreStyle(id: string, ov: var) {
            const put = () => { theme.setStyle(id); theme.overrides = ov; theme.revision++; theme.writeState(); };
            if (typeof theme.wipeHook === "function") theme.wipeHook(put); else put();
        }
        function setOverride(path: string, value: var) {
            const ov = Object.assign({}, theme.overrides);
            if (value === undefined || value === null) delete ov[path]; else ov[path] = value;
            theme.overrides = ov;
            theme.revision++;
            theme.writeState();
            // surfaces (Glass = blur), corner roundness and shadows reach the apps too (nexus-style.py reads the overrides)
            if (path.startsWith("hypr.") || path.startsWith("apps.") || path.startsWith("type.mono") || path.startsWith("surface.")
                || path.startsWith("radius.")) theme.applyApps();
        }
        function clearOverrides() {
            theme.overrides = {};
            theme.revision++;
            theme.writeState();
            theme.applyApps();
        }
        // app side: Hyprland look, kitty, btop, GTK (in the background, debounced)
        property bool applyWhenSaved: false // a click, not a slider: no need to wait for the next change
        function applyApps() {
            appsDebounce.restart();
        }
        // after a palette pick (Settings): the app side's palette hook, if installed
        function applyPaletteHook(paletteId: string) {
            if (!/^[a-z0-9_-]+$/.test(paletteId)) return;
            Quickshell.execDetached(["bash", "-c", "h=\"$HOME/.config/nexusos/theme/apply-palette.sh\"; [ -x \"$h\" ] && exec \"$h\" \"$1\"", "nexus", paletteId]);
        }

        // Settings: list the bundled styles (lazy: only when the picker is shown)
        function loadStyles() {
            if (!listProc.running) listProc.running = true;
        }

        // ---- IPC (tests / scripts): qs -c nexus ipc call style state | apply <id> | override <path> <json> | reset

    }
    SafeFile {
        id: stateFile
        path: theme.statePath
        label: "theme"
        watch: true
        onLoaded: theme.readState(text())
        onLoadFailed: theme.readState("")
        // apply-style.sh reads the file, so not before; if it can't be saved, appsDebounce still comes
        onSaved: if (theme.applyWhenSaved && !pending) { theme.applyWhenSaved = false; if (appsDebounce.running) { appsDebounce.stop(); appsDebounce.triggered(); } }
    }
    FileView {
        id: styleFile
        path: `${theme.stylesDir}/${theme.styleId}.json`
        blockLoading: true
        printErrors: false
        onLoaded: {
            try { theme.styleData = JSON.parse(text()) ?? {}; } catch (e) { console.warn("[Theme] style", theme.styleId, e); theme.styleData = {}; }
            theme.revision++;
        }
        onLoadFailed: {
            theme.styleData = {};
            theme.revision++;
            // an unknown / deleted style id (typo over IPC, a style removed in an update) left the shell
            // in a nameless "customised" NexusOS while apply-style.sh refused it; fall back to the default for real
            if (theme.styleId !== theme.defaultStyle) {
                console.warn("[Theme] unknown style", theme.styleId, "- using", theme.defaultStyle);
                Qt.callLater(() => theme.setStyle(theme.defaultStyle));
            }
        }
    }
    Timer {
        id: appsDebounce
        interval: 400
        // app side (Hyprland, kitty, btop, fastfetch, GTK/Qt ...) is owned by ~/.config/nexusos/theme/apply-style.sh
        onTriggered: Quickshell.execDetached(["bash", "-c", "h=\"$HOME/.config/nexusos/theme/apply-style.sh\"; [ -x \"$h\" ] && exec \"$h\" \"$1\"", "nexus", theme.styleId])
    }
    Process {
        id: listProc
        // the glob is expanded by bash; the directory is passed as $1 (ENGINEERING rule 13)
        command: ["bash", "-c", "jq -s -c 'sort_by(.order // 99)' \"$1\"/*.json", "nexus", theme.stylesDir]
        stdout: StdioCollector {
            onStreamFinished: {
                try { theme.styles = JSON.parse(this.text) ?? []; } catch (e) { console.warn("[Theme] styles:", e); }
            }
        }
    }
    IpcHandler {
        target: "style"
        function state(): string {
            return JSON.stringify({ style: theme.styleId, name: theme.styleName, isDefault: theme.isDefault, overrides: theme.overrides,
                shape: theme.shape, radiusScale: theme.radiusScale, surface: theme.surfaceKind, motion: theme.motionProfile, density: theme.density });
        }
        function apply(id: string): string {
            theme.setStyleAnimated(id);
            return id; // the wipe applies it a frame later, so styleId still held the previous style here
        }
        function override(path: string, json: string): string {
            let v;
            try { v = JSON.parse(json); } catch (e) { return "bad json"; }
            theme.setOverride(path, v);
            return JSON.stringify(theme.overrides);
        }
        function reset(): string {
            theme.clearOverrides();
            return theme.styleId;
        }
    }

    // ------------------------------------------------------------------ tokens.json export
    // The separate configs (Spotlight, Snap, Mission) read <state>/user/generated/tokens.json to match this shell.
    // Written (debounced, only when the content changes) whenever the theme, fonts or transparency change.
    // Colours are "#rrggbb", or Qt's "#aarrggbb" when translucent. Schema:
    // { colors: { <m3 role snake_case like colors.json>, colLayer0.., colSubtext, colCard.. }, radius: {..},
    //   font: { main, title, mono, .. }, pixelSize: {..}, size: { header, control, field }, darkmode }
    readonly property string tokensPath: FileUtils.trimFileProtocol(`${Directories.state}/user/generated/tokens.json`)
    // every value the payload can change at runtime is in the signature (colours via the theme roles,
    // fonts, fontScale, motion, transparency); radii / sizes / spacing are constants. The timer writes the payload
    // only when it differs from the last write. (Cheaper than binding the whole payload: a theme switch changes
    // ~150 colour roles and would rebuild the JSON for each.)
    readonly property string _tokensSignature: [m3colors.darkmode, m3colors.m3primary, m3colors.m3secondary, m3colors.m3tertiary,
        m3colors.m3background, m3colors.m3surfaceContainer, m3colors.m3onSurface, m3colors.m3outlineVariant, m3colors.m3error,
        colors.colLayer0, colors.colLayer1, colors.colSubtext, colors.colSelected, colors.colOnSelected, colors.colFocus, font.family.main, font.family.title, font.family.monospace,
        font.family.numbers, font.family.expressive, font.family.reading, font.family.iconNerd,
        root.fontScale, root.motionScale, root.reduceMotion, root.backgroundTransparency, root.contentTransparency,
        root.style.styleId, root.style.revision, root.highContrast, rounding.small, spacing.m].join("|")
    on_TokensSignatureChanged: tokensTimer.restart()
    function _tokenHex(c) {
        const h = v => Math.round(Math.max(0, Math.min(1, v)) * 255).toString(16).padStart(2, "0");
        const rgb = h(c.r) + h(c.g) + h(c.b);
        return c.a >= 0.999 ? `#${rgb}` : `#${h(c.a)}${rgb}`;
    }
    function buildTokens() {
        const colors = {};
        for (const k in root.m3colors) {
            const v = root.m3colors[k];
            if (typeof v !== "object" || v === null || v.r === undefined) continue;
            if (k.startsWith("m3")) colors[k.slice(2).replace(/[A-Z]/g, m => "_" + m.toLowerCase())] = root._tokenHex(v);
            else if (k.startsWith("term")) colors[k] = root._tokenHex(v);
        }
        for (const k in root.colors) {
            const v = root.colors[k];
            if (k.startsWith("col") && typeof v === "object" && v !== null && v.r !== undefined) colors[k] = root._tokenHex(v);
        }
        const r = root.rounding, f = root.font.family, px = root.font.pixelSize;
        const m = root.animation.motion, c = root.animationCurves;
        return {
            version: 1,
            darkmode: root.m3colors.darkmode,
            colors: colors,
            radius: { unsharpen: r.unsharpen, verysmall: r.verysmall, small: r.small, normal: r.normal, large: r.large,
                verylarge: r.verylarge, full: r.full, window: r.windowRounding, screen: r.screenRounding, card: r.card, field: r.field },
            font: { main: f.main, title: f.title, mono: f.monospace, numbers: f.numbers, icon: f.iconMaterial,
                iconNerd: f.iconNerd, reading: f.reading, expressive: f.expressive },
            pixelSize: { smallest: px.smallest, smaller: px.smaller, smallie: px.smallie, small: px.small, normal: px.normal,
                large: px.large, larger: px.larger, huge: px.huge, gigantic: px.gigantic, title: px.title, display: px.display,
                caption: px.caption, bodySmall: px.bodySmall, body: px.body, titleSmall: px.titleSmall, titleMedium: px.titleMedium },
            fontScale: root.fontScale,
            spacing: { xxs: root.spacing.xxs, xs: root.spacing.xs, s: root.spacing.s, m: root.spacing.m, l: root.spacing.l, xl: root.spacing.xl },
            size: { header: root.sizes.headerHeight, control: root.sizes.controlHeight, field: root.sizes.fieldHeight },
            card: { radius: r.card, color: colors.colCard, border: colors.colCardBorder, borderWidth: root.style.border },
            motionScale: root.motionScale,
            // NexusOS style tokens (services/theme): Spotlight / Mission read Tokens.style
            style: { id: root.style.styleId, name: root.style.styleName, isDefault: root.style.isDefault, shape: root.style.shape,
                radiusScale: root.style.radiusScale, pill: root.style.pill, surface: root.style.surfaceKind, glass: root.style.glass,
                panelOpacity: root.style.panelOpacity, cardOpacity: root.style.cardOpacity, blur: root.style.blur, border: root.style.border,
                borderRole: root.style.borderRole, shadow: root.style.shadow, shadowOffset: root.style.shadowOffset, shadowColor: root._tokenHex(root.colors.colShadow),
                motion: root.style.motionProfile, density: root.style.density, titleCase: root.style.titleCase,
                decor: { boxFrames: root.style.boxFrames, titleStrips: root.style.titleStrips, dottedGraphs: root.style.dottedGraphs,
                    scanlines: root.style.scanlines, glow: root.style.glow } },
            // nexus side: durations (unscaled ms) and bezier curves, so Spotlight / Snap / Mission can
            // use the same motion: duration = round(ms * motionScale); reduceMotion = keep fades only
            // (motion.reducedFade ms, linear), no movement. Curves are Qt BezierSpline lists ([x1,y1,x2,y2,...,1,1]).
            motion: {
                scale: root.motionScale,
                reduce: root.reduceMotion,
                reducedFade: root.animation.motion.reducedFadeMax,
                durations: { small: m.small, normal: m.normal, large: m.large, extraLarge: m.extraLarge,
                    fastSpatial: m.fastSpatial, defaultSpatial: m.defaultSpatial, slowSpatial: m.slowSpatial,
                    fastEffects: m.fastEffects, defaultEffects: m.defaultEffects, slowEffects: m.slowEffects,
                    enter: m.enter, exit: m.exit },
                curves: { standard: Array.from(c.standard), standardAccel: Array.from(c.standardAccel),
                    standardDecel: Array.from(c.standardDecel), emphasized: Array.from(c.emphasized),
                    emphasizedAccel: Array.from(c.emphasizedAccel), emphasizedDecel: Array.from(c.emphasizedDecel),
                    expressiveFastSpatial: Array.from(c.expressiveFastSpatial),
                    expressiveDefaultSpatial: Array.from(c.expressiveDefaultSpatial),
                    expressiveSlowSpatial: Array.from(c.expressiveSlowSpatial),
                    expressiveFastEffects: Array.from(c.expressiveFastEffects),
                    expressiveEffects: Array.from(c.expressiveEffects),
                    expressiveSlowEffects: Array.from(c.expressiveSlowEffects) }
            }
        };
    }
    property string _tokensWritten: ""
    // Set by MaterialThemeLoader once a palette is applied, or when there is none to load. Until then the colours above are
    // the built-in greys: a program that uses Appearance without the loader wrote them over the file the other shells read.
    property bool paletteLoaded: false
    onPaletteLoadedChanged: tokensTimer.restart()
    Timer {
        id: tokensTimer
        interval: 700
        onTriggered: {
            if (!root.paletteLoaded) return;
            const text = JSON.stringify(root.buildTokens(), null, 2) + "\n";
            if (text === root._tokensWritten) return;
            root._tokensWritten = text;
            tokensFile.setText(text);
        }
    }
    FileView {
        id: tokensFile
        path: root.tokensPath
        blockLoading: false
        printErrors: false
    }
    Component.onCompleted: tokensTimer.restart()
}
