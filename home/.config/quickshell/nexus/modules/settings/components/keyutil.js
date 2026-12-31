.pragma library
// Key-combination helpers shared by the Shortcuts page (mirrors NX.norm in hypr/custom/settings-ui-lib.lua).

const MOD_ALIAS = { SUPER: "SUPER", WIN: "SUPER", LOGO: "SUPER", MOD4: "SUPER", META: "SUPER",
    CTRL: "CTRL", CONTROL: "CTRL", ALT: "ALT", MOD1: "ALT", SHIFT: "SHIFT" };
const MOD_ORDER = { SUPER: 1, CTRL: 2, ALT: 3, SHIFT: 4 };
const MOD_LABEL = { SUPER: "Super", CTRL: "Ctrl", ALT: "Alt", SHIFT: "Shift" };

function split(key) {
    const mods = [];
    const rest = [];
    for (const part of String(key).split("+")) {
        const p = part.trim();
        if (!p.length) continue;
        const m = MOD_ALIAS[p.toUpperCase()];
        if (m) { if (!mods.includes(m)) mods.push(m); }
        else rest.push(p);
    }
    mods.sort((a, b) => MOD_ORDER[a] - MOD_ORDER[b]);
    return { mods: mods, rest: rest };
}

function norm(key) {
    const s = split(key);
    return s.mods.concat(s.rest.map(r => r.toLowerCase())).join(" + ");
}

const CODE_LABEL = { 10: "1", 11: "2", 12: "3", 13: "4", 14: "5", 15: "6", 16: "7", 17: "8", 18: "9", 19: "0",
    79: "Num 7", 80: "Num 8", 81: "Num 9", 83: "Num 4", 84: "Num 5", 85: "Num 6", 87: "Num 1", 88: "Num 2",
    89: "Num 3", 90: "Num 0", 82: "Num −", 86: "Num +", 63: "Num *", 91: "Num .", 104: "Num Enter", 106: "Num /", 94: "<" };

const NAME_LABEL = {
    return: "Enter", backspace: "Backspace", page_up: "Page Up", page_down: "Page Down", prior: "Page Up", next: "Page Down",
    print: "Print Screen", left: "←", right: "→", up: "↑", down: "↓", slash: "/", period: ".", comma: ",",
    semicolon: ";", apostrophe: "'", bracketleft: "[", bracketright: "]", minus: "-", equal: "=", backslash: "\\",
    grave: "`", space: "Space", tab: "Tab", escape: "Esc", delete: "Delete", insert: "Insert", home: "Home", end: "End",
    super_l: "Super", super_r: "Right Super", mouse_up: "Scroll up", mouse_down: "Scroll down",
    "mouse:272": "Left click", "mouse:273": "Right click", "mouse:274": "Middle click", "mouse:275": "Back button",
    "mouse:276": "Forward button",
    xf86audioraisevolume: "Volume up", xf86audiolowervolume: "Volume down", xf86audiomute: "Mute",
    xf86audiomicmute: "Mic mute", xf86audioplay: "Play", xf86audiopause: "Pause", xf86audionext: "Next track",
    xf86audioprev: "Previous track", xf86monbrightnessup: "Brightness up", xf86monbrightnessdown: "Brightness down"
};

function keyLabel(k) {
    const low = k.toLowerCase();
    const code = low.match(/^code:(\d+)$/);
    if (code) return CODE_LABEL[code[1]] ?? `Key ${code[1]}`;
    if (NAME_LABEL[low] !== undefined) return NAME_LABEL[low];
    if (k.length === 1) return k.toUpperCase();
    return k.charAt(0).toUpperCase() + k.slice(1);
}

// "SUPER + SHIFT + code:10" -> ["Super", "Shift", "1"]
function caps(key) {
    const s = split(key);
    const out = s.mods.map(m => MOD_LABEL[m]);
    for (const r of s.rest.map(keyLabel)) if (!out.includes(r)) out.push(r);
    return out;
}

function text(key) {
    return caps(key).join(" + ");
}

function readOnly(key) {
    const n = norm(key);
    return /mouse|switch:|super_l|super_r/.test(n) || n === "alt + tab" || n === "alt + shift + tab";
}

// Qt key event -> Hyprland key string, or "" for a lone modifier
const SCAN = { 10: "1", 11: "2", 12: "3", 13: "4", 14: "5", 15: "6", 16: "7", 17: "8", 18: "9", 19: "0", 20: "Minus",
    21: "Equal", 34: "BracketLeft", 35: "BracketRight", 47: "Semicolon", 48: "Apostrophe", 49: "Grave", 51: "Backslash",
    59: "Comma", 60: "Period", 61: "Slash" };
// what these keys give on a US keyboard, alone and with Shift
const US = { 10: "1!", 11: "2@", 12: "3#", 13: "4$", 14: "5%", 15: "6^", 16: "7&", 17: "8*", 18: "9(", 19: "0)", 20: "-_", 21: "=+",
    34: "[{", 35: "]}", 47: ";:", 48: "'\"", 49: "`~", 51: "\\|", 59: ",<", 60: ".>", 61: "/?" };
// the keypad and the key beside the left Shift go by their number: the name depends on Num Lock and the layout
for (const c of [63, 79, 80, 81, 82, 83, 84, 85, 86, 87, 88, 89, 90, 91, 94, 104, 106]) SCAN[c] = `code:${c}`;

function fromEvent(event, Qt) {
    const k = event.key;
    const lone = [Qt.Key_Shift, Qt.Key_Control, Qt.Key_Alt, Qt.Key_Meta, Qt.Key_Super_L, Qt.Key_Super_R, Qt.Key_AltGr,
        Qt.Key_CapsLock, Qt.Key_NumLock, Qt.Key_ScrollLock, Qt.Key_Hyper_L, Qt.Key_Hyper_R];
    if (lone.includes(k) || k === 0 || k === Qt.Key_unknown) return "";
    const mods = [];
    if (event.modifiers & Qt.MetaModifier) mods.push("SUPER");
    if (event.modifiers & Qt.ControlModifier) mods.push("CTRL");
    if (event.modifiers & Qt.AltModifier) mods.push("ALT");
    if (event.modifiers & Qt.ShiftModifier) mods.push("SHIFT");

    let name = "";
    if (k >= Qt.Key_A && k <= Qt.Key_Z) name = String.fromCharCode(k);
    // another layout has another character there ("+" on a German one), and Hyprland would wait for the US name in vain
    else if (US[event.nativeScanCode] !== undefined && !US[event.nativeScanCode].includes(String.fromCharCode(k))) name = `code:${event.nativeScanCode}`;
    else if (SCAN[event.nativeScanCode] !== undefined) name = SCAN[event.nativeScanCode];
    else if (k >= Qt.Key_F1 && k <= Qt.Key_F35) name = `F${k - Qt.Key_F1 + 1}`;
    else {
        const special = {};
        special[Qt.Key_Space] = "Space"; special[Qt.Key_Return] = "Return"; special[Qt.Key_Enter] = "Return";
        special[Qt.Key_Tab] = "Tab"; special[Qt.Key_Backtab] = "Tab"; special[Qt.Key_Escape] = "Escape";
        special[Qt.Key_Backspace] = "BackSpace"; special[Qt.Key_Delete] = "Delete"; special[Qt.Key_Insert] = "Insert";
        special[Qt.Key_Home] = "Home"; special[Qt.Key_End] = "End"; special[Qt.Key_PageUp] = "Page_Up";
        special[Qt.Key_PageDown] = "Page_Down"; special[Qt.Key_Left] = "Left"; special[Qt.Key_Right] = "Right";
        special[Qt.Key_Up] = "Up"; special[Qt.Key_Down] = "Down"; special[Qt.Key_Print] = "Print";
        special[Qt.Key_Pause] = "Pause"; special[Qt.Key_Menu] = "Menu";
        special[Qt.Key_VolumeUp] = "XF86AudioRaiseVolume"; special[Qt.Key_VolumeDown] = "XF86AudioLowerVolume";
        special[Qt.Key_VolumeMute] = "XF86AudioMute"; special[Qt.Key_MicMute] = "XF86AudioMicMute";
        special[Qt.Key_MediaPlay] = "XF86AudioPlay"; special[Qt.Key_MediaTogglePlayPause] = "XF86AudioPlay";
        special[Qt.Key_MediaPause] = "XF86AudioPause"; special[Qt.Key_MediaNext] = "XF86AudioNext";
        special[Qt.Key_MediaPrevious] = "XF86AudioPrev"; special[Qt.Key_MonBrightnessUp] = "XF86MonBrightnessUp";
        special[Qt.Key_MonBrightnessDown] = "XF86MonBrightnessDown";
        name = special[k] ?? "";
        if (!name && event.text && event.text.length === 1 && event.text.trim().length === 1) name = event.text.toLowerCase();
    }
    if (!name) return "";
    return mods.concat([name]).join(" + ");
}

// The same key by its number: "SUPER + 1" -> "SUPER + code:10", as the desktop shortcuts are written. "" when it has none
function byCode(key) {
    const s = split(key), k = (s.rest[0] ?? "").toLowerCase();
    const code = Object.keys(US).find(c => SCAN[c].toLowerCase() === k);
    return code ? s.mods.concat([`code:${code}`]).join(" + ") : "";
}

// Plain keys (no modifier) are only allowed for keys that don't type text; Shift alone still types text.
function needsModifier(key) {
    const s = split(key);
    const k = (s.rest[0] ?? "").toLowerCase();
    if (s.mods.join() === "SHIFT")
        return k.length === 1 || k === "space" || k.startsWith("code:") || Object.values(SCAN).some(n => n.toLowerCase() === k);
    if (s.mods.length > 0) return false;
    return !(/^f\d+$/.test(k) || k.startsWith("xf86") || ["print", "pause", "insert", "menu"].includes(k));
}

function humanize(id) {
    const s = id.replace(/^quickshell:/, "").replace(/([a-z])([A-Z])/g, "$1 $2").replace(/[_:]/g, " ").toLowerCase();
    return s.charAt(0).toUpperCase() + s.slice(1);
}

function describe(entry) {
    const arg = entry.arg ?? "";
    switch (entry.kind) {
    case "global": return humanize(arg);
    case "exec_cmd": {
        const first = arg.split("||")[0].trim();
        return `Run ${first.length > 48 ? first.slice(0, 47) + "…" : first}`;
    }
    case "focus": return arg.startsWith("workspace=") ? `Go to desktop ${arg.slice(10)}` : `Focus ${arg.replace("direction=", "")}`;
    case "window.move": return arg.includes("workspace=") ? `Move window to desktop ${arg.match(/workspace=([^,]+)/)[1]}` : "Move window";
    case "window.resize": return "Resize window";
    case "window.drag": return "Drag window";
    case "workspace.toggle_special": return `Toggle ${arg || "special"} desktop`;
    case "layout": return `Layout: ${arg}`;
    default: return "Custom action";
    }
}

const CATEGORY_NAMES = { App: "Apps", Window: "Windows", Workspace: "Desktops", Shell: "Shell", Utilities: "Utilities",
    Screen: "Zoom", Media: "Media", Session: "System" };
const CATEGORY_ORDER = ["Shell", "Apps", "Windows", "Desktops", "Media", "Utilities", "Zoom", "System", "Custom", "Other"];

function category(description, kind) {
    const m = description.match(/^([A-Za-z ]+):\s*(.*)$/);
    if (m) return { category: CATEGORY_NAMES[m[1]] ?? m[1], title: m[2] };
    let cat = "Shell";
    if (/window/i.test(description) || kind.startsWith("window.")) cat = "Windows";
    else if (kind === "focus" || kind.startsWith("workspace.") || /workspace/i.test(description)) cat = "Desktops";
    else if (kind === "exec_cmd") cat = "Apps";
    return { category: cat, title: description };
}
