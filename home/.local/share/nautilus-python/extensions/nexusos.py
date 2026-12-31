"""NexusOS entries in the right-click menu of Files (nautilus-python, GPL-2.0-or-later).
Only decides which entries show; the work is done by separate programs that end when their window closes."""
import json, os, shutil, subprocess
import gi
gi.require_version("Nautilus", "4.1")
from gi.repository import GObject, Nautilus

BIN = os.path.expanduser("~/.local/bin")
HOME = os.path.expanduser("~")
SEND = next((p for p in (os.path.expanduser("~/.local/bin/localsend"), "/usr/bin/localsend") if os.access(p, os.X_OK)), "")


def _words():
    lang = "auto"
    try:
        with open(HOME + "/.config/nexusos/config.json", encoding="utf-8") as f:
            lang = json.load(f).get("language", {}).get("ui", "auto")
    except (OSError, ValueError, AttributeError):
        pass
    if lang == "auto":
        lang = (os.environ.get("LC_ALL") or os.environ.get("LC_MESSAGES") or os.environ.get("LANG") or "en_US").split(".")[0]
    out = {}
    lang = os.path.basename(lang)
    for d in ("/.config/nexusos/translations/", "/.config/quickshell/nexus/translations/"):
        try:
            there, name = sorted(n[:-5] for n in os.listdir(HOME + d) if n.endswith(".json")), lang
            if lang not in there and lang[:2] not in ("zh", "en"):  # es_ES reads es_MX, as the shell does
                name = next((n for n in there if n.split("_")[0] == lang.split("_")[0]), lang)
            with open(HOME + d + name + ".json", encoding="utf-8") as f:
                out.update(json.load(f))
        except (OSError, ValueError):
            pass
    return out


_tr = _words()


def tr(s):
    return (_tr.get(s) or s).replace("/*keep*/", "").strip()


def run(*cmd):
    subprocess.Popen(cmd, start_new_session=True, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def has_snapshots(path):
    while True:
        try:
            if any(n.isdigit() for n in os.listdir(os.path.join(path, ".snapshots"))):
                return True
        except OSError:
            pass
        if path == "/":
            return False
        path = os.path.dirname(path)


def paths(files):
    out = [f.get_location().get_path() for f in files]
    return [p for p in out if p] if all(out) else []


PICTURES = {"image/" + t for t in ("jpeg", "png", "webp", "heic", "heif", "avif", "tiff", "bmp", "jxl")}


class NexusMenu(GObject.GObject, Nautilus.MenuProvider):
    def _versions(self, name, path):
        # snapshots exist for the home folder; inside a snapshot there is nothing older to show
        if not (path == HOME or path.startswith(HOME + "/")) or "/.snapshots/" in path or not has_snapshots(path):
            return []
        item = Nautilus.MenuItem(name=name, label=tr("Previous versions"), tip=tr("Older versions of this file or folder"))
        item.connect("activate", lambda *_: run(BIN + "/nexus-versions", path))
        return [item]

    def _send(self, ps):
        # LocalSend opens with these files and ends, with its network port, when its window closes
        if not ps or not os.access(SEND, os.X_OK):
            return []
        item = Nautilus.MenuItem(name="NexusMenu::send", label=tr("Send to a nearby device"),
                                 tip=tr("Opens LocalSend with the selected files"))
        item.connect("activate", lambda *_: run(SEND, *ps))
        return [item]

    def _smaller(self, files, ps):
        kinds = [f.get_mime_type() or "" for f in files]
        films = [k for k in kinds if k.startswith("video/")]
        if not ps or any("/.snapshots/" in p for p in ps) or any(k not in PICTURES for k in kinds if k not in films) \
                or films and not shutil.which("ffmpeg") or len(films) < len(kinds) and not shutil.which("magick"):
            return []
        item = Nautilus.MenuItem(name="NexusMenu::smaller", label=tr("Make a copy for sending"),
                                 tip=tr("The original stays as it is"))
        menu = Nautilus.Menu()
        item.set_submenu(menu)
        choices = [("small", tr("Small")), ("medium", tr("Medium"))]
        for kind, label in choices + ([("gif", tr("GIF, without sound"))] if len(films) == len(kinds) else []):
            entry = Nautilus.MenuItem(name="NexusMenu::smaller_" + kind, label=label)
            entry.connect("activate", lambda *_, kind=kind: run(BIN + "/nexus-smaller", kind, *ps))
            menu.append_item(entry)
        return [item]

    def get_file_items(self, *args):
        ps = paths(args[-1])
        return (self._versions("NexusMenu::versions", ps[0]) if len(ps) == 1 else []) + self._send(ps) + self._smaller(args[-1], ps)

    def get_background_items(self, *args):
        ps = paths([args[-1]])
        return self._versions("NexusMenu::versions_here", ps[0]) if ps else []
