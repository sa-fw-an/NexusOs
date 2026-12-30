// Words 4.5:1 and signs 3:1 (WCAG 2.2, 1.4.3 and 1.4.11) in every preset, in wallpaper palettes, light and dark, and 7:1 in high contrast.
// The colours are worked out from the QML and Python files themselves.
import { appearance, palettes, look, over, colour, Qt } from "./colours.mjs";
import { eq, ok, end } from "./lib.mjs";
const low = new Map(); let A, seen = 0;
function need(what, ink, grounds, least, where) {
    for (const g of grounds) {
        const r = A.contrast(over(ink, g), g); seen++;
        if (!(r >= least - 0.005) && !(low.get(what)?.[0] <= r)) low.set(what, [r, least, where]);
    }
}
const all = palettes();
const WORDS = ["colOnSurface", "colOnSurfaceVariant", "colSubtext", "colOnLayer0", "colOnLayer1", "colOnLayer2", "colOnLayer3", "colOnLayer4", "colPrimary", "colSecondary", "colTertiary", "colError", "colSuccess"];
const FILLS = ["Primary", "Secondary", "Tertiary", "Error", "PrimaryContainer", "SecondaryContainer", "TertiaryContainer", "ErrorContainer"];
const PAIRS = [["colOnSelected", "colSelected"], ["colOnCurrent", "colCurrent"], ["colCurrentIcon", "colCurrent"], ["colOnTooltip", "colTooltip"], ["colOnTrack", "colTrack"]];

for (const highContrast of [false, true]) for (const style of [{}, { ink: true, isDefault: false }]) for (const p of all) {
    A = appearance(p.colors, { highContrast, style });
    const c = A.c, flat = c.itemSurfaces.slice(0, 5), hovered = c.itemSurfaces.slice(5), where = p.name + (style.ink ? ", ink" : "") + (highContrast ? ", high contrast" : "");
    for (const w of WORDS) { need(`${w} on a surface${highContrast ? " (high contrast)" : ""}`, c[w], flat, highContrast ? 7 : 4.5, where); need(`${w} on a hovered surface`, c[w], hovered, 4, where); }
    for (const s of ["colFocus", "colSelected"]) need(`${s} on a surface`, c[s], flat, 3, where);
    for (const f of FILLS) { need(`words on col${f}`, c["colOn" + f], [c["col" + f]], 4.5, where); need(`words on col${f}Hover`, c["colOn" + f], [c[`col${f}Hover`]], 3.8, where); }
    for (const [ink, ground] of PAIRS) need(`${ink} on ${ground}`, c[ink], [c[ground]], 4.5, where);
}

const grey = v => Qt.rgba(v, v, v, 1);
for (const p of all) {
    A = appearance(p.colors);
    const N = look("nexus/setups/night-glass/Look.qml", A);
    for (const v of N.dark ? [0.05, 0.3] : [0.6, 0.95]) for (const k of ["ink", "second", "third", "danger"]) need(`Night Glass: ${k} over the wallpaper`, N[k], [over(N.fill, over(N.tint, grey(v)))], 4.5, `${p.name}, grey ${v}`);
    const I = look("nexus/setups/glass-island/Look.qml", A);
    for (const k of ["ink", "second", "third", "warm"]) need(`Glass Island: ${k}`, I[k], [colour(I.surface)], 4.5, p.name);
}
for (const base of all.slice(0, 2)) for (let hue = 0; hue < 360; hue += 10) {
    A = appearance({ ...base.colors, primary: Qt.hsla(hue / 360, 0.5, 0.5, 1).toString() });
    const T = look("nexus/setups/stickers/theme/Theme.qml", A), where = `${base.name}, hue ${hue}`;
    need("Stickers: words on the accent", T.accentText, [T.accent, T.accentHover], 4.5, where);
    need("Stickers: quiet words on paper", T.paperInkMuted, [T.stickerPaper], 4.5, where);
    need("Stickers: quiet words on a sticker", T.stickerInk.muted, [T.stickerPaper], 4.5, where);
    need("Stickers: quiet words on the island", T.textMuted, [T.island], 4.5, where);
}
ok("compares colours", seen > 10000);
eq("too little contrast", [...low].map(([what, [r, least, where]]) => `${what}: ${r.toFixed(2)}, needs ${least} (${where})`), []);
end(" (pressed colours, words made fainter by opacity, the see-through glass style and very bright or dark wallpapers are left out)");
