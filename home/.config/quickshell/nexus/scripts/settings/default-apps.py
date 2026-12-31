#!/usr/bin/env python3
"""Default apps for NexusOS Settings.
  default-apps.py list            -> JSON {category: {current, apps: [{id, name}]}}
  default-apps.py set <cat> <id>  -> sets the app for every MIME type of the category (xdg-mime)
"""
import configparser, glob, json, os, subprocess, sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.realpath(__file__)), "..", "open"))
sys.dont_write_bytecode = True
import table  # which types belong together: the same list the defaults are made from

CATEGORIES = {
    "web": ["x-scheme-handler/https", "x-scheme-handler/http", "text/html"],
    "mail": ["x-scheme-handler/mailto"],
    "calendar": ["text/calendar"],
    "music": ["audio/mpeg", "audio/flac", "audio/ogg", "audio/x-wav", "audio/mp4"],
    "video": ["video/mp4", "video/x-matroska", "video/webm", "video/quicktime"],
    "photos": ["image/jpeg", "image/png", "image/webp", "image/gif"],
    "files": ["inode/directory"],
    "text": ["text/plain", "text/markdown", "application/x-shellscript"],
    "pdf": ["application/pdf"],
    "documents": ["application/vnd.openxmlformats-officedocument.wordprocessingml.document"],
    "sheets": ["application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"],
    "slides": ["application/vnd.openxmlformats-officedocument.presentationml.presentation"],
    "books": ["application/epub+zip"],
}
# a choice counts for the whole family: "Photos" set only JPEG, PNG, WebP and GIF before, and a HEIC picture went elsewhere
FAMILY = {"calendar": ["event"], "music": ["music"], "video": ["video"], "photos": ["picture"], "text": ["text"], "pdf": ["pdf"], "documents": ["word"], "sheets": ["sheet", "table"], "slides": ["slides"], "books": ["book"]}
OPEN = os.path.expanduser("~/.local/bin/nexus-open")

# MIME types an app must declare to be offered for a category (default: the category's own list)
LIST_MIMES = {"web": ["x-scheme-handler/https", "x-scheme-handler/http"]}

def desktop_dirs():
    home = os.path.expanduser("~/.local/share/applications")
    dirs = [home] + [os.path.join(d, "applications") for d in (os.environ.get("XDG_DATA_DIRS") or "/usr/local/share:/usr/share").split(":")]
    dirs += ["/var/lib/flatpak/exports/share/applications", os.path.expanduser("~/.local/share/flatpak/exports/share/applications")]
    return dirs

def local_name(e, did):
    """The app's name in the user's language, as everywhere else in the shell: Name[pt_BR], Name[pt], Name."""
    lang = next((v for v in map(os.environ.get, ("LC_ALL", "LC_MESSAGES", "LANG")) if v), "").split(".")[0].split("@")[0]
    return e.get(f"Name[{lang}]") or e.get(f"Name[{lang.split('_')[0]}]") or e.get("Name", did)

def entries():
    out, seen = {}, set()
    for d in desktop_dirs():
        for path in glob.glob(os.path.join(glob.escape(d), "**", "*.desktop"), recursive=True):
            did = os.path.relpath(path, d).replace("/", "-")  # wine/Programs/X.desktop is known as wine-Programs-X.desktop
            if did in seen:  # a copy in an earlier folder counts, also one that hides the app
                continue
            seen.add(did)
            cp = configparser.ConfigParser(interpolation=None, strict=False)
            try:
                with open(path, encoding="utf-8", errors="replace") as f:  # one translated name in an old encoding hid the whole app
                    cp.read_file(f)
                e = cp["Desktop Entry"]
            except Exception:
                continue
            if e.get("NoDisplay", "false").lower() == "true" or e.get("Hidden", "false").lower() == "true":
                continue
            out[did] = {"name": local_name(e, did), "mimes": [m for m in e.get("MimeType", "").split(";") if m],
                        "categories": e.get("Categories", "")}
    return out

def query(mime):
    try:
        return subprocess.run(["xdg-mime", "query", "default", mime], capture_output=True, text=True, timeout=5).stdout.strip()
    except Exception:
        return ""

def mail(res):
    """Mail in the browser is a choice like a program: "web:gmail". Without a choice the first mail link asks. nexus-open decides, here and at a link."""
    try:
        chosen = subprocess.run([OPEN, "mail"], capture_output=True, text=True, timeout=5).stdout.strip()
    except (OSError, subprocess.TimeoutExpired):
        return res
    res["current"] = chosen if chosen.endswith(".desktop") else "web:" + (chosen or "ask")
    res["apps"] = [a for a in res["apps"] if not table.is_me(a["id"])] + [{"id": "web:ask", "name": "Ask at the next link"}] + [{"id": "web:" + k, "name": v["name"]} for k, v in table.SERVICES.items()]
    return res

def terminals(ents):
    current = ""
    path = os.path.expanduser("~/.config/xdg-terminals.list")
    if os.path.exists(path):
        for line in open(path):
            line = line.strip()
            if line.split(":")[0] in ents:  # the first one that is installed opens
                current = line.split(":")[0]
                break
    apps = [{"id": k, "name": v["name"]} for k, v in ents.items() if "TerminalEmulator" in v["categories"]]
    return {"current": current, "apps": sorted(apps, key=lambda a: a["name"].lower())}

def main():
    if len(sys.argv) >= 2 and sys.argv[1] == "list":
        ents = entries()
        res = {}
        for cat, mimes in CATEGORIES.items():
            # browsers are the apps that open web links; text/html alone listed editors such as micro
            match = LIST_MIMES.get(cat, mimes)
            apps = [{"id": k, "name": v["name"]} for k, v in ents.items() if any(m in v["mimes"] for m in match)]
            current = query(mimes[0])
            if current and current not in ents:  # without a choice xdg-mime names a program from a subfolder by its file alone
                current = next((k for k in ents if k.endswith("-" + current)), current)
            # the current default is always listed by its name (VS Code as text editor has no text/plain in its
            # MimeType, so the menu showed the raw id "com.microsoft.VSCode")
            if current and current in ents and not any(a["id"] == current for a in apps):
                apps.append({"id": current, "name": ents[current]["name"]})
            if table.is_me(current):  # the window that offers a program is not a program itself
                current = ""
            res[cat] = {"current": current, "apps": sorted(apps, key=lambda a: a["name"].lower())}
        res["mail"] = mail(res["mail"])
        res["terminal"] = terminals(ents)
        print(json.dumps(res))
    elif len(sys.argv) == 4 and sys.argv[1] == "set":
        cat, did = sys.argv[2], sys.argv[3]
        if cat == "terminal":
            path = os.path.realpath(os.path.expanduser("~/.config/xdg-terminals.list"))  # a link (dotfiles folder) stays a link
            rest = []
            if os.path.exists(path):
                with open(path) as f:
                    rest = [l for l in f.read().splitlines() if l.strip().split(":")[0] != did]
            with open(path + ".tmp", "w") as f:
                f.write("\n".join([did] + rest) + "\n")
            os.replace(path + ".tmp", path)
        elif cat == "mail" and did.startswith("web:"):
            subprocess.run([OPEN, "mail", did[4:]], check=True)
            subprocess.run(["xdg-mime", "default", table.me(CATEGORIES[cat][0])] + CATEGORIES[cat], check=True)
        else:
            types = CATEGORIES[cat] + [t for k in FAMILY.get(cat, []) for t in table.KINDS[k]["types"]]
            subprocess.run(["xdg-mime", "default", did] + list(dict.fromkeys(types)), check=True)
    else:
        print(__doc__)
        sys.exit(2)

main()
