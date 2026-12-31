#!/usr/bin/env python3
"""NexusOS: align Qt colours with the GTK layer, so Qt and GTK apps use the same surfaces.
Qt apps use the qt6ct platform theme (QT_QPA_PLATFORMTHEME=qt6ct, no Plasma needed) with the Darkly style:
  - ~/.config/qt6ct/colors/NexusOS.conf : the QPalette qt6ct applies (written here)
  - ~/.config/qt6ct/qt6ct.conf          : points at that scheme (keys ensured here, other keys kept)
  - kdeglobals                          : still written, Darkly reads KColorScheme for some details
Surfaces:
  Window/Header = background (same as the Hyprland title bar and GTK header bars)
  View          = surface_container_low (GTK content panel)
  Button        = surface_container_high
  Tooltip       = inverse surface (same as GTK tooltips)
Called by apply-app-theme.sh. Settings > Theme > Qt apps off (appearance.wallpaperTheming.enableQtApps): the colours stay as
they are; icons and fonts still follow.
Running Qt apps: the qt6ct plugin watches only the folder ~/.config/qt6ct itself, not colors/ below it, and applies the
files 3 s after something in that folder changed (its own fixed delay). notify_apps() makes that change.
"""
import configparser, io, json, os, re, shutil, subprocess, tempfile

HOME = os.path.expanduser("~")
c = json.load(open(os.path.join(HOME, ".local/state/quickshell/user/generated/colors.json")))
try:
    COLOURS = json.load(open(os.path.join(HOME, ".config/nexusos/config.json")))["appearance"]["wallpaperTheming"]["enableQtApps"] is not False
except (OSError, ValueError, KeyError, TypeError):
    COLOURS = True


def rgb(h):
    h = h.lstrip("#")
    return ",".join(str(int(h[i:i + 2], 16)) for i in (0, 2, 4))


def read_ini(cp, path):
    """Fill cp from the file; returns the lines before its first [group] (KDE allows keys there, configparser does not)."""
    try:
        with open(path, encoding="utf-8", errors="surrogateescape") as f:  # a byte in an old encoding goes back as it is
            text = f.read()
    except FileNotFoundError:
        return ""
    at = re.search(r"^\[", text, re.M)
    at = at.start() if at else len(text)
    cp.read_string(text[at:])
    return text[:at] and text[:at].rstrip("\n") + "\n"


def qt6ct():
    """Write the NexusOS qt6ct colour scheme and make qt6ct.conf use it."""
    d = os.path.join(HOME, ".config/qt6ct")
    os.makedirs(os.path.join(d, "colors"), exist_ok=True)
    a = lambda k: "#ff" + c[k].lstrip("#").lower()
    # QPalette role order: WindowText Button Light Midlight Dark Mid Text BrightText ButtonText Base Window
    # Shadow Highlight HighlightedText Link LinkVisited AlternateBase NoRole ToolTipBase ToolTipText PlaceholderText
    active = [a("on_surface"), a("surface_container_high"), a("surface_container_highest"),
              a("surface_container_high"), a("surface_container_lowest"), a("surface_container"),
              a("on_surface"), a("on_surface"), a("on_surface"), a("surface_container_low"), a("background"),
              "#ff000000", a("secondary_container"), a("on_secondary_container"), a("primary"), a("tertiary"),
              a("surface_container"), a("background"), a("inverse_surface"), a("inverse_on_surface"),
              "#80" + c["on_surface_variant"].lstrip("#").lower()]
    disabled = list(active)
    for i in (0, 6, 8, 13):  # WindowText Text ButtonText HighlightedText
        disabled[i] = a("outline")
    disabled[12] = a("surface_container_highest")
    scheme = os.path.join(d, "colors/NexusOS.conf")
    ch = (COLOURS or not os.path.exists(scheme)) and write_if_changed(scheme, "[ColorScheme]\nactive_colors=%s\ndisabled_colors=%s\ninactive_colors=%s\n"
                          % (", ".join(active), ", ".join(disabled), ", ".join(active)))
    conf = os.path.join(d, "qt6ct.conf")
    cp = configparser.RawConfigParser(strict=False, allow_no_value=True, delimiters=("=",))
    cp.optionxform = str
    top = read_ini(cp, conf)
    if not cp.has_section("Appearance"):
        cp.add_section("Appearance")
    cp.set("Appearance", "color_scheme_path", scheme)
    cp.set("Appearance", "custom_palette", "true")
    # the icons of GTK / Settings, under a name per mode and tint so that running apps follow (nexus-icons.py use)
    window = c["background"].lstrip("#")
    if not COLOURS:  # they belong to the colours that stay, not to the new ones
        kept = re.search(r"^active_colors=((?:#[0-9a-fA-F]{8}, ){10})#[0-9a-fA-F]{2}([0-9a-fA-F]{6})", open(scheme, encoding="utf-8").read(), re.M)
        window = kept[2] if kept else window
    light = sum(int(window[i:i + 2], 16) for i in (0, 2, 4)) > 382
    icons = "NexusOS-light" if light else "NexusOS-dark"
    try:
        with open(os.path.join(HOME, ".local/share/icons/NexusOS/.accent")) as f:
            tinted = icons + "-" + f.read().strip()
        if os.path.isfile(os.path.join(HOME, ".local/share/icons", tinted, "index.theme")):
            icons = tinted
    except OSError:
        pass
    if not os.path.isfile(os.path.join(HOME, ".local/share/icons", icons, "index.theme")):
        icons = "NexusOS"
    cp.set("Appearance", "icon_theme", icons)
    # fonts = the Settings fonts (config.json appearance.fonts: main / monospace), like GTK and hyprbars
    try:
        f = json.load(open(os.path.join(HOME, ".config/nexusos/config.json"))).get("appearance", {}).get("fonts", {})
    except Exception:
        f = {}
    # the active style may set the UI font (Terminal: mono everywhere); written by ~/.config/nexusos/theme/apply-style.sh
    try:
        sf = json.load(open(os.path.join(HOME, ".local/state/nexusos/theme/app-style.json"))).get("qt_font")
        if sf:
            f = dict(f, main=sf)
    except Exception:
        pass
    # Settings > Accessibility > Large text: GTK apps follow this key by themselves, Qt apps get a larger font
    try:
        size = "%g" % (11 * float(subprocess.run(["gsettings", "get", "org.gnome.desktop.interface", "text-scaling-factor"],
                                                 capture_output=True, text=True).stdout))
    except (OSError, ValueError):
        size = "11"
    if not cp.has_section("Fonts"):
        cp.add_section("Fonts")
    cp.set("Fonts", "general", '"%s,%s,-1,5,500,0,0,0,0,0,0,0,0,0,0,1,Medium"' % (f.get("main") or "Google Sans Flex", size))
    cp.set("Fonts", "fixed", '"%s,%s,-1,5,400,0,0,0,0,0,0,0,0,0,0,1"' % (f.get("monospace") or "JetBrainsMono Nerd Font", size))
    buf = io.StringIO()
    cp.write(buf, space_around_delimiters=False)
    return write_if_changed(conf, top + buf.getvalue()) or ch



def write_if_changed(path, text):
    """Atomic + durable write (tmp, fsync, rename), skipped when the content is unchanged (no needless app repaint)."""
    path = os.path.realpath(path)       # a link (dotfiles folder) stays a link
    try:
        if open(path, encoding="utf-8", errors="surrogateescape").read() == text:
            return False
    except FileNotFoundError:
        pass
    d = os.path.dirname(path); os.makedirs(d, exist_ok=True)
    fd, tmp = tempfile.mkstemp(prefix="." + os.path.basename(path) + ".", dir=d)
    try:
        with os.fdopen(fd, "w", encoding="utf-8", errors="surrogateescape") as f:
            f.write(text); f.flush(); os.fsync(f.fileno())
        os.chmod(tmp, 0o644)
        os.replace(tmp, path)
    except BaseException:       # a full disk
        os.unlink(tmp)
        raise
    return True


def kdeglobals():
    """kdeglobals in ONE configparser pass (was ~30 kwriteconfig6 processes). Darkly reads KColorScheme from it."""
    path = os.path.join(HOME, ".config/kdeglobals")
    cp = configparser.RawConfigParser(interpolation=None, strict=False, allow_no_value=True, delimiters=("=",))  # "key[$d]", "eDP-1 screen: Width=9"
    cp.optionxform = str
    top = read_ini(cp, path)

    def w(group, key, hexval):
        sec = "][".join(group)
        if not cp.has_section(sec):
            cp.add_section(sec)
        cp.set(sec, key, rgb(hexval))

    bg, low, cont = c["background"], c["surface_container_low"], c["surface_container"]
    high, highest = c["surface_container_high"], c["surface_container_highest"]
    for grp in (["Colors:Window"], ["Colors:Header"], ["Colors:Header", "Inactive"], ["Colors:Complementary"]):
        w(grp, "BackgroundNormal", bg)
        w(grp, "BackgroundAlternate", low)
    w(["Colors:View"], "BackgroundNormal", low)
    w(["Colors:View"], "BackgroundAlternate", cont)
    w(["Colors:Button"], "BackgroundNormal", high)
    w(["Colors:Button"], "BackgroundAlternate", highest)
    w(["Colors:Tooltip"], "BackgroundNormal", c["inverse_surface"])
    w(["Colors:Tooltip"], "BackgroundAlternate", c["inverse_surface"])
    w(["Colors:Tooltip"], "ForegroundNormal", c["inverse_on_surface"])
    w(["Colors:Selection"], "BackgroundNormal", c["secondary_container"])
    w(["Colors:Selection"], "ForegroundNormal", c["on_secondary_container"])
    w(["Colors:Selection"], "DecorationFocus", c["primary"])
    w(["Colors:Selection"], "DecorationHover", c["primary"])
    # every other text role too (link, visited, error, ...): nothing else writes them since Plasma left, so they
    # kept the colours of an old dark palette, in light mode as well. Roles as in DankMaterialShell
    # matugen/templates/kcolorscheme.colors; link / visited as in the qt6ct palette above.
    for grp in (["Colors:Window"], ["Colors:View"], ["Colors:Button"], ["Colors:Header"], ["Colors:Header", "Inactive"],
                ["Colors:Complementary"]):
        for key, role in (("ForegroundNormal", "on_surface"), ("ForegroundInactive", "outline"),
                          ("ForegroundActive", "primary"), ("ForegroundLink", "primary"), ("ForegroundVisited", "tertiary"),
                          ("ForegroundNegative", "error"), ("ForegroundNeutral", "secondary"),
                          ("ForegroundPositive", "tertiary"), ("DecorationFocus", "primary"), ("DecorationHover", "primary")):
            w(grp, key, c[role])
    w(["Colors:Selection"], "BackgroundAlternate", c["secondary_container"])
    for key in ("Active", "Inactive", "Link", "Visited", "Neutral", "Positive"):
        w(["Colors:Selection"], "Foreground" + key, c["on_secondary_container"])
    w(["Colors:Selection"], "ForegroundNegative", c["error"])
    for key in ("Active", "Inactive", "Link", "Visited", "Neutral", "Positive"):
        w(["Colors:Tooltip"], "Foreground" + key, c["inverse_primary"] if key != "Inactive" else c["inverse_on_surface"])
    w(["Colors:Tooltip"], "ForegroundNegative", c["error_container"])  # the tooltip is the inverse surface
    for key in ("DecorationFocus", "DecorationHover"):
        w(["Colors:Tooltip"], key, c["inverse_primary"])
    w(["ColorEffects:Disabled"], "Color", c["on_surface_variant"])
    w(["ColorEffects:Inactive"], "Color", c["outline"])
    w(["WM"], "activeBackground", bg)
    w(["WM"], "inactiveBackground", bg)
    w(["WM"], "activeForeground", c["on_surface_variant"])
    w(["WM"], "inactiveForeground", c["outline"])
    w(["WM"], "activeBlend", c["on_surface"])
    w(["WM"], "inactiveBlend", c["on_surface_variant"])
    buf = io.StringIO()
    cp.write(buf, space_around_delimiters=False)
    return write_if_changed(path, top + buf.getvalue())


def notify_apps():
    """A file that comes and goes in ~/.config/qt6ct: running Qt apps read the settings and the scheme again."""
    fd, tmp = tempfile.mkstemp(prefix=".changed.", dir=os.path.join(HOME, ".config/qt6ct"))
    os.close(fd)
    os.unlink(tmp)


def notify_kconfig():
    """KConfig's own change signal: Darkly in running apps reads the menu bar and toolbar colours again."""
    subprocess.run(["gdbus", "emit", "--session", "--object-path", "/kdeglobals", "--signal",
                    "org.kde.kconfig.notify.ConfigChanged", "{'Colors:Header': [b'BackgroundNormal']}"], check=False)


changed = qt6ct()
if (COLOURS and kdeglobals()) or changed:
    notify_kconfig()
    notify_apps()
    # palette-changed broadcast for any KDE-aware Qt app still listening (harmless otherwise)
    subprocess.run(["dbus-send", "--session", "--type=signal", "/KGlobalSettings",
                    "org.kde.KGlobalSettings.notifyChange", "int32:0", "int32:0"], check=False)
print("NexusOS Qt colours (qt6ct + kdeglobals): window/header", c["background"], "view", c["surface_container_low"],
      "accent", c["primary"], "(changed)" if changed else "(unchanged)")
