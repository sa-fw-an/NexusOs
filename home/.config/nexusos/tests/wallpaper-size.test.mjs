// node wallpaper-size.test.mjs [quickshell folder] : the wallpaper covers the screen, also after the screen got another size
import { readFileSync } from "node:fs";
import path from "node:path";
import { eq, end } from "./lib.mjs";
const Q = path.resolve(process.argv[2] ?? new URL("../../quickshell", import.meta.url).pathname);
const src = readFileSync(path.join(Q, "nexus/modules/ii/background/Background.qml"), "utf8");
const m = src.match(/property real minSuitableScale: (.*)/);
const scale = (w, h, pw, ph) => new Function("screen", "wallpaperWidth", "wallpaperHeight", `return ${m[1]}`)({ width: w, height: h }, pw, ph);
eq("nothing sets it by hand", /minSuitableScale\s*=[^=]/.test(src), false);
for (const [pw, ph] of [[3840, 2160], [1080, 1920], [800, 600]])
    for (const [w, h] of [[1536, 960], [1920, 1080], [1080, 1920], [2560, 1080]]) {
        const s = scale(w, h, pw, ph), W = pw * s, H = ph * s;
        eq(`${pw}x${ph} on ${w}x${h}: covered, not larger than needed`, W >= w - 0.01 && H >= h - 0.01 && Math.min(W - w, H - h) < 0.01, true);
    }
end();
