// node rank.test.mjs [quickshell folder] : what the search finds first (spotlight/Rank.js), also with typing mistakes (SearchMatch.js)
import { read, load, eq, ok, end } from "./lib.mjs";
const R = load("spotlight/Rank.js", "plain, core, text, distance, correct, app, offers, settings, about, forget, SETTINGS");

// ---- Settings, with its real pages and rows
const pages = [...read("nexus/modules/settings/SettingsPages.qml").matchAll(/\{ name: "([^"]+)"/g)].map(m => ({ name: m[1], title: m[1], words: [] }));
const rows = JSON.parse(read("nexus/modules/settings/settings_search_index.json")).map(e => ({ page: e.page, group: e.group ?? "", label: e.label, about: e.description ?? "", words: e.keywords ?? [] }));
const first = q => { const h = R.settings(q, pages, rows)[0]; return h ? h.page + (h.row && ">" + h.row) : ""; };
ok("the pages and rows are read", pages.length > 25 && rows.length > 200);
eq("every place that other words lead to exists", Object.keys(R.SETTINGS).filter(k => { const [p, r] = k.split(">"); return !pages.some(x => x.name === p) || r && !rows.some(x => x.page === p && x.label === r); }), []);
for (const [q, want] of Object.entries({
    "wifi": "Wi-Fi", "Wi-Fi": "Wi-Fi", "date": "Date & time", "updat": "Updates", "volume do": "Sound", "volume": "Sound", "screen": "Displays", "lock": "Screen lock & privacy",
    "how do I change my password": "Users>Password", "dark mode": "Theme & colours>Dark", "time zone": "Date & time>Time zone", "reso": "Displays>Resolution", "night": "Displays>Night light now",
    "taskbar": "Desktop>Dock", "windows update": "Updates", "airdrop": "Sharing>Send and receive files with LocalSend", "trackpad": "Mouse & touchpad", "storage": "About>Disk capacity", "mic": "Sound>Input device",
    "blutooth": "Bluetooth", "wallpapr": "Wallpaper", "hot corner": "Multitasking>Hot corner", "xyzzy": "", "": "" })) eq(`settings: ${q}`, first(q), want);
const two = [{ name: "Updates", title: "Updates" }, { name: "Date & time", title: "Date & time" }, { name: "Old", title: "Old", hidden: true }];
eq("letters inside another word only when nothing else fits", R.settings("date", two, []).map(h => h.page), ["Date & time"]);
eq("... but then they do", R.settings("pdat", two, []).map(h => h.page), ["Updates"]);
eq("a hidden page only by its whole name", [R.settings("ol", two, []).length, R.settings("old", two, [])[0]?.page], [0, "Old"]);
const row = (label, more) => ({ page: "Updates", group: "g", label, ...more }), found = (q, ...r) => R.settings(q, two, r).filter(h => h.row).map(h => h.row);
eq("a row by its description and keywords", [found("nightly", row("Channel", { about: "Stable or nightly" })), found("beta", row("Channel", { words: ["beta"] })), found("ni", row("Channel", { about: "nightly" }))], [["Channel"], ["Channel"], []]);
eq("the same row once, a row of an unknown page never", [found("channel", row("Channel"), row("Channel")), R.settings("channel", two, [{ page: "Gone", group: "", label: "Channel" }]).length], [["Channel"], 0]);

// ---- names: the better fit is always higher
const order = ["mail", "mail box", "my mail", "mailbox", "my mailbox", "email client"].map(n => R.text(n, "mail"));
ok("the same > first word > a word > beginning > beginning of a later word > inside", order.every((s, i) => s > 0 && (i === 0 || s < order[i - 1])));
eq("no fit", [R.text("mail", "mailbox"), R.text("email", "mai"), R.text("", "a"), R.text("a", "")], [0, 0, 0, 0]);
ok("every typed word begins a word", R.text("visual studio code", "stu cod") > 600 && R.text("visual studio code", "stu xod") === 0);
ok("a shorter name comes first", R.text("files", "fil") > R.text("filezilla", "fil"));

// ---- programs
const A = (id, name, genericName, categories, more) => ({ id, name, genericName, categories, keywords: [], bin: "", ...more });
const apps = [A("brave-browser", "Brave", "Web Browser", ["WebBrowser"]), A("chromium", "Chromium", "Web Browser", ["WebBrowser"]), A("org.gnome.Nautilus", "Files", "", ["FileManager"], { keywords: ["folder"], bin: "nautilus" }),
    A("kitty", "kitty", "Terminal emulator", ["System", "TerminalEmulator"]), A("org.gnome.TextEditor", "Text Editor", "", ["TextEditor"]), A("micro", "Micro", "Text Editor", ["TextEditor"]), A("btop", "btop++", "System Monitor", ["System", "Monitor", "ConsoleOnly"]),
    A("io.missioncenter.MissionCenter", "Mission Center", "", ["System", "Monitor"]), A("org.gnome.Calculator", "Calculator", "", ["Utility"], { keywords: ["math"] }), A("org.gnome.Loupe", "Image Viewer", "", ["Graphics", "Viewer"]), A("com.spotify", "Spotify", "Music Player", ["Audio", "Player"])];
const best = q => { const l = apps.map(a => [a.name, R.app(a, q)]).filter(x => x[1] > 0).sort((a, b) => b[1] - a[1]); return l[0]?.[0] ?? ""; };
for (const [q, want] of Object.entries({ "files": "Files", "nautilus": "Files", "finder": "Files", "folder": "Files", "chrome": "Chromium", "browser": "Brave", "bro": "Brave", "notepad": "Text Editor", "text": "Text Editor", "cmd": "kitty",
    "task manager": "Mission Center", "btop": "btop++", "calc": "Calculator", "math": "Calculator", "photos": "Image Viewer", "spot": "Spotify", "s": "Spotify", "zzz": "", "": "" })) eq(`program: ${q}`, best(q), want);
ok("a tool for experts comes after an ordinary program", R.app(apps[5], "text editor") < R.app(apps[4], "text editor") && R.app(apps[6], "b") === 0);
eq("a program to get, only when there is none", [R.offers("excel", apps).map(o => o.kind), R.offers("browser", apps), R.offers("ou", apps), R.offers("outl", apps).map(o => o.kind)], [["office"], [], [], ["mail"]]);
eq("what it is, when the name does not say it", [R.about(apps[0]), R.about(A("x", "Web Browser", "Web Browser")), R.about(A("btop", "btop++", ""))], ["Web Browser", "", "Processes, in a terminal"]);

// ---- typing mistakes
eq("steps between two words", [["abc", "abc"], ["abc", "abd"], ["abc", "ab"], ["abc", "acb"], ["abcd", "badc"], ["a", "abcd"]].map(([a, b]) => R.distance(a, b)), [0, 1, 1, 1, 2, 9]);
const names = apps.map(a => a.name);
for (const [q, want] of Object.entries({ "browsr": "browser", "clac": "calculator", "calcualtor": "calculator", "nautlius": "nautilus", "keybord": "keyboard", "cromium": "chromium", "xqzw": "", "ab": "" })) eq(`meant: ${q}`, R.correct(q, names), want);
const { typoQuality } = load("spotlight/SearchMatch.js", "typoQuality");
eq("nearly the same", [typoQuality("firefox", "firefox", 4), typoQuality("mission center", "centre", 4) > .6, typoQuality("calculator", "clac", 4) > 0, typoQuality("firefox", "kitty", 4), typoQuality("files", "fil", 4), typoQuality("text editor", "text edit", 4)], [1, true, false, 0, 0, 0]);

// ---- words every search must survive
for (const q of ["constructor", "toString", "valueOf", "hasOwnProperty", "__proto__"]) eq(`search for ${q}`, [R.plain(q), R.settings(q, two, []).length], [q === "__proto__" ? "proto" : q.toLowerCase(), 0]);
for (const [name, want] of Object.entries({ "report_2024.pdf": "report 2024 pdf", "Tax (final)": "tax final", "Date & time": "date time", "C++": "c++", "Größe": "große", "日本語.txt": "日本語 txt", "বাংলা_নোট": "বাংলা নোট", "🎉party": "party", "Wi-Fi": "wifi", "E-Mail": "email", "it’s": "its" })) eq(`plain: ${name}`, R.plain(name), want.normalize("NFD").replace(/[\u0300-\u036f]/g, ""));
R.forget(); eq("nothing typed", R.plain(""), "");
eq("the words that only ask", ["how do i change my password", "volume do", "settings", "turn on bluetooth"].map(R.core), ["password", "volume do", "settings", "bluetooth"]);
// QML's engine takes \p{L} without an error and never matches it, which node does not show
for (const f of ["Rank", "Calc", "Remind", "Zones", "Snippets", "SearchMatch"]) ok(`${f}.js: no pattern with \\p{}`, !/\\p\{[^\n]*\/[a-z]*u/.test(read(`spotlight/${f}.js`).replace(/^\s*\/\/.*$/gm, "")));
end();
