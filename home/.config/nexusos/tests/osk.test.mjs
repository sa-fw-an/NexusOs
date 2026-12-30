// node osk.test.mjs [quickshell folder] : which keys the on-screen keyboard holds down (services/Ydotool.qml with the taps of OskKey.qml)
import { read, eq, end } from "./lib.mjs";
const functions = (src, names) => names.map(n => src.match(new RegExp(`^    function ${n}\\(.*?^    }$`, "ms"))?.[0].trim() ?? "").join("\n");
const service = read("nexus/services/Ydotool.qml"), key = read("nexus/modules/ii/onScreenKeyboard/OskKey.qml");
const names = ["releaseAllKeys", "releaseShiftKeys", "lockShift", "press", "release"].filter(n => service.includes(`function ${n}(`));
const action = name => key.match(new RegExp(`^    ${name}: (\\(\\) => \\{.*?^    \\})$`, "ms"))[1];
function board() { // `down`: what the system holds
    const down = new Set(), GlobalStates = { screenLocked: false };
    const root = { shiftMode: 0, shiftKeys: [42, 54], held: [], raised: [], waiting: [], send: events => events.forEach(e => { const [k, on] = e.split(":"); down[on === "1" ? "add" : "delete"](+k); }) };
    const Ydotool = Object.assign(root, new Function("root", "GlobalStates", `${functions(service, names)}\nreturn { ${names} }`)(root, GlobalStates));
    const keys = {};
    const make = (type, keycode) => {
        const root = { type, keycode, heldBefore: false }, isCaps = type === "caps", isShift = Ydotool.shiftKeys.includes(keycode), isSticky = type === "modkey" && !isShift;
        const capsLockTimer = { hasStarted: false, canCaps: false, startWaiting() { this.hasStarted = this.canCaps = true; } };
        const [press, release] = ["downAction", "releaseAction"].map(a => new Function("root", "Ydotool", "capsLockTimer", "isCaps", "isShift", "isSticky", "keycode",
            `let heldBefore = false; return ${action(a)}`)(root, Ydotool, capsLockTimer, isCaps, isShift, isSticky, keycode));
        const down = () => { if (Ydotool.shiftMode === 0) capsLockTimer.hasStarted = false; press(); }; // as its Connections do
        return { press: down, release, tap() { down(); release(); } };
    };
    return { Ydotool, now: () => [...down].sort((a, b) => a - b), key: (code, type = "normal") => keys[code] ??= make(type, code) };
}
{
    const b = board(), caps = b.key(58, "caps"), a = b.key(30), s = b.key(31);
    caps.tap(); eq("Caps holds no key: Super+I of the other keyboard is not Super+Shift+I", b.now(), []);
    a.press(); eq("a letter of the board is a capital", b.now(), [30, 42]); a.release(); eq("and nothing stays", b.now(), []);
    a.press(); s.press(); a.release(); eq("two fingers: Shift stays for the second", b.now(), [31, 42]); s.release(); eq("until it is up", b.now(), []);
    a.press(); caps.tap(); a.release(); eq("Caps off while a letter is down", b.now(), []); a.press(); eq("small again", b.now(), [30]); a.release();
    eq("the service knows it", [b.Ydotool.held, b.Ydotool.shiftMode], [[], 0]);
}
{
    const b = board(), shift = b.key(42, "modkey"), a = b.key(30);
    shift.tap(); eq("Shift once waits for the next key", b.now(), [42]); a.press(); eq("which is a capital", b.now(), [30, 42]); a.release(); eq("then it is off", b.now(), []);
    shift.tap(); shift.tap(); eq("Shift twice locks and holds no key", [b.now(), b.Ydotool.shiftMode], [[], 2]);
    a.press(); b.Ydotool.releaseAllKeys(); eq("the lock lets everything go", b.now().filter(k => k !== 30 && k !== 42).concat(b.Ydotool.held, b.Ydotool.shiftMode), [0]);
}
end();
