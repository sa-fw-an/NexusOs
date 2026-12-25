#!/usr/bin/env python3
"""What Ubuntu needs and Arch must not have, applied to the copied tree. Anything that is right on both belongs in home/.
Each edit must match exactly once, so a change in the source stops the build instead of being missed."""
import json, os, shutil, sys

T = sys.argv[1]
def path(f): return os.path.join(T, f)
def edit(f, *pairs):
    with open(path(f), encoding="utf-8", newline="") as h: t = h.read()
    for old, new in pairs:
        if t.count(old) != 1: sys.exit(f"overlay: {f}: {t.count(old)} matches for {old[:70]!r}")
        t = t.replace(old, new)
    with open(path(f), "w", encoding="utf-8", newline="") as h: h.write(t)
def put(c, dotted, value):
    *up, last = dotted.split(".")
    for k in up: c = c.setdefault(k, {})
    c[last] = value

Q, U = ".config/quickshell/nexus/", ".config/systemd/user/"

# ---- settings (@HOME@ is filled in by the installer); Mission Center is not in Ubuntu's archive, btop is
C, c = path(".config/nexusos/config.json"), {}
if os.path.exists(C):
    with open(C, encoding="utf-8") as h: c = json.load(h)
for k, v in {
    "background.wallpaperPath": "@HOME@/Pictures/Wallpapers/nexusos.png",
    "dock.pinnedApps": ["org.gnome.Nautilus", "kitty", "btop"],
    "launcher.pinnedApps": ["org.gnome.Nautilus", "kitty", "btop"],
    "apps.taskManager": "kitty -1 btop",
    "apps.update": "kitty -1 --hold=yes fish -i -c '~/.local/bin/nexus-pkg upgrade --gui'",
}.items(): put(c, k, v)
with open(C, "w", encoding="utf-8") as h: json.dump(c, h, indent=4, ensure_ascii=False); h.write("\n")

# ---- Recovery: the page explains how to go back on the Arch version's btrfs layout and start menu
shutil.rmtree(path(Q + "modules/settings/recovery"))
with open(path(Q + "modules/settings/SettingsPages.qml"), encoding="utf-8", newline="") as h: t = h.read()
a = t.index('        { name: "Recovery",'); b = t.index("},\n", a) + 3
with open(path(Q + "modules/settings/SettingsPages.qml"), "w", encoding="utf-8", newline="") as h: h.write(t[:a] + t[b:])
I = path(Q + "modules/settings/settings_search_index.json")
with open(I, encoding="utf-8") as h: rows = json.load(h)
with open(I, "w", encoding="utf-8") as h: json.dump([r for r in rows if r["page"] != "Recovery"], h, indent=1, ensure_ascii=False); h.write("\n")

# ---- other places and names than on Arch
edit(Q + "services/Updates.qml", ('"/var/log/pacman.log"', '"/var/log/dpkg.log"'))
edit(".config/kitty/nexus.conf", ("\nshell zsh\n", "\n# shell zsh   (the login shell is used; set another one here)\n"))
# snapd offers to install a theme for snaps when the name of the GTK 3 theme, or a part of it, is one in its store ("adw-gtk3-dark"
# is: gtk-theme-adw-gtk3). The installer links the same theme as NexusOS and NexusOS-dark, which nobody has published there.
edit(Q + "scripts/colors/switchwall.sh", ("gtk-theme 'adw-gtk3-dark'", "gtk-theme 'NexusOS-dark'"), ("gtk-theme 'adw-gtk3'", "gtk-theme 'NexusOS'"))
edit(Q + "modules/settings/AccessibilityConfig.qml", ('(dark ? "adw-gtk3-dark" : "adw-gtk3")', '(dark ? "NexusOS-dark" : "NexusOS")'))
edit(".config/qt6ct/qt6ct.conf", ("style=Darkly", "style=Breeze"))
edit(".local/share/applications/localsend.desktop",     # installed in the home folder, hidden when it is not
     ("Exec=localsend %U\n", "Exec=@HOME@/.local/bin/localsend %U\nTryExec=@HOME@/.local/bin/localsend\n"))
for f in ("config.jsonc", "config-light.jsonc"): edit(".config/fastfetch/" + f, ("\U000f08c7", "\U000f033d"))    # Arch sign -> Tux

edit(Q + "modules/common/widgets/PowerMenu.qml", ("property bool sleepDisabled: true ", "property bool sleepDisabled: false "))    # the lock screen's Sleep button

# ---- services
# Hyprland 0.56 (Ubuntu 26.10) does not start graphical-session.target; custom/env.lua starts this one there
with open(path(U + "nexus-session.target"), "w") as h: h.write('''[Unit]
Description=NexusOS session (only used when Hyprland does not start graphical-session.target itself)
BindsTo=graphical-session.target
Wants=graphical-session-pre.target
After=graphical-session-pre.target
PropagatesStopTo=graphical-session.target
''')
# enabled by links in the tree, so no running user manager is needed while installing
for target, unit in (("default.target", "nexus-qs-watchdog.service"), ("graphical-session.target", "nexus-qs-keeper.service"),
                     ("graphical-session.target", "nexus-drive-automount.service"), ("graphical-session.target", "nexus-reminders-restore.service"), ("timers.target", "nexus-qs-logclean.timer")):
    os.makedirs(path(U + target + ".wants"), exist_ok=True)
    link = path(U + target + ".wants/" + unit)
    if not os.path.lexists(link): os.symlink("../" + unit, link)
