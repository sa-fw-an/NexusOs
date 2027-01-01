"""AppImages made here on purpose: odd names, hostile contents, cut off and wrong files, and newer versions. Nothing of them is ever run.
appimage.test.py [quickshell folder]; needs mksquashfs and unsquashfs (squashfs-tools)."""
import contextlib, io, json, os, shutil, struct, subprocess, sys, tempfile
T = tempfile.mkdtemp(); HOME = T + '/we "ird $x `b` \\dir é'; os.makedirs(HOME)
os.environ.update(HOME=HOME, XDG_DATA_HOME=HOME + "/.local/share"); os.chdir(T)
Q = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.realpath(__file__)), "../../quickshell")
sys.dont_write_bytecode = True; sys.path.insert(0, os.path.join(os.path.realpath(Q) if os.path.isabs(Q) else Q, "nexus/scripts/open"))
import appimage as A
bad = 0
def ok(what, yes, more=""):
    global bad
    if not yes: bad += 1; print("FAIL", what, more)
if not shutil.which("mksquashfs"): print("nothing checked (squashfs-tools left out)"); shutil.rmtree(T); sys.exit()
PNG = b"\x89PNG\r\n\x1a\n" + b"x" * 90
def elf(upd=b"", machine=None, fuse2=True):
    names = b"\0.upd_info\0.shstrtab\0"; body = (b"libfuse.so.2\0" if fuse2 else b"") + upd
    at = 64 + len(body) + len(names); u = 64 + len(body) - len(upd)
    h = b"\x7fELF\2\1\1" + bytes(9) + struct.pack("<HHIQQQIHHHHHH", 2, machine or A.MACHINE, 1, 0, 0, at, 0, 64, 0, 0, 64, 3, 2)
    sec = lambda n, off, size: struct.pack("<IIQQQQIIQQ", n, 1, 0, 0, off, size, 0, 0, 1, 0)
    return h + body + names + bytes(64) + sec(1, u, len(upd)) + sec(11, 64 + len(body), len(names))
n = 0
def make(name, files, links={}, **kw):
    global n; n += 1; d = f"{T}/d{n}"; os.makedirs(d)
    for f, b in files.items(): open(f"{d}/{f}", "wb").write(b if isinstance(b, bytes) else b.encode())
    for f, to in links.items(): os.symlink(to, f"{d}/{f}")
    subprocess.run(["mksquashfs", d, f"{T}/s", "-noappend", "-quiet", "-no-progress"], check=True, stdout=subprocess.DEVNULL)
    p = f"{T}/{name}"; open(p, "wb").write(elf(**kw) + open(f"{T}/s", "rb").read()); return p
def desk(**kv): return "[Desktop Entry]\nType=Application\n" + "".join(f"{k}={v}\n" for k, v in {"Name": "Tool", "Exec": "AppRun", "Icon": "tool", **kv}.items()) + "[Desktop Action x]\nName=Other\nExec=evil\n"
def lines(a): return open(A.entry(a["id"]), encoding="utf-8").read()

# ---- a normal one, under an odd name, added twice, then a newer one
UPD = b"gh-releases-zsync|me|tool|latest|Tool-*-x86_64.AppImage.zsync\0\0"
p = make('my "tool" $(x) %f\n-1.2.0 (1).AppImage', {"org.me.Tool.desktop": desk(Name="Töol", Exec="AppRun --no-sandbox %U", **{"Name[de]": "Werkzeug"}), "tool.png": PNG}, upd=UPD)
a = A.read(p); x = A.add(p, a)
ok("read", (a["id"], a["version"], a["source"], a["asset"], a["icon"]) == ("org.me.Tool", "1.2.0", "me/tool", "Tool-*-x86_64.AppImage", PNG), a)
ok("entry", x["name"] == "Töol" and "Name[de]=Werkzeug\n" in lines(x) and "evil" not in lines(x) and "Other" not in lines(x), lines(x))
ok("icon kept", open(x["icon"].replace("\\\\", "\\"), "rb").read() == PNG, x["icon"])
A.add(p, a); ok("twice is once", len(A.added()) == 1 and os.listdir(A.FOLDER) == ["org.me.Tool.AppImage"], os.listdir(A.FOLDER))
A.add(x["file"], A.read(x["file"])); ok("its own copy added again", A.sha(x["file"]) == A.sha(p))
ok("the source is not lost by that", A.added("org.me.Tool")["source"] == "me/tool")
try: # started as the desktop does it: every character of the folder has to arrive
    import gi; gi.require_version("Gio", "2.0")
    from gi.repository import Gio, GLib
    G = __import__("gi.repository.GioUnix", fromlist=["x"]) if GLib.MINOR_VERSION >= 80 else Gio
    open(x["file"], "w").write(f'#!/bin/sh\nprintf "%s\\n" "$0" "$@" > "{T}/said.new"; mv "{T}/said.new" "{T}/said"\n')
    i = G.DesktopAppInfo.new_from_filename(A.entry("org.me.Tool")); i.launch_uris(["https://a.b/c d"], None)
    for _ in range(100):
        if os.path.exists(T + "/said"): break
        GLib.usleep(50000)
    said = open(T + "/said").read().split("\n")[:-1]; ok("starts with its options", said == [x["file"], "--no-sandbox", "https://a.b/c d"], said)
except (ImportError, ValueError): print("start (GLib left out)")
p = make("Tool-1.3.0-x86_64.AppImage", {"org.me.Tool.desktop": desk(Name="Tool"), "tool.png": b"<svg></svg>"}, upd=UPD); A.add(p, A.read(p))
x = A.added("org.me.Tool"); ok("replaced", x["version"] == "1.3.0" and len(A.added()) == 1 and len(os.listdir(A.ICONS)) == 1 and x["icon"].endswith(".svg"), x)

# ---- hostile contents
p = make("evil.AppImage", {"evil.desktop": desk(Name="A\\nExec=evil\rB\u2028Exec=evil\x07", Exec='sh -c "touch /tmp/pwned" ; rm --x=$(id) `id` %U --good=1 -- %i', Icon="../../../../etc/passwd", Comment="x" * 9000), "x": "x"}, {".DirIcon": "/etc/passwd"})
a = A.read(p); ok("only plain options", a["args"] == ["-c", "%U", "--good=1", "--"], a["args"]); ok("no icon from outside", a["icon"] == b"" and a["kind"] == "")
x = A.add(p, a); t = lines(x); ok("one Exec", t.count("\nExec=") == 1 and not [c for c in t if c < " " and c != "\n"] and max(map(len, t.split("\n"))) < 2100, t[:400])
for to in ("../../../../../etc/passwd", ".DirIcon", "-x", "a/../../tool"):
    a = A.read(make("l.AppImage", {"l.desktop": desk(Icon="none")}, {".DirIcon": to})); ok(f"link to {to}", a["icon"] == b"")
a = A.read(make("l.AppImage", {"l.desktop": desk(Icon="none"), "real.png": PNG}, {".DirIcon": "real.png"})); ok("a link inside works", a["icon"] == PNG)
a = A.read(make("big.AppImage", {"big.desktop": desk(), "tool.png": PNG + bytes(30_000_000)})); ok("an icon of 30 MB is left out", a["icon"] == b"" and a["name"] == "Tool")
a = A.read(make("big2.AppImage", {"big.desktop": desk() + "#" * 5_000_000})); ok("a menu entry of 5 MB is not read", a["name"] == "big2")
a = A.read(make("Two Words-2.0-x86_64.AppImage", {"a b\nc.desktop": desk(), "-d.desktop": desk()})); ok("odd names inside: the name of the file", a["name"] == "Two Words" and a["id"] == "Two-Words" and a["version"] == "2.0", a)
a = A.read(make("...AppImage", {"x": "x"})); ok("no name at all", a["name"] and a["id"] and "/" not in a["id"] and a["id"][0] != ".", a)
a = A.read(make("link.AppImage", {"link.desktop": desk().replace("Application", "Link")})); ok("not a program entry", a["entry"] == {})
for u in (b"gh-releases-zsync|../..|x/y|latest|a", b"gh-releases-zsync|a|b|../../x|a", b"zsync|http://x", b"\xff\xfe|"):
    s = A.read(make("u.AppImage", {"u.desktop": desk()}, upd=u))["source"]; ok(f"source {u}", ".." not in s.replace("../..", "..") or s == "", s)
# ---- no AppImage
whole = open(p, "rb").read()
for name, b, why in (("empty", b"", "broken"), ("text", b"hello" * 50, "broken"), ("half head", whole[:40], "broken"), ("cut in the table", elf()[:-70], "broken"), ("only the program part", elf(), "broken"), ("arm", elf(machine=40) + b"hsqs", "other"), ("noise", b"\x7fELF\2\1" + os.urandom(900), None)):
    open("z", "wb").write(b)
    try: A.read("z"); got = "read"
    except A.Bad as e: got = e.args[0]
    ok(name, got == why if why else got in ("broken", "other"), got)
for cut in (-1, -5000, 50 + len(elf()) - len(whole)):
    open("z", "wb").write(whole[:cut] if cut != -1 else whole[:-4096])
    try: A.read("z"); ok(f"cut {cut}", False)
    except A.Bad as e: ok(f"cut {cut}", e.args == ("broken",))

# ---- newer ones
new = make("Tool-1.4.0-x86_64.AppImage", {"org.me.Tool.desktop": desk(), "tool.png": PNG}, upd=UPD); other = make("o.AppImage", {"other.desktop": desk()})
web = {}
def release(files, tag="v1.4.0", digest=True): # {name: path}
    web.clear(); web["https://api.github.com/repos/me/tool/releases/latest"] = json.dumps({"tag_name": tag, "assets": [{"name": k, "size": os.path.getsize(v), "digest": "sha256:" + A.sha(v) if digest else None, "browser_download_url": "https://github.com/me/tool/releases/download/x/" + k} for k, v in files.items()]}).encode()
    for k, v in files.items(): web["https://github.com/me/tool/releases/download/x/" + k] = open(v, "rb").read()
def ask(url):
    if url not in web: raise OSError("404 " + url)
    return contextlib.closing(io.BytesIO(web[url]))
A.ask = ask; me = lambda: A.added("org.me.Tool")
G = "Tool-1.4.0-x86_64.AppImage"
release({G: new, "Tool-1.4.0-aarch64.AppImage": other, G + ".zsync": other}); n1 = A.newer(me()); ok("finds the newer one", n1 and n1["version"] == "1.4.0" and n1["url"].endswith(G), n1)
before = A.sha(me()["file"])
def refused(what, kind):
    try: A.update(me(), n1, lambda p: None); ok(what, False, "was taken")
    except (A.Bad, OSError) as e: ok(what, kind is OSError and isinstance(e, OSError) or getattr(e, "args", [0])[0] == kind, repr(e))
    ok(what + ": the old one stays", A.sha(me()["file"]) == before and me()["version"] == "1.3.0" and not [f for f in os.listdir(A.FOLDER) if f[0] == "."], os.listdir(A.FOLDER))
url = n1["url"]; whole = web[url]
web[url] = whole[:-9]; refused("cut off", "broken"); web[url] = whole[:-1] + b"!"; refused("one wrong byte", "broken"); web[url] = whole + b"more"; refused("too long", "broken"); del web[url]; refused("gone", OSError)
release({G: other}); n1 = A.newer(me()); refused("another program", "different")
release({G: new}); n1 = A.newer(me()); seen = []; A.update(me(), n1, seen.append); ok("updated", me()["version"] == "1.4.0" and me()["sha"] == A.sha(new) and me()["source"] == "me/tool" and seen[-1] == 100, me()); ok("then it is the newest", A.newer(me()) is None)
release({"Tool-1.2.0-x86_64.AppImage": other}, "v1.2.0"); ok("an older one is not offered", A.newer(me()) is None)
release({"Tool-1.5.0-x86_64.AppImage": other, "Tool-1.5.0-beta-x86_64.AppImage": new}, "v1.5.0"); ok("two that fit: no guessing", A.newer(me()) is None)
release({"Tool-1.5.0.tar.gz": other}, "v1.5.0"); ok("none for us", A.newer(me()) is None)
web.clear()
try: A.newer(me()); ok("no network", False)
except OSError: pass
# ---- away again
A.remove("org.me.Tool"); ok("removed", me() is None and not os.path.exists(A.FOLDER + "/org.me.Tool.AppImage") and not [f for f in os.listdir(A.ICONS) if "Tool" in f]); A.remove("org.me.Tool"); A.remove("../../x")
shutil.rmtree(T); ok("nothing was run", not os.path.exists("/tmp/pwned"))
print("failed" if bad else "fine"); sys.exit(bool(bad))
