#!/usr/bin/env python3
"""nexus-style.py <style-id> [--force] : render the APP layer of a NexusOS style (called by apply-style.sh).

Structure copied from Omarchy (basecamp/omarchy: themes/<name>/ packages + bin/omarchy-theme-set-templates +
bin/omarchy-theme-set-glass marker blocks): one package folder per style, ~/.config/nexusos/theme/styles/<id>/
(style.json + optional gtk.css), rendered into the app files below. Colours never live here (palette layer:
apply-palette.sh / switchwall.sh); a style only changes geometry, fonts, blur, shadows and decor.

Targets (every write atomic + fsync, skipped when unchanged):
  hypr      ~/.config/hypr/custom/theme.lua            generated (default style = comment-only file)
  kitty     ~/.config/kitty/kitty.conf                 "# nexus-style begin/end" block (default = no block)
  btop      ~/.config/btop/btop.conf                   keys rounded_corners / graph_symbol / theme_background
  fastfetch ~/.config/fastfetch/config.jsonc           rendered from a base snapshot (default = base, byte-identical)
  gtk 3/4   ~/.config/gtk-{3,4}.0/nexus.css            rendered from a base snapshot (default = base, byte-identical)
  qt        ~/.local/state/nexusos/theme/app-style.json read by nexus-qt.py (fonts); removed for the default style
Prints one line per changed target ("changed <target>") so apply-style.sh only reloads what changed.
"""
import hashlib, json, os, re, sys, tempfile

HOME = os.path.expanduser("~")
CFG = os.path.join(HOME, ".config")
THEME = os.path.join(CFG, "nexusos/theme")
STATE = os.path.join(HOME, ".local/state/nexusos/theme")
BASE = os.path.join(STATE, "base")
MARK = "nexus-style:"
PIXEL_FONT = "Silkscreen"

# today's values (hyprland/general.lua + custom/animations.lua + custom/termbar.lua); the default style restores them live
DEFAULT_HYPR = {"rounding": 18, "rounding_power": 2.5, "border_size": 2, "gaps_in": 4, "gaps_out": 5,
                "blur": True, "blur_size": 8, "blur_passes": 2, "blur_xray": True, "blur_layers": False,
                "shadow": {"enabled": True, "sharp": False, "range": 16, "offset": [0, 2], "render_power": 4,
                           "color": "rgba(00000020)"},
                "bar": {"height": 48, "font": "title", "size": 17, "weight": "medium", "alpha": None, "blur": False}}


def write_if_changed(path, text):
    path = os.path.realpath(path)  # a link (dotfiles folder) stays a link
    try:
        with open(path, encoding="utf-8") as f:
            if f.read() == text:
                return False
    except FileNotFoundError:
        pass
    d = os.path.dirname(path)
    os.makedirs(d, exist_ok=True)
    fd, tmp = tempfile.mkstemp(prefix="." + os.path.basename(path) + ".", dir=d)
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            f.write(text); f.flush(); os.fsync(f.fileno())
        try:
            os.chmod(tmp, os.stat(path).st_mode & 0o7777)
        except FileNotFoundError:
            os.chmod(tmp, 0o644)
        os.replace(tmp, path)
        dfd = os.open(d, os.O_DIRECTORY); os.fsync(dfd); os.close(dfd)
    except BaseException:
        try: os.unlink(tmp)
        except FileNotFoundError: pass
        raise
    return True


def read(path, default=None):
    try:
        with open(path, encoding="utf-8") as f:
            return f.read()
    except FileNotFoundError:
        return default


def user_fonts():
    try:
        f = json.load(open(os.path.join(CFG, "nexusos/config.json"))).get("appearance", {}).get("fonts", {})
    except Exception:
        f = {}
    f = {k: re.sub(r"[\x00-\x1f\x7f]", "", str(v or "")) for k, v in f.items()}  # one line in every file
    main = f.get("main") or "Google Sans Flex"
    return {"main": main, "title": f.get("title") or main, "mono": f.get("monospace") or "JetBrainsMono Nerd Font",
            "pixel": PIXEL_FONT}


def font(token, fonts):
    """style font token -> family: "" = keep, mono / pixel / title / main = that font, anything else literal"""
    if not token:
        return ""
    return fonts.get(token, token)


# ------------------------------------------------------------------ base snapshots (Omarchy: "Leaving glassy then
# gives the file back exactly as it was"). A file without our marker IS the base: snapshot it. A file with the marker
# was rendered by us: keep the stored base. The default style writes the base back unchanged.
def base_of(target, key):
    cur = read(target)
    b = os.path.join(BASE, key)
    if cur is not None and MARK not in cur.split("\n", 1)[0]:
        write_if_changed(b, cur)
        return cur
    return read(b)


def render_from_base(target, key, sid, transform):
    base = base_of(target, key)
    if base is None:
        return False
    out = base if sid == "nexusos" else transform(base)
    return write_if_changed(target, out)


# ------------------------------------------------------------------ hypr
def lua_str(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"') + '"'


def hypr_lua(sid, st, fonts):
    if sid == "nexusos":
        return ("-- GENERATED by ~/.config/nexusos/theme/apply-style.sh: style nexusos (default).\n"
                "-- The default style adds nothing: the look comes from hyprland/general.lua, custom/animations.lua and\n"
                "-- custom/termbar.lua exactly as before. Do not edit; edit ~/.config/nexusos/theme/styles/<id>/style.json.\n"
                "NEXUS_STYLE = nil\n")
    h = json.loads(json.dumps(DEFAULT_HYPR))
    for k, v in st.get("hypr", {}).items():
        if isinstance(v, dict) and isinstance(h.get(k), dict):
            h[k].update(v)
        else:
            h[k] = v
    sh, bar = h["shadow"], h["bar"]
    ink = sh.get("color") == "ink"
    bar_font = font(bar.get("font"), fonts) or fonts["title"]
    meta = {"id": sid, "bar_alpha": bar.get("alpha"), "shadow_ink": ink}
    L = ["-- GENERATED by ~/.config/nexusos/theme/apply-style.sh: style %s. Do not edit;" % sid,
         "-- edit ~/.config/nexusos/theme/styles/%s/style.json and run apply-style.sh %s." % (sid, sid),
         "-- Required at the end of custom/rules.lua; applied live with hyprctl eval (never a reload).",
         "NEXUS_STYLE = { id = %s, bar_alpha = %s, shadow_ink = %s }" % (
             lua_str(sid), lua_str(meta["bar_alpha"]) if meta["bar_alpha"] else "nil", "true" if ink else "false"),
         "hl.config({",
         "    general = { border_size = %d, gaps_in = %d, gaps_out = %d }," % (h["border_size"], h["gaps_in"], h["gaps_out"]),
         "    decoration = {",
         "        rounding = %d, rounding_power = %s," % (h["rounding"], h["rounding_power"]),
         "        blur = { enabled = %s, size = %d, passes = %d, xray = %s }," % (
             "true" if h["blur"] else "false", h["blur_size"], h["blur_passes"], "true" if h["blur_xray"] else "false"),
         "        shadow = { enabled = %s, sharp = %s, range = %d, offset = { %d, %d }, render_power = %d%s }," % (
             "true" if sh.get("enabled", True) else "false", "true" if sh.get("sharp") else "false", sh["range"],
             sh["offset"][0], sh["offset"][1], sh["render_power"],
             "" if ink else ", color = " + lua_str(sh["color"])),
         "    },",
         "})",
         "hl.config({ plugin = { hyprbars = { bar_height = %d, bar_blur = %s, bar_text_size = %d, bar_text_weight = %s,"
         % (bar["height"], "true" if bar.get("blur") else "false", bar["size"], lua_str(bar["weight"])),
         "    bar_text_font = %s } } })" % lua_str(bar_font + ", Material Symbols Rounded"),
         "-- style layer rules: disabled again by the next style switch (HL.LayerRule:set_enabled)",
         "for _, r in ipairs(NEXUS_STYLE_RULES or {}) do r:set_enabled(false) end",
         "NEXUS_STYLE_RULES = {}"]
    if h.get("blur_windows"):
        # hyprland/rules.lua sets no_blur on EVERY window (opaque default), so Glass's translucent windows
        # (Settings, kitty at 0.72) showed the windows behind them sharp, text over text. Later rule wins.
        L += ['table.insert(NEXUS_STYLE_RULES, hl.window_rule({ name = "nexus-style-blur", match = { class = ".*" }, no_blur = false }))']
    if h.get("blur_layers"):
        L += ['table.insert(NEXUS_STYLE_RULES, hl.layer_rule({ match = { namespace = "quickshell:.*" }, blur = true }))',
              'table.insert(NEXUS_STYLE_RULES, hl.layer_rule({ match = { namespace = "quickshell:.*" }, ignore_alpha = 0.25 }))',
              'table.insert(NEXUS_STYLE_RULES, hl.layer_rule({ match = { namespace = "spotlight" }, blur = true, ignore_alpha = 0.25 }))',
              # shell layers outside quickshell:* (Dashboard and other "noanim" panels, bare "quickshell" popups)
              'table.insert(NEXUS_STYLE_RULES, hl.layer_rule({ match = { namespace = "^(noanim|quickshell)$" }, blur = true, ignore_alpha = 0.25 }))']
    L += ["-- bar colours again: NEXUS_BAR_APPLY (custom/termbar.lua) adds the style's bar alpha and ink shadow colour",
          "if NEXUS_BAR_APPLY and NEXUS_BAR then NEXUS_BAR_APPLY(NEXUS_BAR) end", ""]
    return "\n".join(L)


def hypr_reset_lua():
    """Live-only chunk that puts the running compositor back to today's values (default style)."""
    h, sh, bar = DEFAULT_HYPR, DEFAULT_HYPR["shadow"], DEFAULT_HYPR["bar"]
    return "\n".join([
        "NEXUS_STYLE = nil",
        "for _, r in ipairs(NEXUS_STYLE_RULES or {}) do r:set_enabled(false) end",
        "NEXUS_STYLE_RULES = {}",
        "hl.config({ general = { border_size = %d, gaps_in = %d, gaps_out = %d }, decoration = { rounding = %d, "
        "rounding_power = %s, blur = { enabled = true, size = %d, passes = %d, xray = true }, shadow = { enabled = true, sharp = false, "
        "range = %d, offset = { %d, %d }, render_power = %d, color = %s } } })" % (
            h["border_size"], h["gaps_in"], h["gaps_out"], h["rounding"], h["rounding_power"], h["blur_size"],
            h["blur_passes"], sh["range"], sh["offset"][0], sh["offset"][1], sh["render_power"], lua_str(sh["color"])),
        "hl.config({ plugin = { hyprbars = { bar_height = %d, bar_blur = false, bar_text_size = %d, bar_text_weight = %s, "
        "bar_text_font = ((NEXUS_FONTS and NEXUS_FONTS.title) or \"Google Sans Flex\") .. \", Material Symbols Rounded\" } } })"
        % (bar["height"], bar["size"], lua_str(bar["weight"])),
        "if NEXUS_BAR_APPLY and NEXUS_BAR then NEXUS_BAR_APPLY(NEXUS_BAR) end", ""])


# ------------------------------------------------------------------ kitty (Omarchy omarchy-theme-set-glass marker block)
K_BEGIN, K_END = "# nexus-style begin (GENERATED by ~/.config/nexusos/theme/apply-style.sh; do not edit)", "# nexus-style end"


def kitty_strip(text):
    """text without our block; gives back the exact bytes from before the block was added"""
    i = text.find(K_BEGIN)
    if i < 0:
        return text
    j = text.find(K_END, i)
    if j < 0:
        return text
    j += len(K_END)
    if text[j:j + 1] == "\n":
        j += 1
    head = text[:i]
    if text[i - 1:i] == "\n" and text[i:].startswith(K_BEGIN + " +nl"):
        head = head[:-1]  # we added that newline ourselves
    return head + text[j:]


def kitty(sid, st, fonts):
    path = os.path.join(CFG, "kitty/kitty.conf")
    cur = read(path)
    if cur is None:
        return False
    out = kitty_strip(cur)
    k = st.get("kitty", {})
    if sid != "nexusos" and k:
        lines = []
        f = font(k.get("font"), fonts)
        if f: lines.append("font_family          %s" % f)
        if "padding" in k: lines.append("window_padding_width %d" % k["padding"])
        if "cursor" in k: lines.append("cursor_shape         %s" % k["cursor"])
        if "trail" in k: lines.append("cursor_trail         %d" % k["trail"])
        if "opacity" in k: lines.append("background_opacity   %s" % k["opacity"])
        begin = K_BEGIN if (out == "" or out.endswith("\n")) else "\n" + K_BEGIN + " +nl"
        out = out + begin + "\n" + "\n".join(lines) + "\n" + K_END + "\n"
    return write_if_changed(path, out)


# ------------------------------------------------------------------ btop (btop rewrites btop.conf itself: set keys only)
BTOP_DEFAULTS = {"rounded_corners": True, "graph_symbol": "braille", "theme_background": True}


def btop_styled():
    """does the style that was applied last set btop's keys?"""
    was = (read(os.path.join(STATE, "style.current")) or "").strip()
    try:
        return bool(json.loads(read(os.path.join(THEME, "styles", was, "style.json"), "{}")).get("btop"))
    except ValueError:
        return False


def btop(sid, st):
    path = os.path.join(CFG, "btop/btop.conf")
    kept = os.path.join(BASE, "btop.json")  # your own values, from before a style set them
    cur = read(path)
    b = st.get("btop", {})
    if cur is None and not b:
        return False  # today: no btop.conf, btop runs on its defaults
    cur = cur or ""
    show = lambda v: ("True" if v else "False") if isinstance(v, bool) else '"%s"' % v
    want = {k: show(v) for k, v in BTOP_DEFAULTS.items()}
    if b:
        if not os.path.exists(kept) and not btop_styled():
            own = {k: re.search(r"(?m)^%s[ \t]*=[ \t]*(.*)$" % k, cur) for k in want}
            write_if_changed(kept, json.dumps({k: m[1] for k, m in own.items() if m}))
        want.update((k, show(v)) for k, v in b.items())
    elif os.path.exists(kept):
        want.update(json.loads(read(kept)))
    elif not btop_styled():
        return False
    out = cur
    for key, val in want.items():
        line = "%s = %s" % (key, val)
        if re.search(r"(?m)^%s[ \t]*=" % key, out):
            out = re.sub(r"(?m)^%s[ \t]*=.*$" % key, lambda m: line, out)
        else:
            out = out + ("" if out.endswith("\n") or not out else "\n") + line + "\n"
    changed = write_if_changed(path, out)
    if not b and os.path.exists(kept):
        os.unlink(kept)
    return changed


# ------------------------------------------------------------------ fastfetch
def fastfetch(sid, st):
    path = os.path.join(CFG, "fastfetch/config.jsonc")
    corners = st.get("fastfetch", {}).get("corners")

    def tf(base):
        t = base
        if corners == "sharp":
            t = t.translate(str.maketrans("╭╮╰╯", "┌┐└┘"))
        return "// %s %s (GENERATED from ~/.local/state/nexusos/theme/base/fastfetch.jsonc; edit that, then apply-style.sh)\n" % (MARK, sid) + t

    if not corners:
        sid_eff = "nexusos"
    else:
        sid_eff = sid
    return render_from_base(path, "fastfetch.jsonc", sid_eff, tf)


# ------------------------------------------------------------------ GTK
SHARP_GTK = """
/* sharp: libadwaita / adw-gtk3 base controls */
button, entry, spinbutton, dropdown > button, combobox button, menubutton > button, popover > contents, popover.menu > contents,
popover > arrow, .card, .boxed-list, list.boxed-list, row, list > row, tooltip, tooltip.background, toast, switch, switch > slider,
switch slider, check, radio, scale trough, scale slider, scale highlight, progressbar trough, progressbar progress,
levelbar trough, levelbar block, menu, menuitem, notebook tab, tabbar tab, searchbar entry, .navigation-sidebar > row,
textview, text.view, sheet, floating-sheet > sheet, .osd, window, window.csd, window.dialog, decoration, headerbar,
windowcontrols > button, .linked > button, .linked > entry, .nautilus-path-button, .nautilus-pathbar,
.nautilus-grid-view .nautilus-view-cell, .floating-bar, .rubberband, selection { border-radius: 0; }
"""


def gtk_scaled_base(scale, cap, pill):
    r = lambda px: min(cap, round(px * scale))
    s = "\n/* scaled libadwaita / adw-gtk3 base radii (x%s) */\n" % scale
    s += "button, entry, spinbutton, dropdown > button, combobox button, menubutton > button, .linked > button { border-radius: %dpx; }\n" % (
        9999 if pill else r(6))
    s += "popover > contents, popover.menu > contents, .card, tooltip.background { border-radius: %dpx; }\n" % r(12)
    s += "window.csd, window.dialog, decoration, sheet { border-radius: %dpx; }\n" % r(15)
    # a maximized window reaches into the corners of the screen; the line above would win against the toolkit's own rule
    s += "window.csd.maximized, window.csd.fullscreen, .maximized decoration, .fullscreen decoration { border-radius: 0; }\n"
    return s


def gtk(sid, st, fonts, v):
    path = os.path.join(CFG, "gtk-%d.0/nexus.css" % v)
    fonts = {k: n.replace("\\", "\\\\").replace('"', '\\"') for k, n in fonts.items()}  # inside a CSS "string"
    g = st.get("gtk", {})
    if not g:
        sid = "nexusos"
    scale = g.get("radius_scale", 1.0)
    cap = g.get("radius_max", 9999)
    pill = g.get("pill_buttons", False)

    def scale_decl(m):
        prop, vals = m.group(1), m.group(2)
        def one(n):
            px = int(n.group(1))
            if scale == 0:
                return "0"
            if px >= 999:
                return n.group(0)  # pill stays a pill
            return "%dpx" % min(cap, round(px * scale))
        return prop + re.sub(r"(\d+)px", one, vals)

    def tf(base):
        t = re.sub(r"((?:border(?:-[a-z]+)*-radius|-gtk-outline-radius)\s*:)([^;]*)", scale_decl, base)
        t += "\n/* ===== nexus-style %s (GENERATED by apply-style.sh) ===== */\n" % sid
        t += SHARP_GTK if scale == 0 else (gtk_scaled_base(scale, cap, pill) if scale != 1.0 else "")
        if g.get("font"):
            t += '\nwindow, label, entry, text, button { font-family: "%s"; }\n' % font(g["font"], fonts)
        extra = g.get("css")
        if extra:
            css = read(os.path.join(THEME, "styles", sid, extra), "")
            for k in ("mono", "pixel", "main", "title"):
                css = css.replace("{{%s}}" % k, fonts[k])
            css = css.replace("{{heading}}", font(g.get("heading_font"), fonts) or fonts["title"])
            t += "\n" + css
        return "/* %s %s (GENERATED from ~/.local/state/nexusos/theme/base/gtk-%d.0-nexus.css; edit that, then apply-style.sh) */\n" % (
            MARK, sid, v) + t

    return render_from_base(path, "gtk-%d.0-nexus.css" % v, sid, tf)


# ------------------------------------------------------------------ Qt (fonts only; nexus-qt.py reads this file)
def qt(sid, st, fonts):
    path = os.path.join(STATE, "app-style.json")
    q = st.get("qt", {})
    if sid == "nexusos" or not q:
        if os.path.exists(path):
            os.unlink(path)
            return True
        return False
    data = {"style": sid}
    if q.get("font"):
        data["qt_font"] = font(q["font"], fonts)
    return write_if_changed(path, json.dumps(data, indent=1) + "\n")


def user_overrides(sid):
    """Settings > Theme > Fine-tune writes {"style", "overrides"} to ~/.config/nexusos/theme.json (Appearance.style).
    the app side ignored them, so "Surfaces: Glass" or "Corner roundness" changed only the shell."""
    try:
        j = json.load(open(os.path.join(CFG, "nexusos/theme.json")))
    except Exception:
        return {}
    ov = j.get("overrides") or {}
    return ov if j.get("style") == sid and isinstance(ov, dict) else {}


def apply_overrides(st, ov):
    h = st.setdefault("hypr", {})
    changed = False
    glass = ov.get("surface.kind") == "glass" or ov.get("surface.blur") is True
    if glass:
        h.update({"blur": True, "blur_xray": False, "blur_layers": True, "blur_windows": True})
        h.setdefault("bar", {})["blur"] = True
        changed = True
    elif ov.get("surface.kind") in ("tonal", "ink", "flat") or ov.get("surface.blur") is False:
        h.update({"blur_layers": False, "blur_windows": False})
        h.setdefault("bar", {}).update({"alpha": None, "blur": False})  # Glass: see-through without blur is text over text
        st.get("kitty", {}).pop("opacity", None)
        changed = True
    if isinstance(ov.get("radius.scale"), (int, float)):
        cap = ov.get("radius.max") if isinstance(ov.get("radius.max"), (int, float)) else 9999
        h["rounding"] = int(max(0, min(cap, round(DEFAULT_HYPR["rounding"] * ov["radius.scale"]))))
        g = st.setdefault("gtk", {})
        g["radius_scale"] = round(float(ov["radius.scale"]), 2)
        if cap < 9999: g["radius_max"] = cap
        changed = True
    if ov.get("surface.shadow") == "none":
        h["shadow"] = {"enabled": False}
        changed = True
    return changed


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    if not args:
        sys.exit("usage: nexus-style.py <style> | --reset-lua")
    if "--reset-lua" in sys.argv:
        print(hypr_reset_lua()); return
    sid = args[0]
    pkg = os.path.join(THEME, "styles", sid, "style.json")
    try:
        st = json.load(open(pkg))
    except Exception as e:
        sys.exit("nexus-style: unknown or broken style '%s' (%s)" % (sid, e))
    fonts = user_fonts()
    # a customised NexusOS style is rendered like any other style (the default path writes the bare files)
    if apply_overrides(st, user_overrides(sid)) and sid == "nexusos":
        sid = "nexusos-custom"
    os.makedirs(BASE, exist_ok=True)
    changed = []
    if write_if_changed(os.path.join(CFG, "hypr/custom/theme.lua"), hypr_lua(sid, st, fonts)): changed.append("hypr")
    if kitty(sid, st, fonts): changed.append("kitty")
    if btop(sid, st): changed.append("btop")
    if fastfetch(sid, st): changed.append("fastfetch")
    for v in (3, 4):
        if gtk(sid, st, fonts, v): changed.append("gtk%d" % v)
    if qt(sid, st, fonts): changed.append("qt")
    for c in changed:
        print("changed", c)


if __name__ == "__main__":
    main()
