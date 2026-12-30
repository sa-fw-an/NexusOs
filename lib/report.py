#!/usr/bin/env python3
"""report.py REPOSITORY < what the doctor said: writes ~/nexusos-report-DATE.txt, what a bug report needs, and prints its path.
Only what is named here gets in: versions, parts of the computer, states of our services, and from the logs the place in the code
with the kind of error, never the text of a message (it may hold a title, a file or a network). It sends nothing.
Works without the desktop, on a text console."""
import collections, datetime, glob, json, os, platform, re, shutil, subprocess, sys

HOME = os.path.expanduser("~")
CACHE = os.path.join(os.environ.get("XDG_CACHE_HOME") or HOME + "/.cache", "nexus")

def run(*cmd):
    try: return subprocess.run(cmd, capture_output=True, text=True, errors="replace", timeout=8, env={**os.environ, "LC_ALL": "C"}).stdout.strip()
    except (OSError, subprocess.TimeoutExpired): return ""
def read(p, last=None):
    try:
        with open(p, "rb") as h:
            if last: h.seek(0, 2); h.seek(max(0, h.tell() - last))
            return h.read().decode("utf-8", "replace")
    except OSError: return ""

def versions(repo):
    d = dict(re.findall(r'^(\w+)="?([^"\n]*)', read("/etc/os-release"), re.M))
    yield "system", d.get("PRETTY_NAME", "?")
    yield "kernel", platform.release()
    yield "NexusOS", run("git", "-C", repo, "log", "-1", "--format=%h of %cs") or "not a git clone"
    names = ["hyprland", "quickshell", "quickshell-git", "qt6-base", "qt6-declarative", "mesa", "pipewire", "wireplumber", "networkmanager", "bluez", "upower", "systemd", "libinput", "xdg-desktop-portal-hyprland"]
    if shutil.which("pacman"): yield from sorted({tuple(l.split(" ", 1)) for l in run("pacman", "-Q", *names).splitlines() if " " in l})
    elif shutil.which("dpkg-query"):
        names += ["libqt6core6t64", "libqt6qml6", "libgl1-mesa-dri", "network-manager", "libinput10"]
        yield from (tuple(l.split(" ", 1)) for l in run("dpkg-query", "-W", "-f", "${binary:Package} ${Version}\n", *names).splitlines() if re.search(r" \S", l))
    yield "Quickshell starts", next(iter(re.findall(r"^[Qq]uickshell v?[\d.]+", run("qs", "--version"), re.M)), "no")

def computer():
    dmi = "/sys/class/dmi/id/"
    yield "model", " ".join(read(dmi + f).strip() for f in ("sys_vendor", "product_name")) or "?"
    yield "processor", next(iter(re.findall(r"^model name\s*: (.*)", read("/proc/cpuinfo"), re.M)), "?") + f", {os.cpu_count()} threads"
    for l in run("lspci").splitlines():
        if re.search(r" (VGA compatible|3D|Display) controller", l): yield "graphics", l.split(": ", 1)[-1]
    m = dict(re.findall(r"^(\w+):\s+(\d+)", read("/proc/meminfo"), re.M))
    yield "memory", f"{int(m.get('MemTotal', 0)) // 1024} MB, {int(m.get('MemAvailable', 0)) // 1024} free, swap {int(m.get('SwapTotal', 0)) // 1024}"
    u = shutil.disk_usage(HOME); yield "disk of the home folder", f"{u.free // 10**9} of {u.total // 10**9} GB free, " + (run("stat", "-f", "-c", "%T", HOME) or "?")
    yield "battery", "yes" if glob.glob("/sys/class/power_supply/BAT*") else "no"
    yield "backlight", ", ".join(sorted(os.listdir("/sys/class/backlight"))) if os.path.isdir("/sys/class/backlight") else "none"
    try: mons = json.loads(run("hyprctl", "monitors", "all", "-j"))
    except ValueError: mons = []
    for s in mons if isinstance(mons, list) else []: yield "screen", f"{s.get('name')} {s.get('make')} {s.get('model')} {s.get('width')}x{s.get('height')}@{round(s.get('refreshRate', 0))} scale {s.get('scale')}"

def services(repo):
    ours = sorted({os.path.basename(p) for p in glob.glob(glob.escape(repo) + "/home/.config/systemd/user/nexus-*.*")})
    for scope, units in (("--user", ours + ["pipewire.service", "wireplumber.service", "xdg-desktop-portal-hyprland.service"]), ("--system", ["bluetooth.service", "upower.service", "NetworkManager.service"])):
        for u in units:
            a = dict(l.split("=", 1) for l in run("systemctl", scope, "show", u, "-p", "LoadState,ActiveState,Result,NRestarts").splitlines() if "=" in l)
            if a: yield u, "not installed" if a.get("LoadState") == "not-found" else f"{a.get('ActiveState')}, {a.get('Result')}, restarted {a.get('NRestarts', 0)} times"

def crashes():
    programs = ("qs", "quickshell", "Hyprland", "hyprlock", "hypridle", "xdg-desktop-portal-hyprland", "nautilus", "kitty")
    for l in run("coredumpctl", "list", "--no-pager", "--since=-14days").splitlines():
        m = re.match(r"\w{3} (\S+ \S+) \S+ +\d+ +\d+ +\d+ (SIG\w+) \S+ +(\S+)", l)
        if m and os.path.basename(m[3]) in programs: yield m[1], f"{os.path.basename(m[3])} {m[2]}"
    for l in read(CACHE + "/qs-exit.log", 20000).splitlines()[-15:]:
        m = re.match(r"([\d-]+)_([\d:]+) pid=\d+ exit=(\d+)( \([\w :]+\))?$", l)
        if m: yield f"{m[1]} {m[2]}", f"the shell ended, exit {m[3]}{m[4] or ''}"
    for f in ("qs-watchdog.log", "qs-keeper.log"):
        for l in read(f"{CACHE}/{f}", 60000).splitlines():
            m = re.match(r"([\d-]+ [\d:]+) (ACTION relaunched|ACTION re-locked|ACTION SIG\w+|ACTION hyprctl|NOT restarting|no answer for \d+s|the shell ended)", l)
            if m: yield m[1], f"{f}: {m[2]}"

def errors():
    """level, category, place in the code; of the errors of JavaScript also the text, with names of the code only"""
    seen = collections.OrderedDict()
    for l in (read(CACHE + "/qs-nexus.log.1", 1 << 20) + read(CACHE + "/qs-nexus.log", 5 << 20)).splitlines():
        m = re.match(r"([\d-]+ [\d:]+)\s+(?:\x1b\[[\d;]*m|\s)*(WARN|ERROR|CRITICAL|FATAL)(?:\x1b\[[\d;]*m)*(?: ([a-z][\w.]*))?(?:\x1b\[[\d;]*m)*:(.*)", l)
        if not m: continue
        at = re.search(r"@?((?:[\w-]+/)*[\w-]+\.(?:qml|js))(\[\d+:-?\d+\]|:\d+)", m[4])
        js = re.search(r"\b(TypeError|ReferenceError|RangeError): ((?:Cannot (?:read|call|assign)|Property|Value is|Type error|Object|\w+ is not)[^:/\\@]{0,90})", m[4]) if at else None
        text = re.sub(r"'(?![A-Za-z_]\w{0,40}')[^']*'", "'...'", re.sub(r"\(0x\w+\)|\"[^\"]*\"", "", f": {js[1]}: {js[2]}")) if js else ""
        k = f"{m[2]} {m[3] or 'general'}" + (f" {at[1]}{at[2]}" if at else "") + text
        n = seen.pop(k, (0, ""))[0]; seen[k] = (n + 1, m[1])
    for k, (n, when) in sorted(list(seen.items())[-300:], key=lambda x: -x[1][0])[:50]: yield f"{n} times, last {when}", k

def cleaned(t):
    """The parts above hold no personal text; this is a second look at names that may be in a path or a device."""
    known = [(HOME, "~"), (platform.node(), "HOST"), (os.path.basename(HOME), "USER"), (os.environ.get("USER", ""), "USER")]
    try: import pwd; p = pwd.getpwuid(os.getuid()); known += [(p.pw_name, "USER")] + [(w, "NAME") for w in re.findall(r"\w{3,}", p.pw_gecos)]
    except KeyError: pass
    known += [(n.replace("\\:", ":"), "NETWORK") for n in run("nmcli", "-t", "-f", "NAME", "connection", "show").splitlines() if len(n) > 2]
    for word, to in known:
        if len(word) > 2: t = re.sub(r"(?<![\w-])" + re.escape(word) + r"(?![\w-])", to, t, flags=re.I)
    t = re.sub(r"[\w.+-]+@[\w-]+(\.[\w-]+)+", "MAIL", t)
    t = re.sub(r"\b(?:[0-9A-Fa-f]{2}[:_-]){5}[0-9A-Fa-f]{2}\b", "ADDRESS", t)
    t = re.sub(r"\b(?:10|127|169\.254|172\.(?:1[6-9]|2\d|3[01])|192\.168)(?:\.\d{1,3}){2,3}\b", "ADDRESS", t)
    return re.sub(r"\b(?=\w*\d)(?=\w*[A-Za-z])[\w-]{28,}\b", "SECRET", t)

def main():
    doctor = "" if sys.stdin.isatty() else sys.stdin.read()
    now = datetime.datetime.now(); out = [f"NexusOS report, {now:%Y-%m-%d %H:%M}"]
    for name, part in (("Versions", versions(sys.argv[1])), ("Computer", computer()), ("Doctor", None), ("Services", services(sys.argv[1])),
                       ("Crashes and restarts", sorted(crashes())[-40:]), ("Warnings and errors of the shell (place in the code, without the text)", errors())):
        out += ["", f"== {name}"]
        if part is None: out += doctor.strip("\n").splitlines(); continue
        n = len(out)
        try: out += [f"{a}: {b}" for a, b in part]
        except Exception as e: out.append(f"this part could not be read: {type(e).__name__}")      # the rest is still of use
        if len(out) == n: out.append("none")
    p = f"{HOME}/nexusos-report-{now:%Y%m%d-%H%M%S}.txt"
    with os.fdopen(os.open(p, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600), "w") as h: h.write(cleaned("\n".join(out)) + "\n")
    print(p)

if len(sys.argv) != 2: sys.exit(__doc__)
try: main()
except OSError as e: sys.exit(f"The report could not be written: {e.strerror}")
