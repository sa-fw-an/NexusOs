#!/usr/bin/env python3
"""neutral.py TREE HOME: make a copied NexusOS tree fit this user and Arch Linux.

Works on the temporary tree the installer builds, never on a home folder. An edit whose text is not there is skipped.
The check at the end stops the install if a path of someone else's home folder is left. @HOME@ is filled in by files.py."""
import json, os, re, shutil, sys

T, HOME = sys.argv[1:3]
def path(f): return os.path.join(T, f)
def read(f):
    with open(path(f), encoding="utf-8", newline="") as h: return h.read()
def write(f, t):
    with open(path(f), "w", encoding="utf-8", newline="") as h: h.write(t)
def sub(f, *pairs):
    if not os.path.exists(path(f)): return
    old = t = read(f)
    for pattern, new in pairs: t = re.sub(pattern, lambda _: new, t, flags=re.M)
    if t != old: write(f, t)
Q, U = ".config/quickshell/nexus/", ".config/systemd/user/"

# ---- the wallpaper that the installer always copies
C = ".config/nexusos/config.json"
c = json.loads(read(C))
c.setdefault("background", {})["wallpaperPath"] = HOME + "/Pictures/Wallpapers/nexusos.png"
write(C, json.dumps(c, indent=4, ensure_ascii=False) + "\n")

# ---- the power menu asks the system whether sleep is off; until it has answered, sleep is on
sub(Q + "modules/common/widgets/PowerMenu.qml", (r"property bool sleepDisabled: true\b.*", "property bool sleepDisabled: false"))
# ---- the Recovery page explains one btrfs layout with its own start menu
if os.path.isdir(path(Q + "modules/settings/recovery")):
    shutil.rmtree(path(Q + "modules/settings/recovery"))
    sub(Q + "modules/settings/SettingsPages.qml", (r'^        \{ name: "Recovery",(?:.*\n)+?.*\},\n', ""))
    index = Q + "modules/settings/settings_search_index.json"
    write(index, json.dumps([r for r in json.loads(read(index)) if r["page"] != "Recovery"], indent=1, ensure_ascii=False) + "\n")

# ---- programs: the login shell in kitty, a Qt style that is in the Arch repositories, LocalSend hidden until it is installed
sub(".config/kitty/nexus.conf", (r"^shell zsh$", "# shell zsh   (the login shell is used; set another one here)"))
sub(".config/qt6ct/qt6ct.conf", (r"^style=Darkly$", "style=Breeze"), (r"\n\[SettingsWindow\]\ngeometry=.*\n?", "\n"))
sub(".local/share/applications/localsend.desktop", (r"^Exec=localsend %U$", "Exec=localsend %U\nTryExec=localsend"))

# ---- ~/.local/bin first on PATH (nexus-* helpers): custom/env.lua does it where /etc/arch-release is missing
with open(path(".config/hypr/custom/env.lua"), "a", encoding="utf-8") as h: h.write('''
do
    local bin, p = os.getenv("HOME") .. "/.local/bin", os.getenv("PATH") or "/usr/local/bin:/usr/bin:/bin"
    if is_file_exists("/etc/arch-release") and not (":" .. p .. ":"):find(":" .. bin .. ":", 1, true) then hl.env("PATH", bin .. ":" .. p) end
end
''')
# ---- services: started by links in the tree, so no running user manager is needed while installing
for target, unit in (("default.target", "nexus-qs-watchdog.service"), ("graphical-session.target", "nexus-qs-keeper.service"),
                     ("graphical-session.target", "nexus-drive-automount.service"),
                     ("graphical-session.target", "nexus-reminders-restore.service"), ("timers.target", "nexus-qs-logclean.timer"),
                     ("default.target", "nexus-app-bars.path"), ("graphical-session.target", "nexus-app-bars.service")):
    os.makedirs(path(U + target + ".wants"), exist_ok=True)
    link = path(U + target + ".wants/" + unit)
    if not os.path.lexists(link): os.symlink("../" + unit, link)

# ---- check
other = re.compile(r"/home/[a-z_][a-z0-9_-]*/"); left = []
for d, dirs, files in os.walk(T):
    for f in files + [x for x in dirs if os.path.islink(os.path.join(d, x))]:
        p = os.path.join(d, f); rel = os.path.relpath(p, T)
        if os.path.islink(p): t = os.readlink(p) + "/"
        elif f.endswith(".svg") or rel == C: continue
        else:
            try:
                with open(p, encoding="utf-8", newline="") as h: t = h.read()
            except UnicodeDecodeError: continue
        if other.search(t): left.append(rel)
if left: sys.exit("neutral: a path of another home folder is left in: " + ", ".join(sorted(left)[:10]))
