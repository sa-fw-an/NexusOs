#!/usr/bin/env python3
"""Recent files and places as JSON, for the Dashboard's Pins tab: files opened lately (recently-used.xbel, which GTK and
Qt apps write) and files changed lately in the home folders. Hidden files and build folders are left out."""
import collections, json, os, re, time, urllib.parse
import xml.etree.ElementTree as ET
from datetime import datetime

HOME = os.path.expanduser("~")
# name -> folder; in another language the folders have other names, xdg-user-dirs keeps them in user-dirs.dirs
FOLDERS = {n: os.path.join(HOME, n) for n in ["Desktop", "Documents", "Downloads", "Music", "Pictures", "Projects", "Public", "Videos"]}
KEYS = {"DESKTOP": "Desktop", "DOCUMENTS": "Documents", "DOWNLOAD": "Downloads", "MUSIC": "Music", "PICTURES": "Pictures",
        "PROJECTS": "Projects", "PUBLICSHARE": "Public", "VIDEOS": "Videos"}
try:
    with open(os.path.join(os.environ.get("XDG_CONFIG_HOME") or os.path.join(HOME, ".config"), "user-dirs.dirs"), errors="replace") as f:
        for key, path in re.findall(r'^\s*XDG_(\w+)_DIR="(.+)"\s*$', f.read(), re.M):
            path = re.sub(r"\\(.)", r"\1", path.replace("$HOME", HOME, 1) if path.startswith("$HOME/") else path).rstrip("/")
            if key in KEYS and path.startswith("/") and path != HOME:  # the home folder itself = this one is not used
                FOLDERS[KEYS[key]] = path
except OSError:
    pass
SKIP = {"node_modules", "target", "build", "dist", "venv", "__pycache__"}
stop = time.monotonic() + 1.0
found = {}


def note(path, at):
    try:
        path.encode()
    except UnicodeEncodeError:  # the name is not UTF-8: JSON cannot carry it
        return
    if at > found.get(path, 0):
        found[path] = at


# all folders level by level: one after the other, a big Documents folder used up the time and Downloads was never looked at
waiting = collections.deque([(HOME, 0)] + [(f, 3) for f in FOLDERS.values()])


def look(folder, depth):
    try:
        entries = list(os.scandir(folder))
    except OSError:
        return
    for e in entries:
        if e.name.startswith(".") or time.monotonic() > stop:
            continue
        try:
            if e.is_file():
                note(e.path, e.stat().st_mtime)
            elif depth > 0 and e.is_dir(follow_symlinks=False) and e.name not in SKIP:
                waiting.append((e.path, depth - 1))
        except OSError:
            pass


while waiting and time.monotonic() <= stop:
    look(*waiting.popleft())
try:
    marks = list(ET.parse(os.path.join(HOME, ".local/share/recently-used.xbel")).getroot().iter("bookmark"))
except (OSError, ET.ParseError):
    marks = []
for b in marks:
    try:  # each for itself: a broken entry must not hide the ones after it
        url = b.get("href", "")
        path = urllib.parse.unquote(url[7:]) if url.startswith("file:///") else ""
        if path and "/." not in path and os.path.isfile(path):
            note(path, datetime.fromisoformat((b.get("visited") or b.get("modified")).replace("Z", "+00:00")).timestamp())
    except (OSError, ValueError, TypeError, AttributeError):
        pass


def short(path):  # ~ for the home folder, only at the start and only the whole name
    return "~" + path[len(HOME):] if (path + "/").startswith(HOME + "/") else path


def place(path, name):
    try:
        return {"path": path, "name": name, "count": sum(not n.startswith(".") for n in os.listdir(path))}
    except OSError:
        return None


places = [place(HOME, "Home")] + [place(p, n) for n, p in FOLDERS.items() if n != "Public"]
trash = os.path.join(HOME, ".local/share/Trash/files")
bin_ = place(trash, "Trash")
top = sorted(found.items(), key=lambda kv: -kv[1])[:40]
print(json.dumps({
    "files": [{"path": p, "name": os.path.basename(p), "dir": short(os.path.dirname(p)), "at": int(t * 1000)} for p, t in top],
    "places": [p for p in places if p] + ([dict(bin_, path="trash:///")] if bin_ else []),
}, ensure_ascii=False))
