.pragma library
// How well a name fits what somebody typed. Used by the search in Settings and by Spotlight, which has the same file
// (spotlight/Rank.js): whole words and names first, then the words people know from Windows and macOS, then beginnings of
// words, then descriptions. Letters in the middle of another word ("date" in "Updates") count only when nothing else fits.

// lower case, no accents, "Wi-Fi" = "wifi", everything that is not a letter or number is a space
let _memo = new Map(); // not an object: "constructor" is a word like any other
function forget() { _memo = new Map(); } // when the search closes: nothing is kept
function plain(s) {
    const t = (s ?? "").toString();
    let p = _memo.get(t);
    if (p === undefined) _memo.set(t, p = _plain(t));
    return p;
}
// Everything between the letters and numbers of any script, by its place in Unicode: QML's engine does not support \p{L}
// (no error, no match), so the ranges are listed. Emoji are the pairs at the end.
const GAPS = /(?:[\u0000-*,-\/:-`{-\u00a9\u00ab-\u00b1\u00b4\u00b6-\u00b8\u00bb\u00bf\u00d7\u00f7\u055a-\u055f\u0589\u060c\u061b\u061f\u066a-\u066d\u06d4\u0964\u0965\u1680\u2000-\u206f\u20a0-\u20cf\u2190-\u245f\u2500-\u2bff\u3000-\u3004\u3008-\u3020\u3030\u303d\u30fb\ufe00-\ufe6f\uff01-\uff0f\uff1a-\uff20\uff3b-\uff40\uff5b-\uff65]|[\ud83c-\ud83e][\udc00-\udfff])+/g;
function _plain(s) {
    return s.toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "")
        .replace(/\bwi[- ]f(?=i?\b)/g, "wif").replace(/\be-mail/g, "email").replace(/['’]/g, "").replace(GAPS, " ").trim();
}

// words that only ask ("how do I change my password" = "password")
const FILLER = { how: 1, "do": 1, i: 1, to: 1, my: 1, the: 1, a: 1, an: 1, change: 1, set: 1, open: 1, where: 1, is: 1, find: 1, adjust: 1, "turn": 1, on: 1, setting: 1, settings: 1, preferences: 1, options: 1, configure: 1 };
const BEGUN = { "do": 1, to: 1, i: 1, a: 1, an: 1, is: 1 }; // at the end of a query: rather the start of a word ("volume do" = down)
function core(q) {
    const w = q.split(" ").filter((x, n, all) => !FILLER[x] || BEGUN[x] && n > 0 && n === all.length - 1);
    return w.length ? w.join(" ") : q;
}

// 0 = no; 1000 the same, 930 its first word, 880 one of its words, 860.. its beginning, 760.. beginning of a later word,
// 700 every typed word begins a word in it, 300 letters inside a word (4 letters or more)
function text(name, q) {
    if (!name || !q || q.length > name.length + 60) return 0; // a pasted page of text is no name
    if (name === q) return 1000;
    if (name.startsWith(q + " ")) return 930 - Math.min(name.length - q.length, 20);
    if (name.endsWith(" " + q) || name.includes(" " + q + " ")) return 880 - Math.min(name.length - q.length, 40);
    if (name.startsWith(q)) return 860 - Math.min(name.length - q.length, 40);
    const at = name.indexOf(" " + q);
    if (at >= 0) return 760 - Math.min(at, 40);
    const words = q.split(" ");
    if (words.length > 1 && words.every(w => name.startsWith(w) || name.includes(" " + w))) return 700 - Math.min(name.length - q.length, 60);
    return q.length >= 4 && name.includes(q) ? 300 - Math.min(name.length, 60) : 0;
}

// typing mistakes: letters added, missing, wrong or swapped
function distance(a, b) {
    if (Math.abs(a.length - b.length) > 2) return 9;
    let p2 = [], p1 = Array.from({ length: b.length + 1 }, (_, j) => j);
    for (let i = 1; i <= a.length; i++) {
        const c = [i];
        for (let j = 1; j <= b.length; j++) {
            c[j] = Math.min(p1[j] + 1, c[j - 1] + 1, p1[j - 1] + (a[i - 1] === b[j - 1] ? 0 : 1));
            if (i > 1 && j > 1 && a[i - 1] === b[j - 2] && a[i - 2] === b[j - 1]) c[j] = Math.min(c[j], p2[j - 2] + 1);
        }
        p2 = p1; p1 = c;
    }
    return p1[b.length];
}

function swapped(a, b) { // the same letters, two neighbours changed places
    let i = 0;
    while (i < a.length && a[i] === b[i]) i++;
    return a.length === b.length && i < a.length - 1 && a[i] === b[i + 1] && a[i + 1] === b[i] && a.slice(i + 2) === b.slice(i + 2);
}

// The known word or name that was probably meant ("browsr" -> "browser"), "" = none. One mistake in 5 letters, two in 7;
// the first letter must be right (c and k count as the same). An unfinished word counts too: "clac" is on its way to "calculator".
function correct(query, names) {
    const q = plain(query), first = c => c === "k" ? "c" : c;
    if (q.length < 4) return "";
    let best = "", least = q.length >= 7 ? 3 : 2;
    const look = w => {
        if (w.length < 4 || first(w[0]) !== first(q[0])) return;
        const d = distance(w, q);
        if (d > 0 && d < least && q.length >= 5) { least = d; best = w; }
    };
    // the beginning of a longer word with two letters swapped, or from 5 letters on one letter wrong, missing or too many
    const begun = w => {
        if (best || w.length < q.length + 2 || first(w[0]) !== first(q[0])) return;
        const from = w.slice(0, q.length);
        if (swapped(from, q) || (q.length >= 5 && [from, w.slice(0, q.length - 1), w.slice(0, q.length + 1)].some(x => distance(x, q) === 1))) best = w;
    };
    const p = _prep();
    const all = f => {
        for (const n of names) { const name = plain(n); f(name); if (name.includes(" ")) name.split(" ").forEach(f); }
        for (const k in p.kinds) p.kinds[k].forEach(f);
        for (const e of p.settings) e.words.forEach(f);
    };
    all(look);
    if (!best) all(begun);
    return best;
}

// ---------------------------------------------------------------- other words for things in Settings
// "Page" or "Page>Row" (English names): what people type. A name that does not exist (yet) is skipped.
const SETTINGS = {
    "Users": ["user", "users", "account", "accounts", "add user", "new user", "second user", "other user", "family", "other people", "switch user", "profile", "profile picture", "login picture", "account picture", "avatar", "your info", "user name", "username"],
    "Users>Password": ["password", "passwords", "login password", "sign in options", "pin", "passcode", "forgot password"],
    "Date & time": ["date", "time", "clock", "date and time"],
    "Date & time>Time zone": ["time zone", "timezone"],
    "Date & time>Time format": ["24", "24h", "12h", "24 hour", "24 hour clock", "12 hour", "am pm"],
    "Region & language": ["language", "languages", "region", "country", "locale", "translation"],
    "Region & language>System language": ["system language", "display language"],
    "Region & language>Calendar": ["first day of week"],
    "Calendars": ["calendar", "calendars", "google calendar", "outlook calendar", "agenda", "events", "appointments", "ical", "calendar sync"],
    "Apps": ["apps", "app", "default apps", "default app", "default programs", "default browser", "default applications", "file types", "open with", "startup", "startup apps", "startup programs", "autostart", "login items",
        "install", "install app", "install apps", "install software", "install program", "uninstall", "uninstall app", "uninstall program", "remove app", "add remove programs", "programs and features", "apps and features", "app store", "store", "microsoft store", "software", "software center", "software centre", "download apps", "programs", "program", "new apps", "browser", "web browser", "chrome", "google chrome", "firefox", "safari", "edge", "microsoft edge", "internet explorer", "opera", "brave", "email", "mail", "outlook", "office", "word", "excel", "powerpoint"],
    "Typography & motion": ["font", "fonts", "typeface", "letters"],
    "Accessibility>Large text": ["font size", "text size", "bigger text", "larger text", "large text", "small text", "make text bigger"],
    "Accessibility>Cursor size": ["cursor", "cursor size", "pointer size", "mouse pointer", "pointer", "bigger cursor"],
    "Accessibility>Zoom": ["zoom", "magnifier", "magnify", "screen zoom"],
    "Accessibility>Screen reader": ["screen reader", "narrator", "voiceover", "voice over", "orca", "read aloud"],
    "Accessibility>High contrast": ["high contrast", "contrast"],
    "Accessibility": ["ease of access", "universal access", "accessibility", "assistive", "disability"],
    "Printers": ["printer", "printers", "print", "printing", "scanner", "scanners", "printers and scanners", "add printer"],
    "Wi-Fi": ["wifi", "wireless", "wlan", "internet", "internet connection"],
    "Wi-Fi>Airplane mode": ["airplane mode", "aeroplane mode", "flight mode", "airplane"],
    "Wi-Fi>Turn on Wi-Fi hotspot…": ["hotspot", "mobile hotspot", "tethering", "share internet", "internet sharing"],
    "Network": ["network", "ethernet", "lan", "cable", "wired", "ip address", "dns"],
    "Network>Add a VPN": ["vpn", "add vpn"],
    "Network>Network proxy": ["proxy", "proxy server"],
    "Bluetooth": ["bluetooth", "headphones", "headset", "earbuds", "airpods", "pair device", "add device", "wireless headphones"],
    "Sharing>Send and receive files with LocalSend": ["airdrop", "nearby share", "nearby sharing", "quick share", "send files"],
    "Sharing>Remote desktop": ["remote desktop", "screen sharing", "remote access"],
    "Sharing": ["sharing", "file sharing"],
    "Displays": ["display", "displays", "screen", "monitor", "monitors", "second screen", "second monitor", "external display", "external monitor", "projector", "extend display", "screen settings"],
    "Displays>Resolution": ["resolution", "screen resolution", "display resolution"],
    "Displays>Brightness": ["brightness", "screen brightness", "dim screen", "backlight"],
    "Displays>Night light now": ["night light", "night shift", "blue light", "blue light filter", "night mode", "f lux"],
    "Displays>Orientation": ["orientation", "rotate", "rotate screen", "screen rotation", "rotate display", "portrait"],
    "Displays>Refresh rate": ["refresh rate", "hz", "hertz"],
    "Displays>Scale": ["scale", "scaling", "display scaling", "make everything bigger"],
    "Sound": ["sound", "sounds", "volume", "audio", "mute", "volume mixer", "sound settings"],
    "Sound>Output device": ["speaker", "speakers", "sound output", "output device", "audio output"],
    "Sound>Input device": ["microphone", "mic", "microphones", "sound input", "input device"],
    "Power": ["battery", "power", "energy", "battery life", "power options"],
    "Power>Sleep": ["sleep", "standby", "suspend", "hibernate", "power and sleep"],
    "Power>Power saver": ["battery saver", "low power mode", "power saving", "energy saver", "power saver"],
    "Power>Screen blank": ["screensaver", "screen saver", "screen off", "turn off screen", "screen timeout", "blank screen", "screen turns off"],
    "Power>When the lid is closed": ["lid", "close lid", "laptop lid"],
    "Mouse & touchpad": ["mouse", "touchpad", "trackpad", "mouse settings"],
    "Mouse & touchpad>Mouse speed": ["mouse speed", "pointer speed", "tracking speed", "cursor speed", "mouse sensitivity"],
    "Mouse & touchpad>Natural scrolling": ["scrolling", "scroll direction", "natural scrolling", "reverse scrolling"],
    "Mouse & touchpad>Primary button": ["left handed", "left handed mouse", "swap mouse buttons", "right click"],
    "Mouse & touchpad>Tap to click": ["tap to click", "tap"],
    "Keyboard": ["keyboard", "keyboard layout", "keyboard language", "input method", "input source", "input sources", "typing", "add keyboard"],
    "Keyboard>Caps Lock key": ["caps lock", "caps", "modifier keys"],
    "Keyboard shortcuts": ["shortcut", "shortcuts", "keyboard shortcuts", "hotkey", "hotkeys", "key bindings", "keybindings"],
    "Gestures": ["gesture", "gestures", "swipe", "touchpad gestures", "trackpad gestures"],
    "Wallpaper": ["wallpaper", "wallpapers", "background", "desktop background", "desktop picture", "background picture", "change background"],
    "Theme & colours": ["theme", "themes", "color", "colors", "colour", "colours", "accent color", "personalization", "personalisation", "personalize", "appearance", "customize", "look"],
    "Theme & colours>Dark": ["dark", "dark mode", "dark theme"],
    "Theme & colours>Light": ["light mode", "light theme"],
    "Theme & colours>Transparency": ["transparency", "transparency effects", "transparent"],
    "Desktop>Dock": ["dock", "taskbar", "task bar", "start menu"],
    "Desktop>Widget gallery": ["widget", "widgets", "gadgets", "desktop widgets"],
    "Desktop>Use my location": ["weather"],
    "Desktop>Save screenshots to": ["screenshot", "screenshots", "screenshot folder", "print screen"],
    "Top bar": ["top bar", "menu bar", "menubar", "panel", "status bar", "system tray"],
    "Multitasking": ["multitasking", "snap windows", "virtual desktops", "spaces"],
    "Multitasking>Hot corner": ["hot corner", "hot corners", "screen corners"],
    "Notifications": ["notification", "notifications", "alerts", "action center"],
    "Notifications>Do not disturb": ["do not disturb", "focus", "focus assist", "dnd", "quiet hours", "silent mode"],
    "Search": ["search", "spotlight", "search settings"],
    "Screen lock & privacy": ["privacy", "lock screen", "screen lock", "security", "permissions"],
    "Screen lock & privacy>Location services": ["location", "location services", "gps"],
    "Screen lock & privacy>Usage indicators": ["camera", "webcam", "camera access"],
    "Screen lock & privacy>Empty trash": ["trash", "recycle bin", "empty trash", "empty recycle bin", "bin", "deleted files"],
    "Fingerprint": ["fingerprint", "fingerprint login", "touch id", "windows hello", "biometrics"],
    "Updates": ["update", "updates", "windows update", "software update", "system update", "check for updates", "upgrade"],
    "Recovery": ["recovery", "backup", "back up", "time machine", "restore", "restore files", "system restore", "file history", "undelete", "recover deleted files", "reset pc", "factory reset"],
    "About": ["about", "system information", "system info", "about this mac", "about this pc", "specs", "this pc", "version", "serial number"],
    "About>Device name": ["computer name", "device name", "pc name", "rename pc", "hostname"],
    "About>Disk capacity": ["storage", "disk space", "free space", "hard drive", "disk", "disk usage"],
    "About>Memory": ["memory", "ram"]
};

// ---------------------------------------------------------------- kinds of programs
// words = what people call them; is = desktop file categories (every one of a list), id = or one of these names
const KINDS = {
    web: { offer: "Get a web browser", words: ["browser", "web browser", "internet", "internet browser", "web", "www", "chrome", "google chrome", "google", "safari", "edge", "microsoft edge", "firefox", "mozilla", "opera", "brave", "internet explorer"], is: [["WebBrowser"]] },
    mail: { offer: "Get a mail program", words: ["mail", "email", "e mail", "outlook", "thunderbird", "apple mail"], is: [["Email"]] },
    office: { offer: "Get an office suite", words: ["office", "word", "microsoft word", "excel", "microsoft excel", "powerpoint", "microsoft office", "pages", "numbers", "keynote", "spreadsheet", "word processor", "presentation", "documents", "libreoffice", "docx", "xlsx"], is: [["WordProcessor"], ["Spreadsheet"], ["Office", "X-Red-Hat-Base"]], id: /libreoffice|onlyoffice/i },
    calendar: { offer: "Get a calendar", words: ["calendar", "ical", "appointments"], is: [["Calendar"]] },
    camera: { offer: "Get a camera program", words: ["camera", "webcam", "photo booth"], id: /snapshot|cheese|kamoso/i },
    files: { words: ["finder", "file explorer", "explorer", "windows explorer", "my computer", "this pc", "file manager", "files", "folders", "folder", "my documents", "downloads", "my files", "nautilus"], is: [["FileManager"]] },
    text: { offer: "Get a simple text editor", words: ["notepad", "textedit", "text edit", "text editor", "notes", "wordpad", "editor", "sticky notes"], is: [["TextEditor"]], not: /micro|vim|code|emacs|nano/i },
    terminal: { words: ["cmd", "command prompt", "command line", "powershell", "terminal", "windows terminal", "console", "shell"], is: [["TerminalEmulator"]] },
    monitor: { words: ["task manager", "activity monitor", "system monitor", "processes", "force quit", "resource monitor", "end task"], is: [["System", "Monitor"]] },
    pictures: { words: ["photos", "pictures", "photo", "picture viewer", "photo viewer", "image viewer", "images", "preview", "gallery"], is: [["Viewer", "Graphics"], ["Photography"]], not: /papers|evince|okular/i },
    pdf: { words: ["pdf", "pdf reader", "pdf viewer", "acrobat", "adobe reader", "adobe acrobat", "document viewer", "preview"], is: [["Viewer", "Office"]] },
    music: { words: ["music", "itunes", "apple music", "media player", "windows media player", "groove music", "songs"], is: [["Audio", "Player"], ["Music"]] },
    video: { words: ["video", "videos", "movies", "movie", "film", "quicktime", "video player", "vlc", "dvd", "tv"], is: [["Video", "Player"], ["Player", "AudioVideo"]] }
};
// tools for people who know them: they come after ordinary programs, and are found first by their own name
const TOOLS = /^(lstopo|qv4l2|qvidcap|btop|htop|nvtop|avahi-discover|bssh|bvnc|assistant|designer|linguist|qdbusviewer|cmake-gui|qt[56]ct|kvantummanager|micro|vim|nvim|xterm|uxterm|uuctl|electron\d*|jconsole.*|jshell.*|java.*|org\.gnupg.*|re\.fossplant\.songrec|pavucontrol.*|rofi.*|fuzzel)$/i;
const TOOL_CATEGORIES = ["ConsoleOnly", "Debugger", "Building", "Documentation", "GUIDesigner"];
function isTool(id, categories) {
    return TOOLS.test((id ?? "").replace(/\.desktop$/, "")) || (categories ?? []).some(c => TOOL_CATEGORIES.includes(c));
}
// what a program is, in words, for names that do not say it
const PLAIN = { lstopo: "Processor layout, for experts", qv4l2: "Camera test, for experts", qvidcap: "Camera test, for experts", btop: "Processes, in a terminal", nvtop: "Graphics card load, in a terminal", "re.fossplant.songrec": "Names the song that is playing",
    mpv: "Plays videos and music", kitty: "Terminal, for typed commands", micro: "Text editor, in a terminal", "qt6ct": "Look of some programs, for experts" };
function about(app) {
    const name = plain(app.name), g = PLAIN[app.id] || app.genericName || "";
    return g && plain(g) !== name && !name.includes(plain(g)) ? g : "";
}

function _in(words, q, prefix) { // 2 = one of the words, 1 = the beginning of one
    if (words.includes(q)) return 2;
    return q.length >= (prefix ?? 3) && words.some(w => w.startsWith(q)) ? 1 : 0;
}
function _rest(words, q) { return Math.min(40, ...words.filter(w => w.startsWith(q)).map(w => w.length - q.length)); } // letters still to type
function _is(kind, app) {
    const k = KINDS[kind], c = app.categories ?? [];
    if (k.not && k.not.test(app.id)) return false;
    return !!(k.id && k.id.test(app.id)) || (k.is ?? []).some(all => all.every(x => c.includes(x)));
}
let _plainWords = null;
function _words(map) { return Object.keys(map).map(k => ({ key: k, words: map[k].map(plain) })); }
function _prep() {
    if (_plainWords) return _plainWords;
    const kinds = {};
    for (const k in KINDS) kinds[k] = KINDS[k].words.map(plain);
    return _plainWords = { settings: _words(SETTINGS), kinds: kinds };
}

// ---------------------------------------------------------------- programs
// app: { id, name, genericName, keywords[], categories[], bin }
function app(a, query) {
    const q = plain(query);
    if (!q) return 0;
    const id = (a.id ?? "").replace(/\.desktop$/, "");
    const last = plain(id.split(".").pop());
    if (q.length < 2) return isTool(id, a.categories) ? 0 : plain(a.name).startsWith(q) ? 900 : plain(a.name).includes(" " + q) ? 760 : plain(a.genericName).startsWith(q) ? 700 : 0;
    const name = text(plain(a.name), q), own = Math.max(name, last === q || plain(a.bin) === q ? 990 : 0);
    let s = Math.max(own, text(plain(a.genericName), q) * 0.72, last.startsWith(q) ? 700 : 0);
    for (const k of (a.keywords ?? [])) s = Math.max(s, text(plain(k), q) >= 700 ? text(plain(k), q) * 0.65 : 0);
    const kinds = _prep().kinds;
    for (const k in kinds) {
        const hit = _in(kinds[k], q);
        if (hit && (hit === 2 || !isTool(id, a.categories)) && _is(k, a)) s = Math.max(s, hit === 2 ? 945 : 800); // "bro" = the browser, before the Settings page that lists browsers
    }
    // the closest relative of the name that was typed
    if (last === "chromium" && /^(google )?chrome$/.test(q)) s = 960;
    const tool = isTool(id, a.categories);
    if (tool && own < 860) s *= 0.55;
    // A program whose name, or what it says it is ("Web Browser"), starts with the typed letters comes before settings and
    // commands that only start like this ("set": Settings, not Set a reminder). The whole name of a setting still wins.
    const kind = plain(a.genericName);
    if (plain(a.name).startsWith(q) && (!tool || q.length >= 4)) s = Math.max(s, tool ? 900 : q.includes(" ") ? 949 : 935);
    else if (!tool && kind.startsWith(q)) s = Math.max(s, kind === q ? 951 : q.includes(" ") ? 948 : 932);
    else if (!tool && q.length >= 3 && kind.split(" ").length <= 3) s = Math.max(s, ...kind.split(" ").filter(w => w.startsWith(q)).map(w => 914 - (w.length - q.length) / 10)); // "bro"
    return s;
}
function has(kind, apps) { return apps.some(a => _is(kind, a)); }
// the kinds of program somebody asks for and this computer does not have: [{ kind, name, score }]
function offers(query, apps) {
    const q = plain(query), out = [];
    if (q.length < 3) return out;
    const kinds = _prep().kinds;
    for (const k in kinds) {
        const hit = KINDS[k].offer ? _in(kinds[k], q, 4) : 0;
        if (hit && !has(k, apps)) out.push({ kind: k, name: KINDS[k].offer, score: hit === 2 ? 946 : 715 });
    }
    return out;
}

// ---------------------------------------------------------------- Settings
// pages: [{ name, title, section, words[], hidden }] (title = translated), rows: [{ page, group, label, title, about, words[] }]
// -> [{ page, row, group, title, score }], best first; the same words always give the same order
function settings(query, pages, rows) {
    const all = plain(query), q = core(all);
    if (!q) return [];
    const words = q.split(" "), hits = [], meant = {};
    for (const e of _prep().settings) {
        const exact = e.words.includes(all) || e.words.includes(q);
        if (exact) meant[e.key] = 970;
        else if (q.length >= 2 && e.words.some(w => w.startsWith(q))) meant[e.key] = 860 - _rest(e.words, q);
        else if (words.length > 1 && e.words.some(w => w.length > 3 && (" " + q + " ").includes(" " + w + " "))) meant[e.key] = 640;
    }
    const less = q === all ? 1 : 0.85; // "open s" is rather Open Settings than Sound
    const weigh = s => s >= 900 ? s : s * less;
    pages.forEach((p, i) => {
        const name = plain(p.name);
        let s = Math.max(text(name, q), text(plain(p.title), q));
        if (p.hidden) s = name === all ? 1000 : 0;
        else {
            // its own name begins like this, and it is one of its words: before the programs of that kind ("reso")
            s = Math.max(s, meant[p.name] === 820 && s >= 800 ? 835 : meant[p.name] ?? 0);
            if (s < 700) for (const w of (p.words ?? [])) s = Math.max(s, plain(w) === q ? 700 : q.length > 2 && plain(w).startsWith(q) ? 520 : 0);
            if (s < 480 && p.section && text(plain(p.section), q) >= 700) s = 480;
        }
        if (s > 0) hits.push({ page: p.name, row: "", group: "", title: p.title ?? p.name, score: weigh(s), kind: 0, at: i });
    });
    const order = {}, seen = {};
    pages.forEach((p, i) => order[p.name] = i);
    rows.forEach((r, i) => {
        if (order[r.page] === undefined) return;
        let label = Math.max(text(plain(r.label), q), r.title ? text(plain(r.title), q) : 0);
        let s = label >= 1000 ? 940 : label * 0.92;
        const m = meant[r.page + ">" + r.label] ?? 0;
        s = Math.max(s, m === 820 && label >= 800 ? 835 : m);
        if (s < 500) {
            const hay = " " + plain(`${r.title ?? ""} ${r.label} ${r.group} ${r.about ?? ""}`) + " ";
            const extra = " " + (r.words ?? []).map(plain).join(" ") + " ";
            const starts = h => words.every(w => h.includes(" " + w));
            if (words.every(w => hay.includes(" " + w + " "))) s = Math.max(s, 500);
            else if (q.length >= 3 && (starts(hay) || starts(extra) || words.every(w => hay.includes(" " + w) || extra.includes(" " + w)))) s = Math.max(s, 420);
        }
        const key = r.page + ">" + r.group + ">" + r.label;
        if (s <= 0 || seen[key]) return;
        seen[key] = true;
        hits.push({ page: r.page, row: r.label, group: r.group ?? "", title: r.title ?? r.label, score: weigh(s), kind: 1, at: order[r.page] * 1000 + i });
    });
    // nothing at all: a typing mistake ("blutooth")
    if (!hits.length && q.length >= 5) for (const e of _prep().settings) {
        const [page, row] = e.key.split(">"), at = order[page];
        const r = row ? rows.find(x => x.page === page && x.label === row) : null;
        if (at === undefined || (row && !r)) continue;
        const d = Math.min(...e.words.map(w => distance(w, q)), row ? 9 : distance(plain(page), q));
        if (d <= (q.length >= 8 ? 2 : 1)) hits.push({ page: page, row: row ?? "", group: r?.group ?? "", title: row ? r.title ?? row : pages[at].title ?? page, score: 100 - d * 10, kind: row ? 1 : 0, at: at });
    }
    hits.sort((a, b) => b.score - a.score || a.kind - b.kind || a.at - b.at);
    // letters inside other words only when nothing better was found
    const best = hits.length ? hits[0].score : 0;
    return best >= 420 ? hits.filter(h => h.score > 300) : hits;
}
