// node programs.test.mjs [quickshell folder] : every program that the shells, key files, scripts and services start is one of: part of every
// system, a file of ours, a package that both installers put in, or listed below as optional with what happens without it.
// Not seen: a name that is made while it runs, and text put together in a function; HIDDEN below names those that are known.
import { readFileSync, readdirSync, statSync, existsSync } from "node:fs";
import path from "node:path";
import { Q, eq, ok, end } from "./lib.mjs";
import { commands, written } from "./shellwords.mjs";
const HOME = path.resolve(Q, "../.."), C = path.basename(path.resolve(Q, "..")); // .config
const none = (rule, wrong) => eq(rule, [...new Set(wrong)].sort(), []);

// bash itself, and what a bare Arch and Ubuntu have (coreutils, grep, sed, util-linux, procps, systemd, dbus, iproute2, glib ...)
const SHELL = ": . [ * break cd command compgen continue coproc declare disown echo eval exec exit export false getopts jobs let local mapfile popd printf pushd pwd read readonly return set shift shopt source test trap true type ulimit umask unset wait";
const BASE = `awk base64 basename bash cat chmod cmp cp cut date df dirname env faillock file find findmnt flock free getconf getent grep head hostnamectl iconv id install ionice ip
    journalctl kill locale localectl logger loginctl losetup ls lsblk md5sum mkdir mkfifo mktemp mountpoint mv nice nproc passwd pgrep pidof pkill prlimit ps readlink realpath renice rfkill rm sed seq setpriv
    setsid sh sha1sum sha256sum sleep sort stat stdbuf sudo sync systemctl systemd-inhibit systemd-run tail timedatectl timeout top touch tput tr udevadm uname uptime wc whoami xargs zcat busctl
    dbus-send dbus-update-activation-environment gdbus gio gsettings`;
// program: package on Arch | on Ubuntu, where the name is another one
const IN = {
    brightnessctl: "", cava: "", cliphist: "", curl: "", ddcutil: "", fuzzel: "", fzf: "", grim: "", jq: "", kitty: "", make: "", nautilus: "", playerctl: "", qrencode: "", slurp: "", tmux: "", "wf-recorder": "", wtype: "", ydotool: "",
    hyprctl: "hyprland", hypridle: "", hyprlock: "", hyprpicker: "", hyprsunset: "", "hyprland-dialog": "hyprland-guiutils", qs: "quickshell", matugen: "matugen|=matugen",
    ffmpeg: "", ffplay: "ffmpeg", ffprobe: "ffmpeg", magick: "imagemagick", tesseract: "tesseract|tesseract-ocr", zbarimg: "zbar|zbar-tools", python3: "python|python3",
    pactl: "libpulse|pulseaudio-utils", paplay: "libpulse|pulseaudio-utils", "pw-play": "pipewire|pipewire-bin", "pw-link": "pipewire|pipewire-bin", "pw-cli": "pipewire|pipewire-bin", wpctl: "wireplumber",
    inotifywait: "inotify-tools", bluetoothctl: "bluez-utils|bluez", qalc: "libqalculate|qalc", orca: "", swappy: "", showtime: "", mpv: "",
    "notify-send": "libnotify|libnotify-bin", "secret-tool": "libsecret|libsecret-tools", "gnome-keyring-daemon": "gnome-keyring", "wl-copy": "wl-clipboard", "wl-paste": "wl-clipboard",
    "gtk-launch": "gtk3|libgtk-3-bin", "gtk-update-icon-cache": "gtk3|libgtk-3-bin", killall: "psmisc", pkexec: "polkit|pkexec", udisksctl: "udisks2", "update-desktop-database": "desktop-file-utils",
    "xdg-mime": "xdg-utils", "xdg-open": "xdg-utils", "xdg-terminal-exec": "", "xdg-user-dir": "xdg-user-dirs", sushi: "sushi|gnome-sushi",
};
// started only when it is there, or its place says what is missing
const OPTIONAL = {
    "apt-cache apt-get dpkg-query": "nexus-pkg and nexus-repair on Ubuntu", "pacman yay makepkg checkupdates": "nexus-pkg, nexus-repair and nexus-update on Arch",
    "fprintd-delete fprintd-enroll fprintd-list fprintd-verify": "the Fingerprint page says that fprintd is not installed (docs/INSTALL.md)",
    localsend: "only when it is installed (docs/INSTALL.md)", mpvpaper: "only for a video wallpaper, with a message (docs/INSTALL.md)", wlogout: "only when the shell does not answer (docs/INSTALL.md)",
    trans: "the translator says that it needs translate-shell", easyeffects: "the tile looks for it first", flatpak: "looked for after easyeffects", "warp-cli": "the tile looks for it first",
    nmcli: "the Wi-Fi page is empty without NetworkManager", ollama: "looked for first", snapper: "looked for first", swaybg: "looked for first", swww: "looked for first",
    hyprshot: "only when the shell does not answer; not in Ubuntu", missioncenter: "looked for first; not in Ubuntu", "wl-clip-persist": "looked for first; not in Ubuntu", hostname: "only without /etc/hostname",
    vipsthumbnail: "ImageMagick makes the picture without it", brave: "looked for first", "/usr/local/bin/nexus-brave-policy": "looked for first", "/usr/bin/plymouth": "looked for first",
    coredumpctl: "a saved freeze has no thread list without it", deactivate: "a function of the Python environment",
};

const SKIP = /(^|\/)(\.git|__pycache__|tests|translations|backup-original|icons)\/|\.(bak|pre-|orig)|quickshell\/nexus-splash\//;
const strip = t => t.replace(/(^|[\s;{}(),])\/\*[\s\S]*?\*\//g, "$1").replace(/(^|[\s;{}),])\/\/.*$/gm, "$1");
const repo = path.resolve(HOME, ".."), there = existsSync(`${repo}/packages/desktop.txt`); // else a computer in use: other programs and own files stand beside ours there
const started = {}; // program -> files
let file = "";
const add = p => (started[p] ??= new Set()).add(file);
const run = text => commands(text).forEach(add);
for (const top of [`${C}/quickshell`, `${C}/hypr`, `${C}/nexusos`, `${C}/kitty`, ".local/share/nautilus-python", ...(there ? [`${C}/systemd/user`, ".local/bin", ".local/share/applications"] : [])])
    if (existsSync(`${HOME}/${top}`)) for (const f of readdirSync(`${HOME}/${top}`, { recursive: true })) {
        const p = `${HOME}/${top}/${f}`;
        if (SKIP.test(`${top}/${f}`) || /\.(png|webp|jpg|svg|ttf|qsb|json|md|frag|vert)$/.test(f) || !statSync(p, { throwIfNoEntry: false })?.isFile()) continue;
        const t = readFileSync(p, "utf8"), first = t.slice(0, 60);
        file = path.basename(f);
        if (/\.(qml|js)$/.test(f)) {
            const s = strip(t);
            for (const m of s.matchAll(/\[\s*"([\w.+\/-]+)"\s*(?=[,\]])(?!\s*,\s*"(?:ba)?sh")/g))
                if (/(?:command\s*[:=]\s*(?:[^;\n]*[?:]\s*)?|execDetached\(|\.exec\(|\brun\w*\((?:"\w+",\s*)?|start\w*\(|launch\w*\()$/.test(s.slice(Math.max(0, m.index - 60), m.index))) add(m[1]);
            for (const m of s.matchAll(/"(?:ba)?sh",\s*"-l?c",\s*|\bAct\.shell\(|\bsh: (?=['"`])/g)) run(written(s, m.index + m[0].length));
        } else if (/\.lua$/.test(f)) {
            for (const m of t.replace(/--(?![a-z]).*$/gm, "").matchAll(/(?:exec_cmd|execute|popen|exec_once|\brun|\bsh)\(/g)) run(written(m.input, m.index + m[0].length));
        } else if (/\.(desktop|service)$/.test(f)) for (const m of t.matchAll(/^Exec\w*=[-@:+!]*(.*)$/gm)) run(m[1]);
        else if (/\.py$/.test(f) || /python/.test(first)) for (const m of t.matchAll(/(?:run|Popen|check_output|check_call|call)\(\s*\[\s*["']([\w.+\/-]+)["']/g)) add(m[1]);
        else if (/\.sh$/.test(f) || /^#!.*\b(ba)?sh/.test(first)) run(t);
    }
// written where the finder does not look (text put together in a function, a runner of our own, backticks in Lua): told by file
const HIDDEN = { swappy: `${C}/quickshell/nexus/modules/common/utils/ScreenshotAction.qml` };
for (const [p, f] of Object.entries(HIDDEN)) if (new RegExp(`\\b${p}\\b`).test(readFileSync(`${HOME}/${f}`, "utf8").replace(/--(?![a-z]).*$/gm, ""))) (started[p] ??= new Set()).add(path.basename(f));
none("program: these forms are read too", ["inotifywait", "bluetoothctl", "qalc", "hyprshot"].filter(p => !started[p])); // behind a wrapper, `sh:` entries, a helper, a joined string
ok("programs were found", Object.keys(started).length > 80);

const base = new Set(`${SHELL} ${BASE}`.split(/\s+/)), optional = new Set(Object.keys(OPTIONAL).flatMap(k => k.split(" ")));
const name = p => p.replace(/^\/usr\/(s?bin)\//, "").replace(/^\/bin\//, "");
const ours = p => /^(~|%h|\$\{?\w)/.test(p) ? !/^(~|%h)/.test(p) || existsSync(HOME + p.replace(/^(~|%h)/, "")) || (p.endsWith("nexus-rdpd") || p.endsWith("nexus-build-quickshell")) : existsSync(`${HOME}/.local/bin/${p}`);
const loose = p => /[^\w.+\/-]/.test(p) || p === "list" || p === "run" || /^[^~\/%].*\//.test(p) || p.includes("nexus-rdp"); // list: a word for setups.py; run: a function that Spotlight puts in front; a path below a variable; made while it runs, or part of the remote desktop server, which is not installed
const unknown = Object.keys(started).filter(p => !base.has(name(p)) && !(p in IN) && !optional.has(p) && !ours(p) && !loose(p) && !/^\/usr\/lib\//.test(p));
none("program: started, but in no list here", unknown.map(p => `${p} (${[...started[p]].slice(0, 3).join(", ")})`));
if (there) none("program: in a list here, but started nowhere", [...Object.keys(IN), ...optional].filter(p => !started[p]));

// ---- the packages that the installers put in (they are in the repository only)
const arch = `${repo}/packages/desktop.txt`, ubuntu = `${repo}/ubuntu/packages/ubuntu.txt`;
if (there) {
    const list = f => new Set(readFileSync(f, "utf8").split("\n").filter(l => l && !/^[#[]/.test(l)).flatMap(l => l.replace(/^\? /, "").split("=").slice(-1)));
    const A = list(arch), U = list(ubuntu), D = new Set(readFileSync(`${repo}/ubuntu/packages/downloads.tsv`, "utf8").split("\n").map(l => l.split("\t")[0]));
    const names = p => { const [a, u = a] = (IN[p] || p).split("|"); return [a, u]; };
    none("program: its package is not in packages/desktop.txt", Object.keys(IN).filter(p => !A.has(names(p)[0])));
    none("program: its package is not in ubuntu/packages/ubuntu.txt", Object.keys(IN).filter(p => { const u = names(p)[1]; return u[0] === "=" ? !D.has(u.slice(1)) : !U.has(u); }));
    const told = readFileSync(`${repo}/docs/INSTALL.md`, "utf8");
    none("program: optional, but not named in docs/INSTALL.md", Object.keys(OPTIONAL).filter(k => OPTIONAL[k].includes("INSTALL.md") && !told.includes(k.split(/[ -]/)[0])));
}
// ---- the touchpad driver is built from the source that its checksum names, and from no other
const read = f => existsSync(`${HOME}/${f}`) ? readFileSync(`${HOME}/${f}`, "utf8") : "";
const pkgbuild = read("src/nexus-libinput/PKGBUILD"), update = read(".local/bin/nexus-update");
if (pkgbuild) ok("libinput: the checksum of the download is given", /^sha256sums=\(\s*'?[0-9a-f]{64}\b/m.test(pkgbuild));
if (update) ok("libinput: nexus-update leaves the checksum alone", !/sha256sums=[^\n]*SKIP/.test(update));
end(there ? "" : " (programs, services and the package lists left out)");
