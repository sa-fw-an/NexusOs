#!/usr/bin/env python3
"""The user's own setups (services/Setups.qml): ~/.config/nexusos/setups/<id>/ with setup.json, preview.webp and, when it
came with an imported setup, wallpaper.<ext>. A setup is data only; everything is checked on the way in and out.

  looks.py list                                 all of them, as JSON
  looks.py save JSON [ID]                       a new one, or new content for ID; prints the id
  looks.py rename ID NAME
  looks.py picture ID FILE                      FILE becomes its picture
  looks.py shot ID SCREEN [WALLPAPER]           a picture of the desktop, or of the wallpaper when that is not possible
  looks.py delete ID [--after SECONDS]
  looks.py export ID FOLDER [--plain WALLPAPER] [--wallpaper]     one file in FOLDER; prints its path
  looks.py import FILE --types a,b,c            prints the new id

An exported setup is a zip file with setup.json, preview.webp and perhaps wallpaper.<ext>. Nothing is ever unpacked by name:
the three known files are read into memory, up to a limit each, and written under names chosen here.
On failure the exit code is 1 and one word on the error output says why (Setups.qml has the sentences).
"""
import argparse
import glob
import io
import json
import math
import os
import re
import shutil
import stat
import struct
import subprocess
import sys
import tempfile
import time
import unicodedata
import zipfile
import zlib

HOME = os.path.expanduser("~/.config/nexusos/setups")
SHELL = os.path.realpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../.."))
SUFFIX = ".nexus-setup"
ID = re.compile(r"my-[a-z0-9]+(-[a-z0-9]+)*")
WORD = re.compile(r"[A-Za-z][A-Za-z0-9]{0,40}")
HASH = re.compile(r"[0-9a-f]{64}")
SCREEN = re.compile(r"[1-9][0-9]{2,4}x[1-9][0-9]{2,4}")
MB = 1 << 20
MOST = {"setup.json": MB // 4, "preview.webp": 4 * MB, "wallpaper": 30 * MB, "file": 36 * MB}
PIXELS = 100_000_000

FLAG = "flag"
FONT = re.compile(r"[\w .+-]{0,60}", re.ASCII)
SKINS = ("flat", "ink", "cookie")
PLACES = ("bar", "dashboard", "dock", "desktop", "lock", "style")  # of services/setups/Mix.js
CONFIG = {  # the configKeys of services/Setups.qml: a pair is a range
    "bar.vertical": FLAG, "bar.bottom": FLAG, "bar.cornerStyle": (0, 2), "bar.floatStyleShadow": FLAG, "bar.borderless": FLAG,
    "bar.showBackground": FLAG, "bar.autoHide.enable": FLAG,
    "dock.enable": FLAG, "dock.pinnedOnStartup": FLAG, "dock.hoverToReveal": FLAG, "dock.height": (30, 160),
    "appearance.fakeScreenRounding": (0, 2),
    "background.widgets.skin": list(SKINS), "background.widgets.clock.enable": FLAG,
    "background.widgets.clock.style": ["cookie", "digital"],
    "background.widgets.clock.x": (-20000.0, 20000.0), "background.widgets.clock.y": (-20000.0, 20000.0),
}
STYLE = {  # the tokens of modules/common/Appearance.qml that can be changed on top of a style
    "shape": ["cookie", "squircle", "sharp", "pixel", "pill"],
    "radius.scale": (0.0, 3.0), "radius.max": (0, 9999), "radius.pill": FLAG, "radius.window": (0, 60),
    "surface.kind": ["tonal", "glass", "ink", "flat"], "surface.panelOpacity": (0.0, 1.0), "surface.cardOpacity": (0.0, 1.0),
    "surface.blur": FLAG, "surface.border": (0.0, 8.0), "surface.borderRole": ["hairline", "ink", "outline", "glass"],
    "surface.shadow": ["soft", "hard", "glow", "none"], "surface.shadowOffset": (0, 20), "surface.tint": ["", "primary"],
    "type.main": FONT, "type.title": FONT, "type.numbers": FONT, "type.mono": FONT, "type.heading": FONT,
    "type.titleCase": ["none", "lower", "upper"],
    "motion.profile": ["spring", "smooth", "snappy", "none"], "motion.speed": (0.25, 3.0),
    "density": ["compact", "comfy", "airy"],
    "decor.boxFrames": FLAG, "decor.titleStrips": FLAG, "decor.dottedGraphs": FLAG, "decor.scanlines": FLAG, "decor.glow": FLAG,
    "decor.boldHeadings": FLAG, "decor.filledIcons": FLAG, "decor.softShadow": FLAG, "decor.pixelCorners": FLAG,
    "widgets.skin": ["", *SKINS],
    "hypr.rounding": (0, 60), "hypr.rounding_power": (1.0, 10.0), "hypr.border_size": (0, 10), "hypr.gaps_in": (0, 60),
    "hypr.gaps_out": (0, 100), "hypr.blur_layers": FLAG, "hypr.shadow": ["soft", "hard", "glow", "none"],
}


class Refused(Exception):
    pass


# ---------------------------------------------------------------- values
def number(v):
    return isinstance(v, (int, float)) and not isinstance(v, bool) and math.isfinite(v)


def fits(v, rule):
    if rule is FLAG:
        return isinstance(v, bool)
    if isinstance(rule, list):
        return isinstance(v, str) and v in rule
    if isinstance(rule, tuple):
        return number(v) and rule[0] <= v <= rule[1] and (isinstance(rule[0], float) or v == int(v))
    return isinstance(v, str) and rule.fullmatch(v) is not None


def pick(given, rules, strict):
    if not isinstance(given, dict):
        if strict:
            raise Refused("values")
        return {}
    good = {k: v for k, v in given.items() if k in rules and fits(v, rules[k])}
    if strict and len(good) != len(given):
        raise Refused("values")
    return good


def clean_name(name, strict=False):
    if not isinstance(name, str):
        raise Refused("name")
    # no line breaks, no invisible or direction characters, nothing a text field could take for markup
    plain = "".join(c for c in name if c not in "<>&" and unicodedata.category(c)[0] != "C" and unicodedata.category(c) not in ("Zl", "Zp"))
    if strict and plain != name:
        raise Refused("values")
    plain = " ".join(plain.split())[:40].strip()
    if not plain:
        raise Refused("name")
    return plain


def place(v):
    return number(v) and abs(v) <= 20000


def clean_widget(w, types):
    if not isinstance(w, dict) or not isinstance(w.get("type"), str) or not WORD.fullmatch(w["type"]) or types is not None and w["type"] not in types:
        return None
    if not place(w.get("x")) or not place(w.get("y")):
        return None
    out = {"type": w["type"], "x": round(w["x"]), "y": round(w["y"])}
    for key, rule in (("size", ["s", "m", "l"]), ("skin", ["", *SKINS]), ("refW", (320, 16384)), ("refH", (200, 16384))):
        if key in w:
            if not fits(w[key], rule):
                return None
            out[key] = w[key]
    at = w.get("at")
    if at is not None:
        if not isinstance(at, dict) or len(at) > 24:
            return None
        out["at"] = {}
        for size, p in at.items():
            if not SCREEN.fullmatch(size) or not isinstance(p, dict) or set(p) != {"x", "y"} or not place(p["x"]) or not place(p["y"]):
                return None
            out["at"][size] = {"x": round(p["x"]), "y": round(p["y"])}
    return out


def clean_widgets(given, types, strict):
    if not isinstance(given, list) or len(given) > 100:
        if strict:
            raise Refused("values")
        return []
    allowed = {"type", "x", "y", "size", "skin", "refW", "refH", "at"}
    out = [clean_widget(w, types) for w in given]
    if strict and (None in out or any(set(w) - allowed for w in given)):
        raise Refused("widgets" if any(isinstance(w, dict) and isinstance(w.get("type"), str) and w["type"] not in types for w in given) else "values")
    return [w for w in out if w]


def builtin():
    found = {}
    for f in glob.glob(glob.escape(SHELL) + "/setups/*/setup.json"):
        try:
            with open(f, encoding="utf-8") as s:
                found[os.path.basename(os.path.dirname(f))] = json.load(s)
        except (OSError, ValueError):
            continue
    return found


def clean_mix(mix, strict):
    """The setup each place of the desktop comes from, or None."""
    if mix is None:
        return None
    known = {"nexusos", *builtin()}
    if not isinstance(mix, dict) or strict and set(mix) != set(PLACES):
        if strict:
            raise Refused("values")
        return None
    if strict and not all(isinstance(v, str) and v in known for v in mix.values()):
        raise Refused("base")
    return {p: mix[p] if isinstance(mix.get(p), str) and mix[p] in known else "nexusos" for p in PLACES}


def styles():
    return {os.path.basename(f)[:-5] for f in glob.glob(glob.escape(SHELL) + "/scripts/colors/styles/*.json")}


def clean(d, strict=False, types=None):
    """What a setup may hold. Not strict: what does not fit is left out."""
    if not isinstance(d, dict):
        raise Refused("values")
    base, style = d.get("base", "nexusos"), d.get("style", "nexusos")
    if strict:
        if set(d) - {"format", "name", "base", "mix", "style", "styleOverrides", "config", "widgets", "wallpaper"}:
            raise Refused("values")
        if not isinstance(base, str) or not isinstance(style, str):
            raise Refused("values")
        if base != "nexusos" and base not in builtin():
            raise Refused("base")
        if style not in styles():
            raise Refused("values")
    else:
        base = base if isinstance(base, str) and re.fullmatch(r"[a-z0-9-]{1,60}", base) else "nexusos"
        style = style if isinstance(style, str) and style in styles() else "nexusos"
    mix = clean_mix(d.get("mix"), strict)
    return {
        "name": clean_name(d.get("name"), strict), "base": base, **({"mix": mix} if mix else {}), "style": style,
        "styleOverrides": pick(d.get("styleOverrides", {}), STYLE, strict),
        "config": pick(d.get("config", {}), CONFIG, strict),
        "widgets": clean_widgets(d.get("widgets", []), types, strict),
    }


def clean_wallpaper(w):
    """On this computer: { path } (alone = a file next to setup.json) or { file, sha256 }, a picture of the online collection."""
    if not isinstance(w, dict):
        return None
    if isinstance(w.get("path"), str) and w["path"] and "\0" not in w["path"]:
        p = w["path"]
        return {"path": p} if os.path.isabs(p) or p == os.path.basename(p) and p not in (".", "..") else None
    return from_collection(w)


def from_collection(w):
    """Only the pictures the setups of the shell name themselves can be downloaded."""
    if not isinstance(w.get("file"), str) or not isinstance(w.get("sha256"), str) or not HASH.fullmatch(w["sha256"]):
        return None
    for s in builtin().values():
        known = s.get("wallpaper") or {}
        if known.get("sha256") == w["sha256"] and os.path.basename(known.get("file", "")) == os.path.basename(w["file"]):
            return {"file": known["file"], "sha256": known["sha256"]}
    return None


# ---------------------------------------------------------------- pictures
def sniff(b):
    """(type, width, height) from the first bytes of a PNG, JPEG or WebP picture, else None."""
    try:
        if b[:8] == b"\x89PNG\r\n\x1a\n" and b[12:16] == b"IHDR":
            return ("png", *struct.unpack(">II", b[16:24]))
        if b[:4] == b"RIFF" and b[8:12] == b"WEBP":
            kind = b[12:16]
            if kind == b"VP8X":
                return "webp", 1 + int.from_bytes(b[24:27], "little"), 1 + int.from_bytes(b[27:30], "little")
            if kind == b"VP8L" and b[20] == 0x2F:
                n = int.from_bytes(b[21:25], "little")
                return "webp", 1 + (n & 0x3FFF), 1 + (n >> 14 & 0x3FFF)
            if kind == b"VP8 " and b[23:26] == b"\x9d\x01\x2a":
                w, h = struct.unpack("<HH", b[26:30])
                return "webp", w & 0x3FFF, h & 0x3FFF
            return None
        if b[:3] == b"\xff\xd8\xff":
            i = 2
            while b[i] == 0xFF:
                mark = b[i + 1]
                if mark == 0xFF:
                    i += 1
                elif 0xC0 <= mark <= 0xCF and mark not in (0xC4, 0xC8, 0xCC):
                    h, w = struct.unpack(">HH", b[i + 5:i + 9])
                    return "jpeg", w, h
                else:
                    i += 2 + max(2, int.from_bytes(b[i + 2:i + 4], "big"))
    except (IndexError, struct.error):
        pass
    return None


def convert(data, kind, *args):
    """The picture in `data` through ImageMagick, by standard input: a file name there can be read as a command."""
    try:
        r = subprocess.run(["magick", "-limit", "memory", "512MiB", "-limit", "map", "1GiB", "-limit", "disk", "1GiB", "-limit", "time", "30",
                            f"{kind}:-[0]" if kind else "-[0]", *args], input=data, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, timeout=40)
    except (OSError, subprocess.TimeoutExpired):
        raise Refused("picture")
    if r.returncode != 0 or not r.stdout:
        raise Refused("picture")
    return r.stdout


def preview(data, kind=""):
    return convert(data, kind, "-auto-orient", "-resize", "960x540^", "-gravity", "center", "-extent", "960x540", "-strip", "-quality", "84", "webp:-")


def checked_picture(data, error):
    seen = sniff(data)
    if not seen or not (0 < seen[1] <= 16384 and 0 < seen[2] <= 16384) or seen[1] * seen[2] > PIXELS:
        raise Refused(error)
    return seen[0]


def read_file(path, most, error):
    """A regular file of at most `most` bytes. Not blocking: the name could be a pipe."""
    try:
        fd = os.open(path, os.O_RDONLY | os.O_NONBLOCK | os.O_CLOEXEC)
    except (OSError, ValueError):
        raise Refused("missing")
    if not stat.S_ISREG(os.fstat(fd).st_mode):
        os.close(fd)
        raise Refused(error)
    with os.fdopen(fd, "rb") as f:
        data = f.read(most + 1)
    if len(data) > most:
        raise Refused("big")
    return data


# ---------------------------------------------------------------- the folder
def folder(ident):
    if not ID.fullmatch(ident) or not os.path.isdir(os.path.join(HOME, ident)):
        raise Refused("gone")
    return os.path.join(HOME, ident)


def write(path, data):
    fd, tmp = tempfile.mkstemp(prefix=".part-", dir=os.path.dirname(path))
    try:
        with os.fdopen(fd, "wb") as f:
            f.write(data)
            f.flush()
            os.fsync(f.fileno())
        os.chmod(tmp, 0o644)
        os.replace(tmp, path)
    except BaseException:
        os.unlink(tmp)
        raise


def as_json(d):
    return (json.dumps(d, ensure_ascii=False, indent=2) + "\n").encode()


def load(ident):
    try:
        with open(os.path.join(folder(ident), "setup.json"), encoding="utf-8") as f:
            d = json.load(f)
    except (OSError, ValueError, RecursionError):
        raise Refused("broken")
    out = clean(d)
    wall = clean_wallpaper(d.get("wallpaper"))
    return {**out, **({"wallpaper": wall} if wall else {})}


def everything():
    out = []
    for ident in sorted(os.listdir(HOME)) if os.path.isdir(HOME) else []:
        try:
            s = load(ident)
        except Refused:
            continue
        try:
            stamp = os.stat(os.path.join(HOME, ident, "preview.webp")).st_mtime_ns // 1_000_000
        except OSError:
            stamp = 0
        out.append({"id": ident, **s, "stamp": stamp})
    return sorted(out, key=lambda s: s["name"].casefold())


def free_name(name, but=""):
    taken = {s["name"].casefold() for s in everything() if s["id"] != but}
    n, out = 1, name
    while out.casefold() in taken:
        n += 1
        out = f"{name[:40 - len(str(n)) - 1].strip()} {n}"
    return out


def create(d, files):
    """A new folder: complete before it gets its name."""
    os.makedirs(HOME, exist_ok=True)
    slug = re.sub(r"[^a-z0-9]+", "-", unicodedata.normalize("NFKD", d["name"]).encode("ascii", "ignore").decode().lower()).strip("-")[:40].strip("-")
    tmp = tempfile.mkdtemp(prefix=".new-", dir=HOME)
    try:
        os.chmod(tmp, 0o755)
        for name, data in {"setup.json": as_json(d), **files}.items():
            write(os.path.join(tmp, name), data)
        n = 1
        while True:
            ident = f"my-{slug or 'setup'}" + (f"-{n}" if n > 1 else "")
            if not os.path.lexists(os.path.join(HOME, ident)):
                os.rename(tmp, os.path.join(HOME, ident))
                return ident
            n += 1
    except BaseException:
        shutil.rmtree(tmp, ignore_errors=True)
        raise


# ---------------------------------------------------------------- commands
def save(text, ident):
    try:
        d = json.loads(text)
    except (ValueError, RecursionError):
        raise Refused("values")
    out, files = clean(d), {}
    if ident:
        home = folder(ident)
    out["name"] = free_name(out["name"], ident)
    wall = clean_wallpaper(d.get("wallpaper"))
    if wall and "path" in wall and os.path.isabs(wall["path"]):
        where = os.path.dirname(os.path.realpath(wall["path"]))
        if ident and where == os.path.realpath(home):
            wall = {"path": os.path.basename(wall["path"])}
        elif os.path.dirname(where) == os.path.realpath(HOME):  # it lives with another own setup, which can be deleted
            data = read_file(wall["path"], MOST["wallpaper"], "wallpaper")
            name = "wallpaper" + os.path.splitext(wall["path"])[1]
            files[name], wall = data, {"path": name}
    if wall:
        out["wallpaper"] = wall
    if not ident:
        return create(out, files)
    for name, data in files.items():
        write(os.path.join(home, name), data)
    write(os.path.join(home, "setup.json"), as_json(out))
    return ident


def rename(ident, name):
    d = load(ident)
    d["name"] = free_name(clean_name(name), ident)
    write(os.path.join(folder(ident), "setup.json"), as_json(d))


def picture(ident, path):
    write(os.path.join(folder(ident), "preview.webp"), preview(read_file(path, 80 * MB, "picture")))


def hypr(what):
    r = subprocess.run(["hyprctl", "-j", what], capture_output=True, timeout=3, check=True)
    return json.loads(r.stdout)


def go(workspace):
    subprocess.run(["hyprctl", "dispatch", f"hl.dsp.focus({{ workspace = {workspace}, on_current_monitor = true }})"],
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=3)


def desktop(screen):
    """The desktop without windows: seen from an empty workspace, then back. None when something would still be on top."""
    try:
        mon = next(m for m in hypr("monitors") if m["name"] == screen)
        windows = [c for c in hypr("clients") if c["monitor"] == mon["id"] and c.get("mapped", True) and not c.get("hidden")]
        if mon["specialWorkspace"]["name"] or not mon["focused"] or any(c.get("pinned") for c in windows):
            return None
        at = mon["activeWorkspace"]
        away = any(c["workspace"]["id"] == at["id"] for c in windows)
        try:
            if away:
                go('"emptym"')
            time.sleep(1.1 if away else 0.5)
            now = next(m for m in hypr("monitors") if m["name"] == screen)["activeWorkspace"]["id"]
            if away and any(c["workspace"]["id"] == now for c in hypr("clients")):
                return None
            return subprocess.run(["grim", "-o", screen, "-t", "ppm", "-"], stdout=subprocess.PIPE, timeout=6, check=True).stdout
        finally:
            if away:
                go(at["id"] if at["id"] > 0 else json.dumps("name:" + at["name"]))
    except (OSError, subprocess.SubprocessError, ValueError, KeyError, StopIteration):
        return None


def shot(ident, screen, wallpaper):
    home = folder(ident)
    data = desktop(screen)
    data = preview(data, "ppm") if data else preview(read_file(wallpaper, 80 * MB, "picture"))
    write(os.path.join(home, "preview.webp"), data)


def delete(ident, after):
    home = folder(ident)
    time.sleep(after)
    if os.path.islink(home):
        os.unlink(home)
    else:
        shutil.rmtree(home)


def export(ident, to, plain, with_wallpaper):
    d, home = load(ident), folder(ident)
    wall = d.pop("wallpaper", None)
    files = {}
    picture_file = plain or os.path.join(home, "preview.webp")
    if os.path.exists(picture_file):
        data = read_file(picture_file, 80 * MB, "picture")
        files["preview.webp"] = preview(data) if plain else data
    if wall and "file" in wall:
        d["wallpaper"] = {"file": os.path.basename(wall["file"]), "sha256": wall["sha256"]}
    elif wall and with_wallpaper:
        data = read_file(os.path.join(home, wall["path"]), MOST["wallpaper"], "wallpaper")
        kind = checked_picture(data, "wallpaper")
        if any(mark in data for mark in (b"Exif\0\0", b"eXIf", b"EXIF", b"http://ns.adobe.com/xap")):  # a photo can say where it was taken
            data = convert(data, kind, "-auto-orient", "-strip", "-quality", "95", f"{kind}:-")
        name = f"wallpaper.{'jpg' if kind == 'jpeg' else kind}"
        files[name], d["wallpaper"] = data, {"file": name}
    out = io.BytesIO()
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
        for name, data in {"setup.json": as_json({"format": 2 if "mix" in d else 1, **d}), **files}.items():
            info = zipfile.ZipInfo(name)  # without the time and the user's file modes
            info.compress_type = zipfile.ZIP_DEFLATED
            info.external_attr = (stat.S_IFREG | 0o644) << 16
            z.writestr(info, data)
    stem = re.sub(r"[/\\:*?\"|]+", "-", d["name"]).strip(". -") or "Setup"
    n = 1
    while True:
        path = os.path.join(to, stem + (f" ({n})" if n > 1 else "") + SUFFIX)
        try:
            f = open(path, "xb")
        except FileExistsError:
            n += 1
            continue
        try:
            with f:
                f.write(out.getvalue())
            return path
        except BaseException:  # a full disk: no half file stays
            os.unlink(path)
            raise


def unpack(data):
    """The known files of an exported setup, in memory."""
    # the list of contents is judged before zipfile reads it: a small file can name a million others
    end = data[-22:]
    if len(end) < 22 or end[:4] != b"PK\5\6" or data[-42:-38] == b"PK\6\7":
        raise Refused("kind")
    here, total, size = struct.unpack("<HHI", end[8:16])
    if here != total or not 0 < total <= 3 or size > 4096:
        raise Refused("kind")
    out = {}
    try:
        with zipfile.ZipFile(io.BytesIO(data)) as z:
            for info in z.infolist():
                name = info.orig_filename
                most = MOST["wallpaper"] if name in ("wallpaper.png", "wallpaper.jpg", "wallpaper.webp") else MOST.get(name) if name != "file" else None
                mode = stat.S_IFMT(info.external_attr >> 16)
                if most is None or name in out or mode not in (0, stat.S_IFREG) or info.is_dir():
                    raise Refused("unsafe")
                if info.flag_bits & 1 or info.compress_type not in (zipfile.ZIP_STORED, zipfile.ZIP_DEFLATED):
                    raise Refused("kind")
                if info.file_size > most:
                    raise Refused("big")
                with z.open(info) as f:
                    out[name] = f.read(most + 1)
                if len(out[name]) > most:
                    raise Refused("big")
    except (zipfile.BadZipFile, zlib.error, EOFError, NotImplementedError, RuntimeError, ValueError, struct.error, OSError):
        raise Refused("broken")
    if "setup.json" not in out or sum(n.startswith("wallpaper") for n in out) > 1:
        raise Refused("kind")
    return out


def no_constant(_):
    raise ValueError


def bring(path, types):
    files = unpack(read_file(path, MOST["file"], "kind"))
    try:
        d = json.loads(files.pop("setup.json").decode("utf-8"), parse_constant=no_constant)
    except (ValueError, RecursionError):
        raise Refused("broken")
    if not isinstance(d, dict) or isinstance(d.get("format"), bool) or not isinstance(d.get("format"), int):
        raise Refused("kind")
    if d["format"] not in (1, 2):  # 2 has a mix, which 1.0.5 and older do not know
        raise Refused("newer")
    out, keep = clean(d, True, types), {}
    packed = next((n for n in files if n.startswith("wallpaper")), None)
    wall = d.get("wallpaper")
    if packed:
        if wall != {"file": packed}:
            raise Refused("values")
        data = files[packed]
        kind = checked_picture(data, "wallpaper")
        if packed != f"wallpaper.{'jpg' if kind == 'jpeg' else kind}":
            raise Refused("wallpaper")
        try:
            convert(data, kind, "-resize", "8x8!", "ppm:-")
        except Refused:
            raise Refused("wallpaper")
        keep[packed], out["wallpaper"] = data, {"path": packed}
    elif wall is not None:
        if not isinstance(wall, dict) or set(wall) != {"file", "sha256"} or not isinstance(wall["file"], str) or re.search(r"[/\\\0]", wall["file"]):
            raise Refused("values")
        known = from_collection(wall)
        if not known:
            raise Refused("values")
        out["wallpaper"] = known
    if "preview.webp" in files:
        keep["preview.webp"] = preview(files["preview.webp"], checked_picture(files["preview.webp"], "picture"))
    out["name"] = free_name(out["name"])
    return create(out, keep)


def main():
    ap = argparse.ArgumentParser()
    sub = ap.add_subparsers(dest="do", required=True)
    sub.add_parser("list")
    p = sub.add_parser("save"); p.add_argument("json"); p.add_argument("id", nargs="?", default="")
    p = sub.add_parser("rename"); p.add_argument("id"); p.add_argument("name")
    p = sub.add_parser("picture"); p.add_argument("id"); p.add_argument("file")
    p = sub.add_parser("shot"); p.add_argument("id"); p.add_argument("screen"); p.add_argument("wallpaper", nargs="?", default="")
    p = sub.add_parser("delete"); p.add_argument("id"); p.add_argument("--after", type=float, default=0)
    p = sub.add_parser("export"); p.add_argument("id"); p.add_argument("folder"); p.add_argument("--plain", default=""); p.add_argument("--wallpaper", action="store_true")
    p = sub.add_parser("import"); p.add_argument("file"); p.add_argument("--types", required=True)
    argv = sys.argv[1:]
    a = ap.parse_args(argv[:1] + ["--"] + argv[1:] if argv[:1] == ["rename"] else argv)  # a name may begin with "-"
    try:
        if a.do == "list":
            print(json.dumps(everything()))
        elif a.do == "save":
            print(save(a.json, a.id))
        elif a.do == "rename":
            rename(a.id, a.name)
        elif a.do == "picture":
            picture(a.id, a.file)
        elif a.do == "shot":
            shot(a.id, a.screen, a.wallpaper)
        elif a.do == "delete":
            delete(a.id, a.after)
        elif a.do == "export":
            print(export(a.id, a.folder, a.plain, a.wallpaper))
        elif a.do == "import":
            print(bring(a.file, {t for t in a.types.split(",") if t}))
    except Refused as e:
        sys.exit(str(e))
    except OSError as e:
        print("write", file=sys.stderr)
        print(e, file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()
