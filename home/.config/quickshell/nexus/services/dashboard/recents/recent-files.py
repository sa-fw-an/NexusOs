#!/usr/bin/env python3
"""Recent files and places as JSON, for the Dashboard's Pins tab: files opened lately (recently-used.xbel, which GTK and
Qt apps write) and files changed lately in the home folders. Hidden files and build folders are left out."""
import json, os, time, urllib.parse
import xml.etree.ElementTree as ET
from datetime import datetime

HOME = os.path.expanduser("~")
FOLDERS = ["Desktop", "Documents", "Downloads", "Music", "Pictures", "Projects", "Public", "Videos"]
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


def walk(folder, depth):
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
                walk(e.path, depth - 1)
        except OSError:
            pass


walk(HOME, 0)
for f in FOLDERS:
    walk(os.path.join(HOME, f), 3)
try:
    for b in ET.parse(os.path.join(HOME, ".local/share/recently-used.xbel")).getroot().iter("bookmark"):
        url = b.get("href", "")
        path = urllib.parse.unquote(url[7:]) if url.startswith("file:///") else ""
        if path and "/." not in path and os.path.isfile(path):
            note(path, datetime.fromisoformat((b.get("visited") or b.get("modified")).replace("Z", "+00:00")).timestamp())
except (OSError, ET.ParseError, ValueError, TypeError, AttributeError):
    pass


def place(path, name):
    try:
        return {"path": path, "name": name, "count": sum(not n.startswith(".") for n in os.listdir(path))}
    except OSError:
        return None


places = [place(HOME, "Home")] + [place(os.path.join(HOME, f), f) for f in FOLDERS if f != "Public"]
trash = os.path.join(HOME, ".local/share/Trash/files")
top = sorted(found.items(), key=lambda kv: -kv[1])[:40]
print(json.dumps({
    "files": [{"path": p, "name": os.path.basename(p), "dir": os.path.dirname(p).replace(HOME, "~", 1), "at": int(t * 1000)} for p, t in top],
    "places": [p for p in places if p] + ([dict(place(trash, "Trash"), path="trash:///")] if os.path.isdir(trash) else []),
}, ensure_ascii=False))
