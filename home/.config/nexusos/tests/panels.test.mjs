// node panels.test.mjs [quickshell folder] : rules of the island, the volume and the list of played music, run from the QML source
import { readFileSync } from "node:fs";
import path from "node:path";
import { eq, end, load } from "./lib.mjs";
const Q = path.resolve(process.argv[2] ?? new URL("../../quickshell", import.meta.url).pathname);
function take(file, names, scope) { // the functions of a QML file, with these things around them
    const s = readFileSync(path.join(Q, "nexus/services", file), "utf8");
    const src = names.map(n => {
        const a = s.indexOf(`function ${n}(`); let i = s.indexOf("{", a), depth = 0;
        do { if (s[i] === "{") depth++; if (s[i] === "}") depth--; i++; } while (depth > 0);
        return a < 0 ? "" : s.slice(a, i);
    }).join("\n");
    return new Function(...Object.keys(scope), `${src}\nreturn { ${names.filter(n => src.includes(`function ${n}(`)).join(", ")} };`)(...Object.values(scope));
}
{ // ---- the island: ticks of a running download and "Downloaded · Open" of another one
    const root = { current: null, queue: [], shownAt: 0, suppressed: false, besideBar: false, restartTimer() {} };
    Object.assign(root, take("island/DynamicIsland.qml", ["post", "enqueue", "show", "next"], { root, GlobalStates: {} }));
    const done = { kind: "download", priority: 60, duration: 6000, value: 1, title: "done", action: {} }, tick = { kind: "download", priority: 30, duration: 2500, value: -2, title: "tick" };
    root.post(done); root.post(tick);
    eq("a tick leaves the finished download its time", root.current.title, "done");
    root.post({ kind: "volume", priority: 100, duration: 1600, title: "volume" }); root.post(tick); root.next();
    eq("also while it waits behind the volume", root.current.title, "done");
    root.current = null; root.queue = []; root.post(tick); root.post(done);
    eq("a finished one replaces the tick", root.current.title, "done");
}
{ // ---- the volume
    const root = { volumeCeiling: 1.5, playerVolume: false, get volume() { return a.volume; } }, a = { volume: 1.2, muted: false }, sink = { audio: a };
    const audio = Object.assign(root, take("Audio.qml", ["setLevel", "slide", "incrementVolume"], { root })), media = take("media/MediaIsland.qml", ["setVolume"], { root, Audio: Object.assign(audio, { sink }) });
    media.setVolume(1.25); eq("louder at 120 % is not 100 %", a.volume, 1.25);
    root.slide?.(a, 1); eq("nor is the end of a slider", root.slide ? a.volume : 1, 1.25);
    a.volume = 0.4; a.muted = true; media.setVolume(0.6); eq("a volume set in the media card is heard", a.muted, false);
    a.muted = true; root.incrementVolume(); eq("so is the wheel on the bar", a.muted, false);
}
{ // ---- played music: a row of the list has a copy of the entry
    const root = { list: [{ title: "a", artist: "x" }, { title: "b", artist: "x" }], save() {} };
    take("media/history/MediaHistory.qml", ["remove"], { root }).remove({ title: "a", artist: "x" });
    eq("a removed one is gone", root.list.map(e => e.title), ["b"]);
}
{ // ---- Settings: shortcuts from the keypad, Shift with a letter, folders that only begin like the home folder
    const K = load("nexus/modules/settings/components/keyutil.js", ["fromEvent", "needsModifier", "split"]), Qt = { MetaModifier: 1, Key_A: 65, Key_Z: 90, Key_F1: 1000, Key_F35: 1034 };
    const plus = K.fromEvent({ key: 43, nativeScanCode: 86, text: "+", modifiers: 1 }, Qt);
    eq("keypad + is a key", [plus, K.split(plus).rest], ["SUPER + code:86", ["code:86"]]);
    eq("Shift alone still types", ["SHIFT + A", "SHIFT + Minus", "SHIFT + F5", "SUPER + SHIFT + A"].map(k => K.needsModifier(k)), [true, true, false, false]);
    const tilde = load("nexus/modules/settings/components/cfg.js", ["get", "tilde: typeof tilde === 'function' ? tilde : (p, h) => p.replace(h, '~')"]).tilde;
    eq("only the home folder is ~", ["/data/me", "/data/me/a", "/data/me2/a", "/mnt/data/me/a"].map(p => tilde(p, "/data/me")), ["~", "~/a", "/data/me2/a", "/mnt/data/me/a"]);
}
end();
