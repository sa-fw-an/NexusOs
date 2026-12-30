#!/usr/bin/env python3
"""NexusOS colours for GTK 3 programs, also the open ones.
GTK 3 reads ~/.config/gtk-3.0/gtk.css once, when a program starts, but follows a change of the theme's name at any time. So
the colours matugen makes (GEN) go into a theme of their own on top of adw-gtk3, and its name changes with them:
~/.local/share/themes/NexusOS-<dark|light>-<hash>. gtk.css then only loads the design, nexus.css, and names the colours.
With high contrast on, GTK 3 takes its own HighContrast theme whatever the name says: the colours are in gtk.css then, and
also without a session (the installer). When no theme can be made, the present one stays.
Light/dark and high contrast are read from gsettings. Used by switchwall.sh, Settings > Accessibility and the installers."""
import fcntl, glob, hashlib, os, pathlib, re, shutil, subprocess, sys, tempfile

HOME = os.path.expanduser("~")
DATA = os.environ.get("XDG_DATA_HOME") or os.path.join(HOME, ".local/share")
THEMES = os.path.join(DATA, "themes")
GEN = os.path.join(HOME, ".local/state/quickshell/user/generated/gtk-3.0.css")
TEMPLATE = os.path.join(HOME, ".config/matugen/templates/gtk-3.0/gtk.css")
USER = os.path.join(HOME, ".config/gtk-3.0/gtk.css")
OURS = re.compile(r"NexusOS-(dark|light)-[0-9a-f]{8}")
IFACE = "org.gnome.desktop.interface"
KEEP = 3        # themes that stay: the one in use and the last two, so that light and dark are not made again each time
# nexus.css asks for nx_* colours. They point to names that HighContrast has too, so a program that is open when high contrast
# is switched on still finds them all. The wm_* ones and the last are for window managers and used by no program: ours to fill.
NAMES = {
    "bg": "theme_bg_color", "on_bg": "theme_text_color", "surface": "theme_base_color", "on_surface": "theme_text_color",
    "border": "borders", "secondary_container": "theme_selected_bg_color", "on_secondary_container": "theme_selected_fg_color",
    "error": "error_color",
    "container": "wm_bg_b", "container_high": "wm_bg_a", "container_highest": "wm_button_hover_color_b",
    "outline_variant": "wm_borders_edge", "hover": "wm_border", "active": "wm_shadow",
    "primary": "wm_title", "on_primary": "wm_highlight", "primary_soft": "wm_button_active_color_a",
    "primary_container": "wm_button_active_color_b", "on_primary_container": "wm_button_active_color_c",
    "inverse_surface": "wm_unfocused_title", "inverse_on_surface": "wm_button_hover_color_a", "subtext": "unfocused_insensitive_color",
}
DESIGN = ('/* NexusOS: the colours are in the GTK theme (nexus-gtk3.py), the design is in nexus.css. */\n@import url("nexus.css");\n'
          + "".join("@define-color nx_%s @%s;\n" % x for x in NAMES.items())
          + "@define-color nx_on_surface_variant @theme_text_color;\n@define-color nx_shade rgba(0, 0, 0, 0.25);\n")


def get(schema, key):
    try:
        r = subprocess.run(["gsettings", "get", schema, key], capture_output=True, text=True, timeout=10)
    except (OSError, subprocess.TimeoutExpired):
        return ""
    return r.stdout.strip().strip("'")


def write(path, text):
    """Whole or not at all, also when the power goes."""
    path = os.path.realpath(path)       # a link (dotfiles folder) stays a link
    os.makedirs(os.path.dirname(path), exist_ok=True)
    fd, tmp = tempfile.mkstemp(prefix=".nx-", dir=os.path.dirname(path))
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            f.write(text)
            f.flush()
            os.fsync(f.fileno())
        os.chmod(tmp, 0o644)
        os.replace(tmp, path)
    except BaseException:
        os.unlink(tmp)
        raise


def write_user(text):
    try:
        with open(USER, encoding="utf-8", errors="replace") as f:
            if f.read() == text:
                return
    except OSError:
        pass
    write(USER, text)


def colours():
    with open(GEN, encoding="utf-8") as f:
        css = f.read()
    try:        # as many colours as the template has: a run of matugen that was stopped leaves half a file
        with open(TEMPLATE, encoding="utf-8") as f:
            want = f.read().count("@define-color")
    except OSError:
        want = 1
    if "\0" in css or "{{" in css or css.count("@define-color") < want or css.rstrip()[-1:] not in (";", "}", "/"):
        raise ValueError(GEN + " is not complete")
    return css


def base(dark):
    """What lies under the colours: gtk.css, gtk-dark.css and the GTK 4 folder, if there is one."""
    name = "adw-gtk3-dark" if dark else "adw-gtk3"
    dirs = [THEMES, os.path.join(HOME, ".themes")]
    dirs += [os.path.join(d, "themes") for d in (os.environ.get("XDG_DATA_DIRS") or "/usr/local/share:/usr/share").split(":") if d]
    for d in dirs:
        p = os.path.join(d, name)
        css, css_dark = (os.path.join(p, "gtk-3.0", n) for n in ("gtk.css", "gtk-dark.css"))
        if os.path.isfile(css):
            four = os.path.join(p, "gtk-4.0")
            uri = lambda x: pathlib.Path(x).as_uri()
            return uri(css), uri(css_dark if os.path.isfile(css_dark) else css), four if os.path.isdir(four) else None
    raise FileNotFoundError("the GTK theme %s is not installed" % name)


def build(css, dark):
    """The theme's name; its folder is there when this returns."""
    light_css, dark_css, four = base(dark)
    # nx_* is what gtk.css points here with: another prefix, or the two would point at each other
    colour_part = re.sub(r"(?m)^@import .*\n", "", css).replace("nx_", "nxt_")
    colour_part += "".join("@define-color %s @nxt_%s;\n" % (v, k) for k, v in NAMES.items() if k != "on_bg")
    key = "\n".join([light_css, dark_css, str(four), colour_part])
    name = "NexusOS-%s-%s" % ("dark" if dark else "light", hashlib.sha256(key.encode()).hexdigest()[:8])
    d = os.path.join(THEMES, name)
    if os.path.isfile(os.path.join(d, "index.theme")):
        os.utime(d)
        return name
    os.makedirs(THEMES, exist_ok=True)
    tmp = tempfile.mkdtemp(prefix=".nexus-gtk3-", dir=THEMES)
    try:
        for f, b in (("gtk.css", light_css), ("gtk-dark.css", dark_css)):
            write(os.path.join(tmp, "gtk-3.0", f), '@import url("%s");\n%s' % (b, colour_part))
        if four:
            os.symlink(four, os.path.join(tmp, "gtk-4.0"))
        write(os.path.join(tmp, "index.theme"), "[Desktop Entry]\nType=X-GNOME-Metatheme\nName=%s\nEncoding=UTF-8\n\n[X-GNOME-Metatheme]\nGtkTheme=%s\n" % (name, name))
        os.chmod(tmp, 0o755)
        if os.path.isdir(d):
            shutil.rmtree(d)        # half of one
        os.rename(tmp, d)
    except BaseException:
        shutil.rmtree(tmp, ignore_errors=True)
        raise
    return name


def tidy(name):
    for x in glob.glob(os.path.join(THEMES, ".nexus-gtk3-*")):      # left by a run that was stopped
        shutil.rmtree(x, ignore_errors=True)
    old = [x for x in glob.glob(os.path.join(THEMES, "NexusOS-*")) if OURS.fullmatch(os.path.basename(x)) and os.path.basename(x) != name]
    old.sort(key=os.path.getmtime, reverse=True)
    for x in old[KEEP - 1:]:
        shutil.rmtree(x, ignore_errors=True)


def use(name):
    if get(IFACE, "gtk-theme") == name:
        return
    subprocess.run(["gsettings", "set", IFACE, "gtk-theme", name], check=True, timeout=10)
    if get(IFACE, "gtk-theme") != name:     # gsettings is silent when the disk is full
        raise OSError("the theme's name was not saved")


def main():
    os.makedirs(THEMES, exist_ok=True)
    lock = open(os.path.join(THEMES, ".nexus-gtk3.lock"), "w")
    fcntl.flock(lock, fcntl.LOCK_EX)        # one at a time; who waited reads the newest colours and mode
    css = colours()
    scheme = get(IFACE, "color-scheme") if os.environ.get("DBUS_SESSION_BUS_ADDRESS") else ""
    if not scheme:
        write_user(css)
        return
    dark = scheme == "prefer-dark"
    if get("org.gnome.desktop.a11y.interface", "high-contrast") == "true":
        write_user(css)
        use("HighContrastInverse" if dark else "HighContrast")
        return
    name = build(css, dark)
    use(name)
    write_user(DESIGN)      # only now: until the theme is in force the colours are needed there
    tidy(name)


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, subprocess.SubprocessError) as e:
        sys.exit("nexus-gtk3: %s" % e)
